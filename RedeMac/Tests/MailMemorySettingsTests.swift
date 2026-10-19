import XCTest

@testable import Rede

/// One targeted check of the Apple Mail / mail-history settings logic: management while the
/// switch is off, the permission-prompt path, the honesty of the labels, and stale results.
@MainActor
final class MailMemorySettingsTests: XCTestCase {
  // MARK: - Disabled management, no learning

  func testOffSwitchNeverAsksStoreAndManagementLeaseIsGestureOnly() async {
    let store = FakeMailStore()
    let model = MailMemoryManagementModel(store: store)

    await model.syncOrdinary(enabled: false)
    var calls = await store.calls
    XCTAssertTrue(calls.isEmpty, "switch off: hydration must not touch the store")
    XCTAssertNil(model.displayedState)

    await model.expand()
    calls = await store.calls
    XCTAssertEqual(Set(calls.map(\.name)), ["open", "threads", "trashReceipts"])
    XCTAssertTrue(calls.allSatisfy(\.management), "Manage gesture carries the lease")
    XCTAssertEqual(model.managedState?.threadCount, 2, "real counts although capture is off")
    XCTAssertEqual(model.threads.count, 2)

    await model.trash(model.threads[0])
    await model.syncOrdinary(enabled: true)
    calls = await store.calls
    XCTAssertEqual(
      calls.last, FakeMailStore.Call(name: "open", management: false), "ordinary path: no lease")
    XCTAssertTrue(
      calls.dropLast().allSatisfy(\.management), "every other call came from a user gesture")
    XCTAssertEqual(model.receipts.count, 1)
    XCTAssertEqual(model.sessionSubjects[model.receipts[0].id], "Angebot")
  }

  func testHistoryCardHidesCountsWhileOffAndLaddersWhenOn() {
    let ready = StoreState(status: .ready, threadCount: 12, totalBytes: 4_100_000)
    var card = MailMemorySettingsModel(
      connectorEnabled: false, automation: .notEnabled, threadMemoryEnabled: false, store: ready)
    XCTAssertEqual(card.capture, .off)
    XCTAssertEqual(card.capturePill, .init(tone: .muted, label: "aus"))
    XCTAssertFalse(card.captureDetail.contains("threads"), "no counts while the switch is off")
    XCTAssertTrue(card.captureDetail.contains("bleiben sie liegen"))

    card.threadMemoryEnabled = true
    XCTAssertEqual(card.capture, .waitingForConnector)

    card.connectorEnabled = true  // stored "on" with the default state: not read yet
    XCTAssertEqual(card.effectiveAutomation, .unknown)
    XCTAssertEqual(card.capture, .waitingForAccess)
    XCTAssertEqual(card.connectorPill, .init(tone: .warning, label: "nicht geprüft"))

    card.automation = .granted
    XCTAssertEqual(card.capture, .stored(threads: 12, bytes: 4_100_000))
    XCTAssertEqual(card.capturePill.label, "an · 12 threads")
    XCTAssertEqual(MailMemoryCopy.byteCount(4_100_000), "4,1 MB")

    card.store = StoreState(status: .capReached, threadCount: 20_000, totalBytes: 2_000_000_000)
    XCTAssertEqual(card.capturePill, .init(tone: .warning, label: "pausiert"))
    XCTAssertTrue(card.captureDetail.contains("20.000 threads"))
    XCTAssertTrue(card.captureDetail.contains("vorhandene threads bleiben"))
  }

  // MARK: - Permission prompt path

  func testOnlyTheToggleGestureForwardsTheConnectorSwitch() async {
    let recorder = GestureRecorder()
    let controller = MailConnectorSettingsController(
      setEnabled: { await recorder.set($0) }, checkAccess: { recorder.checks += 1 })
    XCTAssertTrue(recorder.sets.isEmpty, "construction/hydration forwards nothing")

    await controller.check()
    XCTAssertEqual(recorder.checks, 1)
    XCTAssertTrue(recorder.sets.isEmpty, "the non-prompting check never switches the connector")

    recorder.holdsSet = true
    let first = Task { await controller.userSet(true) }
    var spins = 0
    while !controller.isPending, spins < 1_000 {
      await Task.yield()
      spins += 1
    }
    XCTAssertTrue(
      controller.displayedEnabled(stored: false), "switch holds its value during a prompt")
    await controller.userSet(false)
    await controller.check()
    XCTAssertEqual(recorder.sets, [true], "a second tap or a check while pending is ignored")
    recorder.release()
    await first.value
    XCTAssertFalse(controller.isPending)

    await controller.userSet(false)
    XCTAssertEqual(recorder.sets, [true, false])
  }

  func testConnectorRowOffersTheRightActions() {
    var card = MailMemorySettingsModel(
      connectorEnabled: false, automation: .granted, threadMemoryEnabled: false, store: nil)
    XCTAssertEqual(card.effectiveAutomation, .notEnabled, "off wins over a stale grant")
    XCTAssertFalse(card.canCheck)
    card.connectorEnabled = true
    XCTAssertTrue(card.canCheck)
    card.automation = .denied
    XCTAssertTrue(card.offersSystemSettings)
    card.isConnectorPending = true
    XCTAssertEqual(card.connectorPill, .init(tone: .working, label: "prüfe …"))
    XCTAssertFalse(card.canCheck)
    XCTAssertFalse(card.canToggleConnector)
  }

  // MARK: - No false completeness or readiness claims

