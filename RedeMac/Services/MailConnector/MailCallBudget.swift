import Foundation

struct MailConnectorLimits: Sendable, Equatable {
  /// More selected messages than this is a bulk selection, not an opened thread.
  var maxSeeds = 3
  var maxMessages = 200
  var maxCharsPerMessage = 200_000
  var maxTotalChars = 2_000_000
  /// A message that would get fewer characters than this is skipped instead of squeezed in.
  var minMessageChars = 256
  /// Above this many visible messages, only those with the seed's subject get their headers read.
  var subjectPrefilterThreshold = 300
  var visibleCeiling = 2_000
  var headerBatch = 25
  var bodyBatch = 4
  var maxViewers = 6
  var maxMissingIDs = 200
  var perCallTimeout: Duration = .seconds(2)
  var minimumUsefulBudget: Duration = .milliseconds(50)
  var deniedBackoff: Duration = .seconds(60)
  /// Characters of the parent's opening that must reappear in a draft's quote.
  var quotePrefixLength = 60
}

/// Monotonic time source, injectable so deadline behaviour is testable without sleeping.
struct MailConnectorClock: Sendable {
  var now: @Sendable () -> Duration

  static let system: MailConnectorClock = {
    let anchor = ContinuousClock.now
    return MailConnectorClock(now: { anchor.duration(to: .now) })
  }()
}

/// Absolute budget for one capture. Every call asks for its deadline here, so many short calls
/// can never add up to more than the total: the last one is shortened, then calls stop.
struct MailCallBudget: Sendable {
  let clock: MailConnectorClock
  let start: Duration
  let total: Duration
  let perCall: Duration
  let minimum: Duration

  init(clock: MailConnectorClock, total: Duration, limits: MailConnectorLimits) {
    self.clock = clock
    self.start = clock.now()
    self.total = total
    self.perCall = limits.perCallTimeout
    self.minimum = limits.minimumUsefulBudget
  }

  var elapsed: Duration { clock.now() - start }
  var remaining: Duration { total - elapsed }
  var elapsedMs: Int { Int(elapsed / .milliseconds(1)) }

  /// nil once too little is left for a call to be worth issuing.
  func nextCallDeadline() -> Duration? {
    let left = remaining
    guard left >= minimum else { return nil }
    return min(perCall, left)
  }
}
