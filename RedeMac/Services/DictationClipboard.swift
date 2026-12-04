import AppKit

/// Final dictation output stays available for manual reuse after every delivery attempt.
@MainActor
struct DictationClipboard {
  let pasteboard: NSPasteboard

  init(pasteboard: NSPasteboard = .general) {
    self.pasteboard = pasteboard
  }

  var changeCount: Int { pasteboard.changeCount }

  @discardableResult
  func copy(_ text: String) -> Int? {
    ArchiveClipboard.copyConcealed(text, pasteboard: pasteboard)
  }

  /// The target consumes the same clipboard output that remains available for later Cmd+V.
  func paste(ifUnchanged expectedChangeCount: Int?) -> Bool {
    paste(ifUnchanged: expectedChangeCount, using: Self.sendPasteCommand)
  }

  func paste(ifUnchanged expectedChangeCount: Int?, using command: @MainActor () -> Bool) -> Bool {
    guard let expectedChangeCount, changeCount == expectedChangeCount else { return false }
    return command()
  }

  private static func sendPasteCommand() -> Bool {
    let source = CGEventSource(stateID: .hidSystemState)
    guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
      let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
    else { return false }
    keyDown.flags = .maskCommand
    keyUp.flags = .maskCommand
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)
    return true
  }
}

struct PasteAttemptAuthorization {
  enum State: Equatable { case authorized, clipboardChanged, obsolete }

  let id = UUID()
  let workflowID: ObjectIdentifier
  let generation: UUID
  let clipboardChangeCount: Int?

  func isCurrent(workflowID: ObjectIdentifier?, generation: UUID, attemptID: UUID?) -> Bool {
    workflowID == self.workflowID && generation == self.generation && attemptID == id
  }

  func validate(workflowID: ObjectIdentifier?, generation: UUID, attemptID: UUID?,
                clipboardChangeCount: Int) -> State {
    guard isCurrent(workflowID: workflowID, generation: generation, attemptID: attemptID) else {
      return .obsolete
    }
    return clipboardChangeCount == self.clipboardChangeCount ? .authorized : .clipboardChanged
  }
}