  func testCoverageNeverClaimsCompleteOrLatest() {
    var closed = MailThreadCoverage(
      binding: .viewerSelected, completeness: .closedSet, automation: .granted)
    closed.fetched = 3
    closed.storedFilled = 1
    let line = MailMemoryCopy.coverage(closed)
    XCTAssertEqual(line.title, "referenzierte nachrichten erfasst (4)")
    XCTAssertTrue(line.detail?.contains("sagt nichts darüber") == true)

    var generic = ContextCoverage()
    generic.source = .windowAX
    generic.charsKept = 1_200
    generic.traversalFinished = true
    XCTAssertEqual(generic.status, .complete)

    let titles = [line.title, MailMemoryCopy.coverage(generic).title]
    for title in titles {
      for forbidden in ["vollständig", "komplett", "alle", "neueste", "aktuell"] {
        XCTAssertFalse(title.lowercased().contains(forbidden), "\(title) claims \(forbidden)")
      }
    }
    XCTAssertEqual(MailMemoryCopy.coverage(generic).detail, "fenster · 1.200 zeichen")
  }

  // MARK: - Cap, restore and trash labels

  func testStoreFailuresAreActionableGermanWithoutLeaks() {
    let failures: [MailMemoryFailure] = [
      .disabled, .invalidPath, .invalidRecord, .ioFailure, .corrupt, .cancelled, .restoreConflict,
      .confirmationRequired,
    ]
    let actions: [MailMemoryAction] = [.load, .trash, .trashAll, .restoreThread, .restoreAll]
    for failure in failures {
      for action in actions {
        guard let text = MailMemoryCopy.failure(failure, action: action) else {
          XCTAssertEqual(failure, .cancelled, "only a cancellation is silent")
          continue
        }
        XCTAssertFalse(text.isEmpty)
        XCTAssertFalse(text.contains("/"), "no path in \(failure)/\(action)")
        XCTAssertFalse(text.lowercased().contains("error"))
        XCTAssertFalse(text.contains("löschen"), "removal is the trash, not a deletion")
      }
    }
    XCTAssertNotEqual(
      MailMemoryCopy.failure(.restoreConflict, action: .restoreThread),
      MailMemoryCopy.failure(.restoreConflict, action: .restoreAll))
  }

  func testRestoreConflictSurfacesTypedAndClearAllNeedsConfirmation() async {
    let store = FakeMailStore()
    let model = MailMemoryManagementModel(store: store)
    await model.expand()
    await model.trash(model.threads[0])
    let receipt = model.receipts[0]

    await store.fail(with: MailMemoryFailure.restoreConflict)
    await model.restore(receipt)
    XCTAssertEqual(
      model.failure, .init(action: .restoreThread, failure: .restoreConflict))
    XCTAssertNil(model.notice)
    XCTAssertEqual(model.receipts.count, 1, "the undo option stays after a refused restore")

    await store.fail(with: NSError(domain: "synthetic", code: 7))
    await model.restore(receipt)
    XCTAssertEqual(model.failure?.failure, .ioFailure, "foreign errors never reach the UI")

    await model.trashAll(confirmed: false)
    var names = await store.calls.map(\.name)
    XCTAssertFalse(names.contains { $0.hasPrefix("trashAll") }, "no confirmation, no call")
    await model.trashAll(confirmed: true)
    names = await store.calls.map(\.name)
    XCTAssertTrue(names.contains("trashAll(confirmed)"))
    XCTAssertEqual(model.notice, .trashedAll)
    XCTAssertEqual(model.managedState?.threadCount, 0)
  }

  func testCapReachedIsShownFromTheManagedState() async {
    let store = FakeMailStore()
    await store.setState(
      StoreState(status: .capReached, threadCount: 2, totalBytes: 2_000_000_000))
    let model = MailMemoryManagementModel(store: store)
    await model.expand()
    XCTAssertEqual(model.managedState?.status, .capReached)
    XCTAssertEqual(model.threads.count, 2, "a paused store is still listed and manageable")
  }

  func testReloadAfterMoreThanTwoHundredLoadedThreadsKeepsPaging() async {
    let store = FakeMailStore()
    await store.seed(threads: 230)
    let model = MailMemoryManagementModel(store: store)
    await model.expand()
    while model.hasMore, model.threads.count <= 200 { await model.loadMore() }
    XCTAssertGreaterThan(model.threads.count, 200)

    // Both reloads ask for 225 rows, the store returns 200. hasMore must still see the rest.
    await model.trash(model.threads[0])
    XCTAssertEqual(model.threads.count, 200)
    XCTAssertTrue(model.hasMore, "229 stored, 200 shown")
    await model.loadMore()
    XCTAssertEqual(model.threads.count, 225)

    await model.restore(model.receipts[0])
    XCTAssertEqual(model.threads.count, 200)
    XCTAssertTrue(model.hasMore)
    await model.loadMore()
    XCTAssertEqual(model.threads.count, 225)
    XCTAssertTrue(model.hasMore, "4 threads are still not loaded")
  }

  // MARK: - Stale results

  func testResultArrivingAfterCollapseIsDropped() async {
    let store = FakeMailStore()
    await store.holdOpen()
    let model = MailMemoryManagementModel(store: store)

    let expanding = Task { await model.expand() }
    var spins = 0
    while await store.calls.isEmpty, spins < 1_000 {
      await Task.yield()
      spins += 1
    }
    model.collapse()
    await store.release()
    await expanding.value

    XCTAssertFalse(model.isExpanded)
    XCTAssertTrue(model.threads.isEmpty)
    XCTAssertNil(model.managedState)
    XCTAssertNil(model.operation)
  }
}
