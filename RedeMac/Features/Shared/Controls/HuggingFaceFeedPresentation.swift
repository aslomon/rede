import Foundation

/// How the live Hugging Face feed reads in the models hub: loading, a list, an honestly empty list,
/// or one of the failures. Pure. The failure kinds mirror what the feed service can tell apart
/// (offline, HTTP status, unreadable response, transport) so „no models“ is never conflated with
/// „could not ask“. `HuggingFaceFeedSnapshot.init(manager:)` is the one adapter from the manager's
/// state; everything else renders only this snapshot.
enum HuggingFaceFeedIssue: Equatable {
  case offline
  case http(status: Int)
  case invalidResponse
  case transport
}

struct HuggingFaceFeedSnapshot: Equatable {
  var isFetching = false
  /// Rows that survive the hub's filters (not installed, not too large for this Mac).
  var visibleModelCount = 0
  /// When the feed was last asked, whatever the outcome.
  var lastChecked: Date? = nil
  /// When the feed last answered successfully; any rows shown come from that answer.
  var lastSucceeded: Date? = nil
  var issue: HuggingFaceFeedIssue? = nil
}

extension HuggingFaceFeedSnapshot {
  /// Builds the snapshot from the manager. Until the manager reports its check outcome, only the
  /// facts it already exposes are known — the date and failure fields stay nil, and the state
  /// then reads as „unknown“ instead of guessing between offline and empty.
  @MainActor
  init(manager: LocalModelManager, visibleModelCount: Int) {
    self.init(
      isFetching: manager.isFetchingHuggingFace, visibleModelCount: visibleModelCount)
  }
}

enum HuggingFaceFeedPresentation {
  enum State: Equatable {
    case loading
    case list
    /// The feed answered and nothing is left to show.
    case empty
    /// The manager reports no outcome: the feed was empty, failed or not asked yet — none of these
    /// is claimed. Replaced by `.empty` / `.failed` once the manager exposes the check result.
    case unknown
    case failed(HuggingFaceFeedIssue)
  }

  /// What the feed covers, stated next to its title so nobody reads it as „all new models“.
  static let scopeLine = "nur ggml-org · Q4_K_M / Q4_0 · begrenzte stichprobe, kein vollständiger katalog"

  static func state(for snapshot: HuggingFaceFeedSnapshot) -> State {
    if snapshot.isFetching { return .loading }
    if let issue = snapshot.issue { return .failed(issue) }
    if snapshot.visibleModelCount > 0 { return .list }
    if snapshot.lastSucceeded != nil { return .empty }
    return .unknown
  }

  /// One calm line for the current state. Failures are orange in the view; nothing here is red.
  static func message(for snapshot: HuggingFaceFeedSnapshot) -> String? {
    switch state(for: snapshot) {
    case .loading: return "lädt aktuelle modelle …"
    case .list: return nil
    case .empty: return "keine zusätzlichen modelle gefunden — das ist die antwort des katalogs."
    case .unknown:
      return "keine zusätzlichen modelle zu sehen — der katalog war leer oder nicht erreichbar. "
        + "„neu laden“ fragt erneut."
    case .failed(let issue): return failureCopy(issue)
    }
  }

  static func failureCopy(_ issue: HuggingFaceFeedIssue) -> String {
    switch issue {
    case .offline:
      return "kein internet — der katalog konnte nicht geprüft werden."
    case .http(let status):
      return "der katalog antwortete mit fehler \(status)."
    case .invalidResponse:
      return "die antwort des katalogs war nicht lesbar."
    case .transport:
      return "die verbindung zum katalog wurde unterbrochen."
    }
  }

  /// `zuletzt geprüft vor 5 min`, plus the age of the rows still shown after a failed check.
  static func checkedLine(for snapshot: HuggingFaceFeedSnapshot, now: Date = Date()) -> String? {
    guard let checked = snapshot.lastChecked else { return nil }
    var line = "zuletzt geprüft \(RelativeTime.short(checked, now: now))"
    if snapshot.issue != nil, snapshot.visibleModelCount > 0, let succeeded = snapshot.lastSucceeded {
      line += " · gezeigte modelle von \(RelativeTime.short(succeeded, now: now))"
    }
    return line
  }
}
