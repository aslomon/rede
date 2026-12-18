import UIKit

/// The inputs a parent controls. Everything else (page, shift override, emoji panel) is local state.
struct KeyFieldConfig: Equatable {
  var uppercase: Bool
  var keyboardType: UIKeyboardType
  var returnKey: UIReturnKeyType
  var needsGlobe: Bool
  var split: Bool
  var recording: Bool
}

/// One UIView owns every touch, so two thumbs, slides and gestures never fight a gesture-recognizer system.
@MainActor
final class KeyboardSurfaceView: UIView, UIInputViewAudioFeedback {
  var onAction: (KeyAction) -> Void = { _ in }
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
  var popupPool: [KeyPopupView] = []
  var heldShiftTouch: ObjectIdentifier?
  var shiftUsedWhileHeld = false
  var lastShiftTap: TimeInterval = 0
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
      self?.feedback.tap()
      self?.onAction(.insert(emoji))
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

  /// Diffing update: structure only rebuilds when the keyboard type, return key, globe, split or width class changes.
  /// Case and recording changes just repaint, so a second thumb already down is never interrupted.
  func apply(_ new: KeyFieldConfig) {
    let old = config
    config = new
    guard old != new || builtContext == nil else { return }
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
    let width = bounds.width
    return KeyContext(
      keyboardType: config.keyboardType, returnKey: config.returnKey, needsGlobe: config.needsGlobe,
      split: config.split && width >= KeyMetrics.splitWidth
        && (page == .letters || page == .numbers || page == .symbols),
      dedicatedUmlauts: width >= KeyMetrics.dedicatedUmlautWidth, page: page)
  }

  // MARK: Layout

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.width > 0, bounds.height > 0 else { return }
    let context = makeContext()
    let rebuilt = context != builtContext
    if rebuilt {
      cancelAllSessions()
      builtContext = context
      rows = KeyLayoutBuilder.rows(for: context)
    }
    geometry = KeyGeometry(rows: rows, size: bounds.size, split: context.split)
    if rebuilt || keyViews.count != geometry.keys.count { rebuildViews() }
    UIView.performWithoutAnimation {
      for (view, placed) in zip(keyViews, geometry.keys) { view.frame = placed.visual }
      layoutEmojiPanel()
    }
    if rebuilt {
      refreshContent()
      if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .layoutChanged, argument: nil) }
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
    let rowHeight = (bounds.height - KeyMetrics.topInset - KeyMetrics.bottomInset) / 4
    emojiPanel.frame = CGRect(
      x: 0, y: KeyMetrics.topInset, width: bounds.width, height: rowHeight * 3)
  }

  // MARK: Content

  func refreshContent() {
    guard geometry.keys.count == keyViews.count else { return }
    let uppercase = shift.isUppercase(parent: config.uppercase)
    contents = geometry.keys.map { resolveContent($0.spec, uppercase: uppercase) }
    for index in keyViews.indices {
      keyViews[index].configure(style: geometry.keys[index].spec.style, content: contents[index])
      keyViews[index].isHidden = geometry.keys[index].spec.isInert
    }
    refreshAccessibility()
  }

  private func resolveContent(_ spec: KeySpec, uppercase: Bool) -> KeyContent {
    let rowHeight = bounds.height / 4
    let letterSize = page == .pad ? 26 : min(max(rowHeight * 0.52, 20), 25)
    var content = KeyContent(font: KeyFont.rounded(letterSize, .medium))
    switch spec.kind {
    case .character(let base):
      content.text = spec.isCased ? KeyAlternates.cased(base, uppercase: uppercase) : base
    case .shift:
      content.symbol = shift.isCapsLock ? "capslock.fill" : (uppercase ? "shift.fill" : "shift")
      content.isOn = uppercase
    case .microphone:
      content.symbol = config.recording ? "stop.fill" : "waveform"
      content.isRecording = config.recording
      content.symbolSize = 19
    case .category(let index):
      content.text = EmojiCatalog.categories[index].icon
      content.font = .systemFont(ofSize: 21)
      content.isOn = index == emojiCategory
    case .space:
      content.symbol = "space"
      content.symbolSize = 21
    case .spacer, .blank:
      break
    default:
      content.text = spec.label
      content.symbol = spec.symbol
      content.font = KeyFont.rounded(15, spec.style == .action ? .semibold : .medium)
    }
    return content
  }

  // MARK: Touch entry points (logic lives in KeyboardSurfaceView+Touch)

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
