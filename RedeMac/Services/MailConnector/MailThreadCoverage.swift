import Foundation

/// State of the macOS Automation (Apple events) grant for Mail, as the UI shows it.
enum MailAutomationState: String, Codable, Sendable, Equatable {
  /// The user has not switched the connector on; no Apple event is ever sent.
  case notEnabled
  /// Mail has not been asked yet, or the answer could not be read. Never sent to in this state.
  case unknown
  case granted
  case denied
  case mailNotRunning
  /// A previous call is still stuck inside Mail; new calls are refused until it returns.
  case unresponsive
}

/// What was actually established about a captured Mail thread. Honest by construction:
/// `closedSet` only means every referenced Message-ID was fetched or already stored. A closed
/// reference set can not show that the thread is complete or the latest, nor that no newer reply
/// exists: nothing in the captured messages can point at a message that is not there.
struct MailThreadCoverage: Sendable, Equatable {
  enum Binding: String, Sendable, Equatable {
    /// Selected in the viewer that was matched to the front Mail window. The only persistable one.
    case viewerSelected
    /// Heuristic match of a compose draft (subject, participants, quote). Live context only.
    case composeMatched
    case unbound
  }

  enum Completeness: String, Sendable, Equatable {
    case closedSet
    case missingReferences
    /// Only the opened message(s); references could not be analysed (no Message-ID or no headers).
    case openedOnly
    case capped
    case unavailable
  }

  enum CapReason: String, Sendable, Equatable {
    case messageCount, perMessageChars, totalChars, deadline, visibleCeiling, partialRead
  }

  var binding: Binding
  var completeness: Completeness
  var automation: MailAutomationState
  var fetched = 0
  var storedFilled = 0
  /// Referenced Message-IDs that were neither fetched nor in the store, sorted, at most 200.
  var missingIDs: [String] = []
  /// Messages linked to the seed that were not read because a cap or the deadline hit first.
  var linkedUnread = 0
  var charsKept = 0
  var elapsedMs = 0
  var capReasons: [CapReason] = []
  /// Compose only: the draft's quoted text contained the parent's opening characters.
  var quoteVerified = false

  static func unavailable(
    automation: MailAutomationState, elapsedMs: Int = 0
  ) -> MailThreadCoverage {
    MailThreadCoverage(
      binding: .unbound, completeness: .unavailable, automation: automation, elapsedMs: elapsedMs)
  }
}

extension MailAutomationState {
  /// Status line for the settings row next to the "Apple Mail verbinden" toggle.
  var statusText: String {
    switch self {
    case .notEnabled: return "Nicht verbunden"
    case .unknown: return "Noch nicht geprüft"
    case .granted: return "Mit Apple Mail verbunden"
    case .denied: return "Zugriff verweigert – unter Datenschutz › Automation erlauben"
    case .mailNotRunning: return "Mail läuft nicht"
    case .unresponsive: return "Mail antwortet nicht"
    }
  }
}

extension MailThreadCoverage {
  /// Plain-language coverage label for the context status. It only ever speaks about the
  /// referenced messages that were captured or are missing, never about the whole or the latest
  /// thread.
  var statusText: String {
    switch completeness {
    case .unavailable:
      return automation == .granted || automation == .notEnabled
        ? "nur Auswahl/Feld" : automation.statusText
    case .openedOnly:
      return fetched > 1
        ? "Verlauf nur teilweise prüfbar (\(fetched) Nachrichten)" : "nur geöffnete Nachricht"
    case .capped:
      return "Verlauf gekürzt (\(fetched) Nachrichten)"
    case .closedSet:
      return "Alle referenzierten Nachrichten erfasst (\(fetched + storedFilled))"
    case .missingReferences:
      return missingIDs.count == 1
        ? "Referenzierte Nachrichten erfasst, 1 fehlt"
        : "Referenzierte Nachrichten erfasst, \(missingIDs.count) fehlen"
    }
  }
}
