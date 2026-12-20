import UIKit

/// Per-finger state. Sessions are keyed by `UITouch`, so two thumbs are fully independent.
struct TouchSession {
  enum Mode: Equatable {
    case pending
    case callout(selection: Int?)
    case cursor
    case wordDelete(steps: Int)
    case repeating
    case shiftHold
    /// The held waveform key: the dictation is running for as long as this finger is down.
    case speaking
    /// A finger that went down on a page toggle and is now choosing one key on the page it opened.
    case pageSlide(home: KeyPage)
  }

  var start: CGPoint
  var startKey: Int
  var currentKey: Int
  var stableLanding = false
  var quickRollUntil: TimeInterval = 0
  var mode: Mode = .pending
  var lastX: CGFloat
  /// Newest x of the finger, kept so a hold that fires late still knows where the finger is.
  var latestX: CGFloat
  var cursorRemainder: CGFloat = 0
  var emittedMoves = 0
  /// The zone last reported through `.speechDrag`: -1 lock, 0 neutral, 1 cancel.
  var speechZone = 0
  /// Travel that arms lock (left) / cancel (right), capped by the room left on screen so both stay reachable.
  var speechEngage: (left: CGFloat, right: CGFloat) = (KeyMetrics.speechEngage, KeyMetrics.speechEngage)
  var hold: Task<Void, Never>?
  var popup: KeyPopupView?
  var defaultAlternateOnSwipe = false

  init(start: CGPoint, startKey: Int) {
    self.start = start
    self.startKey = startKey
    self.currentKey = startKey
    self.lastX = start.x
    self.latestX = start.x
  }

  /// These sessions keep running across a structural rebuild (page change, new configuration).
  var survivesRebuild: Bool {
    switch mode {
    case .speaking, .pageSlide: true
    default: false
    }
  }
}

/// How a finger's life ended.
enum TouchEnd {
  /// Lifted at a point.
  case lifted(CGPoint)
  /// Committed because another finger landed: no lift point yet.
  case committedEarly
  /// The system took the touch away (call, gesture, app switch).
  case interrupted
  /// The keyboard itself ended it (teardown, a recording started, new structure).
  case discarded

  var commits: Bool {
    switch self {
    case .lifted, .committedEarly: true
    case .interrupted, .discarded: false
    }
  }

  var point: CGPoint? {
    if case .lifted(let point) = self { return point }
    return nil
  }
}
