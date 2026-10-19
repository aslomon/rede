import Foundation
import Observation

/// State machine behind the "gespeicherte mails verwalten" expansion.
///
/// - The store is reached only through `MailMemoryManaging`, always awaited, so no store IO runs on
///   the main actor.
/// - `forManagement: true` is passed only by `expand`, `loadMore`, `trash`, `trashAll` and
///   `restore`, i.e. user gestures. `syncOrdinary` is the one background path and passes `false`;
///   with the history switch off it does not call the store at all.
/// - Nothing here reads or writes a settings flag. Managing never turns capture or learning on.
/// - Every await is followed by a generation check, so a result that arrives after the section
///   collapsed (or after a newer gesture) is dropped instead of painting stale rows.
@MainActor
@Observable
final class MailMemoryManagementModel {
  static let pageSize = 25
  /// `MailMemoryStore.threads` never returns more than this many rows per call, whatever `limit`
  /// asks for. A reload must query and compare `hasMore` against this value, not against a larger
  /// requested count, or `hasMore` turns false while threads remain.
  static let storePageCeiling = 200
  static let visibleReceipts = 3

  enum Operation: Equatable { case loading, trashing, trashingAll, restoring }

  struct Failure: Equatable {
    let action: MailMemoryAction
    let failure: MailMemoryFailure

    var message: String? { MailMemoryCopy.failure(failure, action: action) }
  }

  enum Notice: Equatable { case trashed, trashedAll, restored }

  private let store: any MailMemoryManaging

  private(set) var isExpanded = false
  private(set) var operation: Operation?
  /// Loaded by the explicit Manage gesture; counts here are real even while the switch is off.
  private(set) var managedState: StoreState?
  /// Loaded in the background, and only while the history switch is on.
  private(set) var ordinaryState: StoreState?
  private(set) var threads: [MailThreadSummary] = []
  private(set) var hasMore = false
  private(set) var receipts: [TrashReceipt] = []
  private(set) var notice: Notice?
  private(set) var failure: Failure?
  /// Subjects of threads trashed in this expansion, so the undo row can name them. In memory only,
  /// dropped on collapse; persisted receipts carry no subject.
  private(set) var sessionSubjects: [UUID: String] = [:]

  private var generation = 0
  private var ordinaryGeneration = 0

  init(store: any MailMemoryManaging) {
    self.store = store
  }

  /// The freshest state the capture row may show; the row ignores it while the switch is off.
  var displayedState: StoreState? { managedState ?? ordinaryState }

  var isBusy: Bool { operation != nil }

  // MARK: - Background (ordinary) state

  /// Only for the history switch being ON. Off: forget any state and never touch the store.
  func syncOrdinary(enabled: Bool) async {
    ordinaryGeneration += 1
    let token = ordinaryGeneration
    guard enabled else {
      ordinaryState = nil
      return
    }
    let state = await store.open(forManagement: false)
    guard token == ordinaryGeneration else { return }
    ordinaryState = state
  }

  // MARK: - Manage gestures

  func expand() async {
    guard !isExpanded else { return }
    isExpanded = true
    resetResults()
    operation = .loading
    let token = nextGeneration()
    await reload(token: token, limit: Self.pageSize)
    finish(token)
  }

  func collapse() {
    guard isExpanded else { return }
    generation += 1
    isExpanded = false
    operation = nil
    resetResults()
  }

  func loadMore() async {
    guard isExpanded, hasMore, operation == nil else { return }
    operation = .loading
    let token = nextGeneration()
    let page = await store.threads(
      offset: threads.count, limit: Self.pageSize, forManagement: true)
    guard isCurrent(token) else { return }
    let known = Set(threads.map(\.threadKey))
    threads += page.filter { !known.contains($0.threadKey) }
    hasMore = page.count >= Self.pageSize && threads.count < (managedState?.threadCount ?? 0)
    finish(token)
  }

  func trash(_ summary: MailThreadSummary) async {
    guard isExpanded, operation == nil else { return }
    begin(.trashing)
    let token = nextGeneration()
    do {
      let receipt = try await store.trash(threadKey: summary.threadKey, forManagement: true)
      guard isCurrent(token) else { return }
      sessionSubjects[receipt.id] = summary.subject
      notice = .trashed
    } catch {
      guard isCurrent(token) else { return }
      record(error, action: .trash)
    }
    await reload(token: token, limit: max(Self.pageSize, threads.count))
    finish(token)
  }

  /// `confirmed` comes from the view's own confirmation dialog; without it nothing happens.
  func trashAll(confirmed: Bool) async {
    guard confirmed, isExpanded, operation == nil else { return }
    begin(.trashingAll)
    let token = nextGeneration()
    do {
      _ = try await store.trashAll(confirmed: confirmed, forManagement: true)
      guard isCurrent(token) else { return }
      notice = .trashedAll
    } catch {
      guard isCurrent(token) else { return }
      record(error, action: .trashAll)
    }
    await reload(token: token, limit: Self.pageSize)
    finish(token)
  }

  func restore(_ receipt: TrashReceipt) async {
    guard isExpanded, operation == nil else { return }
    begin(.restoring)
    let token = nextGeneration()
    do {
      try await store.restore(receipt, forManagement: true)
      guard isCurrent(token) else { return }
      notice = .restored
    } catch {
      guard isCurrent(token) else { return }
      record(error, action: receipt.kind == .all ? .restoreAll : .restoreThread)
    }
    await reload(token: token, limit: max(Self.pageSize, threads.count))
    finish(token)
  }

  // MARK: - Internals

  private func begin(_ next: Operation) {
    operation = next
    notice = nil
    failure = nil
  }

  private func finish(_ token: Int) {
    if isCurrent(token) { operation = nil }
  }

  private func nextGeneration() -> Int {
    generation += 1
    return generation
  }

  private func isCurrent(_ token: Int) -> Bool { token == generation && isExpanded }

  private func resetResults() {
    managedState = nil
    threads = []
    hasMore = false
    receipts = []
    notice = nil
    failure = nil
    sessionSubjects = [:]
  }

  private func record(_ error: Error, action: MailMemoryAction) {
    let reason = Self.reason(for: error)
    guard reason != .cancelled else { return }
    failure = Failure(action: action, failure: reason)
  }

  /// A typed store failure, or `.ioFailure` for anything else. The error text is never kept.
  static func reason(for error: Error) -> MailMemoryFailure {
    if error is CancellationError { return .cancelled }
    return error as? MailMemoryFailure ?? .ioFailure
  }

  private func reload(token: Int, limit requested: Int) async {
    let limit = min(requested, Self.storePageCeiling)
    let state = await store.open(forManagement: true)
    var page: [MailThreadSummary] = []
    if state.status == .ready || state.status == .capReached {
      page = await store.threads(offset: 0, limit: limit, forManagement: true)
    }
    var saved: [TrashReceipt] = []
    var receiptReason: MailMemoryFailure?
    do {
      saved = try await store.trashReceipts(forManagement: true)
    } catch {
      receiptReason = Self.reason(for: error)
    }
    guard isCurrent(token) else { return }

    managedState = state
    threads = page
    hasMore = page.count >= limit && page.count < state.threadCount
    receipts = Array(saved.sorted { $0.createdAt > $1.createdAt }.prefix(Self.visibleReceipts))
    if state.status == .unavailable {
      failure = Failure(action: .load, failure: state.failure ?? .ioFailure)
    } else if failure == nil, let receiptReason, receiptReason != .cancelled {
      failure = Failure(action: .load, failure: receiptReason)
    }
  }
}
