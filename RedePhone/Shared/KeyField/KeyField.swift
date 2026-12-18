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
  case startSpeech, finishSpeech, cancelSpeech
}

/// The shared key field: fills the proposed width, height is fixed per width (156…196 pt, four rows).
public struct KeyField: View {
  public let uppercase: Bool
  public let keyboardType: UIKeyboardType
  public let returnKey: UIReturnKeyType
  public let needsGlobe: Bool
  public let split: Bool
  public let recording: Bool
  public let feedback: Bool
  public let action: (KeyAction) -> Void

  public init(
    uppercase: Bool,
    keyboardType: UIKeyboardType,
    returnKey: UIReturnKeyType,
    needsGlobe: Bool,
    split: Bool,
    recording: Bool,
    feedback: Bool = true,
    action: @escaping (KeyAction) -> Void
  ) {
    self.uppercase = uppercase
    self.keyboardType = keyboardType
    self.returnKey = returnKey
    self.needsGlobe = needsGlobe
    self.split = split
    self.recording = recording
    self.feedback = feedback
    self.action = action
  }

  /// Height the field takes at a given width, for owners that need to reserve it up front.
  public static func height(forWidth width: CGFloat) -> CGFloat {
    KeyMetrics.height(forWidth: width)
  }

  public var body: some View {
    KeyFieldRepresentable(
      config: KeyFieldConfig(
        uppercase: uppercase, keyboardType: keyboardType, returnKey: returnKey,
        needsGlobe: needsGlobe, split: split, recording: recording),
      feedback: feedback, action: action)
  }
}

struct KeyFieldRepresentable: UIViewRepresentable {
  let config: KeyFieldConfig
  let feedback: Bool
  let action: (KeyAction) -> Void

  func makeUIView(context: Context) -> KeyboardSurfaceView {
    let view = KeyboardSurfaceView()
    view.feedback.enabled = feedback
    view.onAction = action
    view.apply(config)
    return view
  }

  /// Cheap diff: refresh the closure every time, repaint only what changed.
  func updateUIView(_ view: KeyboardSurfaceView, context: Context) {
    view.feedback.enabled = feedback
    view.onAction = action
    view.apply(config)
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiView: KeyboardSurfaceView, context: Context)
    -> CGSize? {
    let proposed = proposal.width ?? uiView.bounds.width
    let width = proposed.isFinite && proposed > 0 ? proposed : 390
    return CGSize(width: width, height: proposal.height ?? KeyMetrics.height(forWidth: width))
  }

  static func dismantleUIView(_ view: KeyboardSurfaceView, coordinator: ()) {
    view.cancelAllSessions()
  }
}
