import Foundation

/// What the Apple Mail and mail-history cards say and allow. Pure: the view hands in the two
/// settings flags, the automation state and the last store state it has, and renders the result.
///
/// Two rules shape it:
/// - The connector and the permanent history are independent switches. Neither implies the other,
///   and neither touches the archive or Memory master.
/// - The history card only shows counts while its own switch is on. With the switch off the store
///   was never asked, so there is nothing true to say about it except that files may remain.
struct MailMemorySettingsModel: Equatable {
  enum Tone: Equatable { case ready, warning, muted, working }

  struct Pill: Equatable {
    let tone: Tone
    let label: String
  }

  enum Capture: Equatable {
    case off
    case waitingForConnector
    case waitingForAccess
    case loading
    case stored(threads: Int, bytes: Int64)
    case paused(threads: Int, bytes: Int64)
    case unavailable(MailMemoryFailure?)
  }

  /// The displayed switch value (pending gesture wins over the stored flag).
  var connectorEnabled: Bool
  var automation: MailAutomationState
  /// The enable/disable call is still running (a system prompt may be open).
  var isConnectorPending = false
  var isChecking = false
  var threadMemoryEnabled: Bool
  /// The last ordinary or management state; ignored while the history switch is off.
  var store: StoreState?

  // MARK: - Apple Mail

  /// A stored "on" with the default `.notEnabled` means nobody has read the grant yet this launch.
  var effectiveAutomation: MailAutomationState {
    guard connectorEnabled else { return .notEnabled }
    return automation == .notEnabled ? .unknown : automation
  }

  var connectorPill: Pill {
    if isConnectorPending || isChecking { return Pill(tone: .working, label: "prüfe …") }
    let state = effectiveAutomation
    let label = MailMemoryCopy.automationPillLabel(state)
    switch state {
    case .granted: return Pill(tone: .ready, label: label)
    case .notEnabled, .mailNotRunning: return Pill(tone: .muted, label: label)
    case .unknown, .denied, .unresponsive: return Pill(tone: .warning, label: label)
    }
  }

  /// Read-only consent summary. The history flag describes the setting, never an active connection.
  var summaryPill: Pill {
    guard threadMemoryEnabled else { return connectorPill }
    guard connectorEnabled else { return Pill(tone: .warning, label: "Mail aus · verlauf an") }
    let connector = connectorPill
    return Pill(tone: connector.tone, label: "\(connector.label) · verlauf an")
  }

  var connectorDetail: String {
    isConnectorPending
      ? MailMemoryCopy.automationPending : MailMemoryCopy.automationDetail(effectiveAutomation)
  }

  /// Reading the grant needs a connected connector; a pending call owns the state meanwhile.
  var canCheck: Bool { connectorEnabled && !isConnectorPending && !isChecking }

  var canToggleConnector: Bool { !isConnectorPending && !isChecking }

  var offersSystemSettings: Bool { effectiveAutomation == .denied }

  // MARK: - Mail history

  var capture: Capture {
    guard threadMemoryEnabled else { return .off }
    if let store {
      switch store.status {
      case .unavailable: return .unavailable(store.failure)
      case .capReached: return .paused(threads: store.threadCount, bytes: store.totalBytes)
      case .ready, .notLoaded, .disabled: break
      }
    }
    guard connectorEnabled else { return .waitingForConnector }
    guard effectiveAutomation == .granted else { return .waitingForAccess }
    guard let store, store.status == .ready else { return .loading }
    return .stored(threads: store.threadCount, bytes: store.totalBytes)
  }

  var capturePill: Pill {
    switch capture {
    case .off: return Pill(tone: .muted, label: "aus")
    case .waitingForConnector: return Pill(tone: .warning, label: "Apple Mail fehlt")
    case .waitingForAccess: return Pill(tone: .warning, label: "wartet auf zugriff")
    case .loading: return Pill(tone: .working, label: "lädt …")
    case .stored(let threads, _):
      let label = threads == 0 ? "an · noch leer" : "an · \(MailMemoryCopy.threadCount(threads))"
      return Pill(tone: .ready, label: label)
    case .paused: return Pill(tone: .warning, label: "pausiert")
    case .unavailable: return Pill(tone: .warning, label: "nicht lesbar")
    }
  }

  var captureDetail: String {
    switch capture {
    case .off:
      return "nichts wird gespeichert oder genutzt. falls schon mails gespeichert sind, bleiben sie "
        + "liegen — verwalten geht auch bei aus."
    case .waitingForConnector:
      return "an, aber Apple Mail ist nicht verbunden. gespeichert wird erst nach dem "
        + "verbinden."
    case .waitingForAccess:
      return "an, aber der zugriff auf Apple Mail steht noch aus. gespeichert wird erst nach "
        + "der freigabe."
    case .loading:
      return "lade den stand …"
    case .stored(let threads, let bytes):
      return threads == 0
        ? "noch nichts gespeichert."
        : "\(MailMemoryCopy.threadCount(threads)) · \(MailMemoryCopy.byteCount(bytes)) gespeichert."
    case .paused(let threads, let bytes):
      return "pausiert, limit erreicht (\(MailMemoryCopy.threadCount(threads)) · "
        + "\(MailMemoryCopy.byteCount(bytes))). vorhandene threads bleiben."
    case .unavailable(let failure):
      return MailMemoryCopy.failure(failure ?? .ioFailure, action: .load)
        ?? "der mail-speicher ist gerade nicht lesbar."
    }
  }
}
