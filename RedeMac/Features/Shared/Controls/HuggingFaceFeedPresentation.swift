import Foundation

/// How the live Hugging Face feed reads in the models hub: loading, a list, an honestly empty list,
/// or one of the failures. Pure. The failure kinds mirror what the feed service can tell apart
/// (offline, HTTP status, unreadable response, transport) so „no models“ is never conflated with
/// „could not ask“. `HuggingFaceFeedSnapshot.init(manager:visibleModelCount:)` is the one adapter
/// from the manager's state; everything else renders only this snapshot.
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
  var lastChecked: Date?
  /// When the feed last answered successfully; any rows shown come from that answer.
  var lastSucceeded: Date?
  var issue: HuggingFaceFeedIssue?
}

extension HuggingFaceFeedSnapshot {
  /// Builds the snapshot from the manager's non-persisted check outcome. A failed check keeps the
  /// rows of the last successful one, so `issue` and `lastSucceeded` can both be set; the rows
  /// shown then carry their own age instead of a fresh-looking date.
  @MainActor
  init(manager: LocalModelManager, visibleModelCount: Int) {
    self.init(
      isFetching: manager.isFetchingHuggingFace,
      visibleModelCount: visibleModelCount,
      lastChecked: manager.huggingFaceLastChecked,
      lastSucceeded: manager.huggingFaceLastSucceeded,
      issue: manager.huggingFaceFailure.map { HuggingFaceFeedIssue($0) })
  }
}

extension HuggingFaceFeedIssue {
  init(_ error: HuggingFaceModelService.FetchError) {
    switch error {
    case .offline: self = .offline
    case .http(let statusCode): self = .http(status: statusCode)
    case .invalidResponse: self = .invalidResponse
    case .transport: self = .transport
    }
  }
}

enum HuggingFaceFeedPresentation {
  enum State: Equatable {
    case loading
    case list
    /// The feed answered and nothing is left to show.
    case empty
    /// No outcome yet: the feed was not asked, or the request was cancelled before it answered.
    /// Never shown after a success or a failure — those are `.empty` / `.list` / `.failed`.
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
      guard snapshot.lastChecked != nil else { return nil }
      return "der katalog hat noch nicht geantwortet — „neu laden“ fragt erneut."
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
