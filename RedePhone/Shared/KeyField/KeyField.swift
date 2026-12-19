import SwiftUI
import UIKit

/// What the keyboard asks its owner to do. Case is already applied to `.insert`; return is "\n", space is " ".
public enum KeyAction: Equatable, Sendable {
  case insert(String)
  case delete
  /// Delete back to the previous word boundary.
  case deleteWord
  /// Move the cursor by this many characters: negative = left / backwards, positive = right / forwards.
  case move(Int)
  case nextKeyboard
  /// Return to the choice of typing or speaking.
  case microphone
  case startSpeech, finishSpeech, cancelSpeech, lockSpeech
  /// Horizontal drag of the held waveform key: -1 left (lock on release), 0 neutral, 1 right (cancel on release).
  /// The second value is normalized horizontal travel within the two thresholds.
  case speechDrag(Int, CGFloat)
  /// Finger position in points from the right, lock progress and whether audio has started.
  case edgePull(EdgeMovement)
  case edgeRelease(locked: Bool)
}

/// The shared key field: fills the proposed width, height is fixed per width (156…196 pt, four rows;
/// one more row's worth when `numberRow` is on — see `height(forWidth:numberRow:)`).
public struct KeyField: View {
  public let uppercase: Bool
  public let keyboardType: UIKeyboardType
  public let returnKey: UIReturnKeyType
  public let needsGlobe: Bool
  public let split: Bool
  public let recording: Bool
  public let feedback: Bool
  /// Larger glyphs and key faces.
  public let largerLetters: Bool
  /// A digit row on top of the alphabet. The owner adds the extra row of height.
  public let numberRow: Bool
  /// Ten columns at any width, umlauts and ß behind hold / swipe-up.
  public let compactAlphabet: Bool
  /// Key preview balloons while a key is down.
  public let previews: Bool
  public let showsMicrophone: Bool
  let handleWidth: CGFloat
  let edgeMargin: CGFloat
  public let action: (KeyAction) -> Void
  private var prediction: @MainActor () -> LetterPrediction = { .none }

  func predictingLetters(_ provider: @escaping @MainActor () -> LetterPrediction) -> Self {
    var field = self
    field.prediction = provider
    return field
  }

  public init(
    uppercase: Bool,
    keyboardType: UIKeyboardType,
    returnKey: UIReturnKeyType,
    needsGlobe: Bool,
    split: Bool,
    recording: Bool,
    feedback: Bool = true,
    largerLetters: Bool = false,
    numberRow: Bool = false,
    compactAlphabet: Bool = false,
    previews: Bool = true,
    showsMicrophone: Bool = true,
    handleWidth: CGFloat = 0,
    edgeMargin: CGFloat = 0,
    action: @escaping (KeyAction) -> Void
  ) {
    self.uppercase = uppercase
    self.keyboardType = keyboardType
    self.returnKey = returnKey
    self.needsGlobe = needsGlobe
    self.split = split
    self.recording = recording
    self.feedback = feedback
    self.largerLetters = largerLetters
    self.numberRow = numberRow
    self.compactAlphabet = compactAlphabet
    self.previews = previews
    self.showsMicrophone = showsMicrophone
    self.handleWidth = handleWidth
    self.edgeMargin = edgeMargin
    self.action = action
  }

  /// Height the field takes at a given width, for owners that need to reserve it up front.
  /// With `numberRow` it is the four-row height plus one row.
  public static func height(forWidth width: CGFloat, numberRow: Bool = false) -> CGFloat {
    KeyMetrics.height(forWidth: width, numberRow: numberRow)
  }

  /// Height of one row at a given width: the extra height an owner adds for the number row.
  public static func rowHeight(forWidth width: CGFloat) -> CGFloat {
    KeyMetrics.rowHeight(forWidth: width)
  }

  public var body: some View {
    KeyFieldRepresentable(
      config: KeyFieldConfig(
        uppercase: uppercase, keyboardType: keyboardType, returnKey: returnKey,
        needsGlobe: needsGlobe, split: split, recording: recording,
        largerLetters: largerLetters, numberRow: numberRow, compactAlphabet: compactAlphabet,
        previews: previews, showsMicrophone: showsMicrophone, handleWidth: handleWidth, edgeMargin: edgeMargin),
      feedback: feedback, prediction: prediction, action: action)
  }
}

struct KeyFieldRepresentable: UIViewRepresentable {
  let config: KeyFieldConfig
  let feedback: Bool
  let prediction: @MainActor () -> LetterPrediction
  let action: (KeyAction) -> Void

  func makeUIView(context: Context) -> KeyboardSurfaceView {
    let view = KeyboardSurfaceView()
    view.feedback.enabled = feedback
    view.prediction = prediction
    view.onAction = action
    view.apply(config)
    connectBorder(to: view, context: context)
    return view
  }

  /// Cheap diff: refresh the closure every time, repaint only what changed.
  func updateUIView(_ view: KeyboardSurfaceView, context: Context) {
    view.feedback.enabled = feedback
    view.prediction = prediction
    view.onAction = action
    view.apply(config)
    connectBorder(to: view, context: context)
  }

  private func connectBorder(to view: KeyboardSurfaceView, context: Context) {
    guard let border = context.environment.keyboardBorder else { return }
    border.enabled = context.environment.isEnabled
    border.toolbarPullEnabled = context.environment.toolbarPullEnabled
    border.field = view
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiView: KeyboardSurfaceView, context: Context)
    -> CGSize? {
    let proposed = proposal.width ?? uiView.bounds.width
    let width = proposed.isFinite && proposed > 0 ? proposed : 390
    return CGSize(
      width: width,
      height: proposal.height ?? KeyMetrics.height(forWidth: width, numberRow: config.numberRow))
  }

  static func dismantleUIView(_ view: KeyboardSurfaceView, coordinator: ()) {
    if view.border?.field === view { view.border?.field = nil }
    view.cancelAllSessions()
  }
}
