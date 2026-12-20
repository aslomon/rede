import UIKit

/// The inputs a parent controls. Everything else (page, shift override, emoji panel) is local state.
struct KeyFieldConfig: Equatable {
  var uppercase: Bool
  var keyboardType: UIKeyboardType
  var returnKey: UIReturnKeyType
  var needsGlobe: Bool
  var split: Bool
  var recording: Bool
  var largerLetters = false
  var numberRow = false
  var compactAlphabet = false
  var previews = true
  var showsMicrophone = true
  var handleWidth: CGFloat = 0
  var edgeMargin: CGFloat = 0
}

/// One UIView owns every touch, so two thumbs, slides and gestures never fight a gesture-recognizer system.
@MainActor
final class KeyboardSurfaceView: UIView, UIInputViewAudioFeedback {
  var onAction: (KeyAction) -> Void = { _ in }
  var prediction: @MainActor () -> LetterPrediction = { .none }
  var config = KeyFieldConfig(
    uppercase: false, keyboardType: .default, returnKey: .default,
    needsGlobe: false, split: false, recording: false)
  var page: KeyPage = .letters
  var shift = ShiftState()
  var emojiCategory = 0

  var rows: [RowSpec] = []
  var geometry = KeyGeometry.empty
  var keyViews: [KeyView] = []
  var contents: [KeyContent] = []
  var builtContext: KeyContext?

  var sessions: [ObjectIdentifier: TouchSession] = [:]
  weak var border: KeyboardBorder?
  var edgeTouch: EdgeTouch?
  var fieldWidth: CGFloat { max(0, bounds.width - config.edgeMargin) }
  var keyWidth: CGFloat { max(0, fieldWidth - config.handleWidth) }
  var popupPool: [KeyPopupView] = []
  var heldShiftTouch: ObjectIdentifier?
  var shiftUsedWhileHeld = false
  var lastShiftTap: TimeInterval = 0
  var lastLetterDown: TimeInterval?
  var isCursorMode = false

  let emojiPanel = EmojiPanelView()
  lazy var feedback = KeyFeedback(view: self)
  var accessibilityKeyElements: [KeyAccessibilityElement] = []

  var enableInputClicksWhenVisible: Bool { true }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isMultipleTouchEnabled = true
    backgroundColor = .clear
    clipsToBounds = false
    addSubview(emojiPanel)
    popupPool = [KeyPopupView(), KeyPopupView()]
    emojiPanel.onSelect = { [weak self] emoji in
      guard let self, !self.config.recording else { return }
      self.feedback.press(.letter)
      self.onAction(.insert(emoji))
    }
    emojiPanel.onCategoryChange = { [weak self] index in
      self?.emojiCategory = index
      self?.refreshContent()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  // MARK: Configuration

  static func initialPage(for type: UIKeyboardType) -> KeyPage {
    switch type {
    case .numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad: .pad
    case .numbersAndPunctuation: .numbers
    default: .letters
    }
  }

  /// Diffing update: structure only rebuilds when the keyboard type, return key, globe, split, width class or
  /// one of the layout options changes. Case and recording changes just repaint, so a finger already down —
  /// above all the held waveform key — is never interrupted.
  func apply(_ new: KeyFieldConfig) {
    let old = config
    if old.keyboardType != new.keyboardType || old.handleWidth != new.handleWidth
      || old.edgeMargin != new.edgeMargin || old.split != new.split || old.returnKey != new.returnKey {
      lastLetterDown = nil
      cancelEdgeTouch()
    }
    config = new
    guard old != new || builtContext == nil else { return }
    // A recording started: nothing but the held waveform key may still be mid-gesture.
    if new.recording, !old.recording {
      if edgeTouch?.started != true { cancelEdgeTouch() }
      cancelSessions { $0.mode != .speaking }
    }
    if old.keyboardType != new.keyboardType {
      page = Self.initialPage(for: new.keyboardType)
      shift = ShiftState()
    }
    if old.uppercase != new.uppercase, shift.override == .upperOnce || shift.override == .off {
      shift.override = .follow
    }
    setNeedsLayout()
    if builtContext != nil { refreshContent() }
  }

  private func makeContext() -> KeyContext {
    // Changing the gesture must never add a column and make letters narrower.
    let width = config.showsMicrophone ? keyWidth : fieldWidth - 20
    let alphabetic = page == .letters || page == .numbers || page == .symbols
    return KeyContext(
      keyboardType: config.keyboardType, returnKey: config.returnKey, needsGlobe: config.needsGlobe,
      split: config.split && width >= (config.showsMicrophone ? KeyMetrics.splitWidth : 500) && alphabetic,
      // Compact alphabet forces ten columns at any width; umlauts live behind hold / swipe-up.
      dedicatedUmlauts: width >= KeyMetrics.dedicatedUmlautWidth && !config.compactAlphabet,
      page: page, numberRow: config.numberRow && alphabetic, larger: config.largerLetters,
      showsMicrophone: config.showsMicrophone)
  }

  // MARK: Layout

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.width > 0, bounds.height > 0 else { return }
    if let edgeTouch, edgeTouch.width != fieldWidth || edgeTouch.height != bounds.height {
      cancelEdgeTouch()
    }
    let context = makeContext()
    let rebuilt = context != builtContext
    if rebuilt {
      if builtContext != nil { cancelEdgeTouch() }
      // The held waveform and a 123 slide outlive the rebuild; every other finger ends here.
      cancelSessions { !$0.survivesRebuild }
      builtContext = context
      rows = KeyLayoutBuilder.rows(for: context)
    }
    geometry = KeyGeometry(
      rows: rows, size: CGSize(width: keyWidth, height: bounds.height), split: context.split,
      metrics: context.larger ? .large : .standard)
    if rebuilt || keyViews.count != geometry.keys.count { rebuildViews() }
    UIView.performWithoutAnimation {
      for (view, placed) in zip(keyViews, geometry.keys) {
        view.cornerRadiusValue = geometry.metrics.cornerRadius
        // bounds + center, not frame: a key mid-press carries a scale transform.
        view.bounds = CGRect(origin: .zero, size: placed.visual.size)
        view.center = CGPoint(x: placed.visual.midX, y: placed.visual.midY)
      }
      layoutEmojiPanel()
    }
    if rebuilt {
      remapSurvivingSessions()
      refreshContent()
      if UIAccessibility.isVoiceOverRunning {
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
      }
    } else {
      refreshAccessibilityFrames()
    }
  }

  private func rebuildViews() {
    keyViews.forEach { $0.removeFromSuperview() }
    keyViews = geometry.keys.map { _ in KeyView() }
    for view in keyViews { insertSubview(view, at: 0) }
  }

  private func layoutEmojiPanel() {
    let showing = page == .emoji
    emojiPanel.isHidden = !showing
    guard showing else { return }
    let rowHeight =
      (bounds.height - KeyMetrics.topInset - KeyMetrics.bottomInset) / CGFloat(max(rows.count, 1))
    emojiPanel.frame = CGRect(
      x: 0, y: KeyMetrics.topInset, width: keyWidth, height: rowHeight * 3)
  }

  // MARK: Touch entry points (logic lives in the +Touch extensions)

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { handleBegan(touches) }
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { handleMoved(touches) }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { handleEnded(touches) }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    handleCancelled(touches)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { cancelAllSessions() }
  }
}
