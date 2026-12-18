import Foundation

extension OnlineTranscriber {
  func handleServerText(_ text: String) {
    guard phase == .collecting || phase == .finishing else { return }
    guard allowed() else { return fail(.consentWithdrawn) }
    guard let event = RealtimeWire.decode(text) else { return fail(.protocolFailure) }
    switch event.type {
    case "session.created" where link == .connecting:
      sendSessionUpdate()
    case "session.updated" where link == .configuring:
      becomeReady()
    case "input_audio_buffer.committed":
      guard let id = event.itemID, !id.isEmpty else { return fail(.protocolFailure) }
      ledger.acknowledge(id, after: event.previousItemID)
      guard ledger.acknowledgedCount <= commitsSent else { return fail(.protocolFailure) }
      publishPartial()
      completeIfDone()
    case "error" where link == .configuring && requestedDelay && event.rejectsDelay:
      // Older endpoints may reject this optional field. No audio has left the queue.
      requestedDelay = false
      sendSessionUpdate()
    default: processTranscript(event)
    }
  }

  private func processTranscript(_ event: ServerEvent) {
    switch event.type {
    case "conversation.item.input_audio_transcription.delta":
      guard totalAudioBytes > 0, let id = event.itemID, !id.isEmpty,
        let delta = event.delta else { return }
      ledger.appendDelta(delta, to: id, eventID: event.eventID)
      publishPartial()
    case "conversation.item.input_audio_transcription.completed":
      guard totalAudioBytes > 0, let id = event.itemID, !id.isEmpty,
        let transcript = event.transcript else { return fail(.protocolFailure) }
      ledger.complete(id, transcript: transcript)
      publishPartial()
      completeIfDone()
    case "conversation.item.input_audio_transcription.failed":
      fail(.transcriptionFailed)
    case "error":
      fail(Self.error(forServerCode: event.errorCode))
    default:
      break
    }
  }

  static func error(forServerCode code: String?) -> OnlineTranscriberError {
    guard let code else { return .protocolFailure }
    if code.contains("api_key") || code.contains("auth") { return .unauthorized }
    if code.contains("rate_limit") || code.contains("quota") { return .rateLimited }
    return .protocolFailure
  }

  private func publishPartial() {
    guard phase == .collecting else { return }
    let text = ledger.liveText()
    guard text != lastPartial else { return }
    lastPartial = text
    onPartial(text)
  }

  /// Succeeds only when every committed turn has been acknowledged and has final text.
  func completeIfDone() {
    guard phase == .finishing, let waiter = finishWaiter, outbox.isEmpty, !isSending,
      ledger.isComplete(expectedCommits: commitsSent)
    else { return }
    guard allowed() else { return fail(.consentWithdrawn) }
    let text = ledger.finalText()
    finishWaiter = nil
    phase = .finished
    teardown()
    waiter.resume(returning: text)
  }
}
