import XCTest

@testable import Rede

/// Records every store call with the `forManagement` flag it carried. Synthetic data only.
actor FakeMailStore: MailMemoryManaging {
  struct Call: Equatable {
    let name: String
    let management: Bool
  }

  private(set) var calls: [Call] = []
  var state = StoreState(status: .ready, threadCount: 2, totalBytes: 4_100_000)
  var summaries = [
    MailThreadSummary(
      threadKey: "a@x", subject: "Angebot", participants: ["Ada", "Ben", "Cem"],
      lastDate: Date(timeIntervalSince1970: 1_700_000_000), messageCount: 3, bytes: 2_000),
    MailThreadSummary(
      threadKey: "b@x", subject: "", participants: [],
      lastDate: Date(timeIntervalSince1970: 1_600_000_000), messageCount: 1, bytes: 1_000),
  ]
  var receipts: [TrashReceipt] = []
  var failure: Error?
  private var gate: CheckedContinuation<Void, Never>?
  private var holdsOpen = false

  func holdOpen() { holdsOpen = true }

  func release() {
    holdsOpen = false
    gate?.resume()
    gate = nil
  }

  func fail(with error: Error?) { failure = error }
  func setState(_ next: StoreState) { state = next }

  /// `count` synthetic threads, newest first, with a matching store count.
  func seed(threads count: Int) {
    summaries = (0..<count).map {
      MailThreadSummary(
        threadKey: "t\($0)@x", subject: "Thread \($0)", participants: [],
        lastDate: Date(timeIntervalSince1970: 1_700_000_000 - Double($0)), messageCount: 1,
        bytes: 100)
    }
    state.threadCount = count
  }

  private func record(_ name: String, _ management: Bool) {
    calls.append(Call(name: name, management: management))
  }

  func open(forManagement: Bool) async -> StoreState {
    record("open", forManagement)
    if holdsOpen { await withCheckedContinuation { gate = $0 } }
    return state
  }

  func threads(offset: Int, limit: Int, forManagement: Bool) async -> [MailThreadSummary] {
    record("threads", forManagement)
    // Like the real store: one call never returns more than 200 rows.
    return Array(summaries.dropFirst(offset).prefix(min(limit, 200)))
  }

  func trashReceipts(forManagement: Bool) async throws -> [TrashReceipt] {
    record("trashReceipts", forManagement)
    return receipts
  }

  func trash(threadKey: String, forManagement: Bool) async throws -> TrashReceipt {
    record("trash", forManagement)
    if let failure { throw failure }
    summaries.removeAll { $0.threadKey == threadKey }
    state.threadCount = summaries.count
    let receipt = Self.receipt(kind: .thread, key: threadKey)
    receipts.append(receipt)
    return receipt
  }

  func restore(_ receipt: TrashReceipt, forManagement: Bool) async throws {
    record("restore", forManagement)
    if let failure { throw failure }
    receipts.removeAll { $0.id == receipt.id }
  }

  func trashAll(confirmed: Bool, forManagement: Bool) async throws -> TrashReceipt {
    record(confirmed ? "trashAll(confirmed)" : "trashAll", forManagement)
    summaries = []
    state.threadCount = 0
    let receipt = Self.receipt(kind: .all, key: nil)
    receipts.append(receipt)
    return receipt
  }

  static func receipt(kind: TrashReceipt.Kind, key: String?) -> TrashReceipt {
    TrashReceipt(
      id: UUID(), kind: kind, threadKey: key,
      trashedURL: URL(fileURLWithPath: "/synthetic/trash"), contentHash: "hash",
      createdAt: Date(timeIntervalSince1970: 1_700_000_100))
  }
}

@MainActor
final class GestureRecorder {
  var sets: [Bool] = []
  var checks = 0
  private var gate: CheckedContinuation<Void, Never>?
  var holdsSet = false

  func set(_ enabled: Bool) async {
    sets.append(enabled)
    if holdsSet { await withCheckedContinuation { gate = $0 } }
  }

  func release() {
    holdsSet = false
    gate?.resume()
    gate = nil
  }
}
