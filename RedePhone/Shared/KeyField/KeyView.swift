import UIKit

/// Purely visual key. It never receives touches; the surface owns all touch handling.
@MainActor
final class KeyView: UIView {
  private let label = UILabel()
  private let icon = UIImageView()
  private let ring = CALayer()
  private(set) var style: KeyStyle = .letter
  private var isOn = false
  private var isRecording = false

  var cornerRadiusValue: CGFloat = KeyMetrics.cornerRadius {
    didSet { layer.cornerRadius = cornerRadiusValue }
  }

  /// Press-in is a short, interruptible dip; release settles back. Reduce Motion keeps only the fill change.
  var isPressed = false {
    didSet {
      guard isPressed != oldValue else { return }
      let reduced = KeyMotion.reduced
      let scale: CGFloat = isPressed && !reduced ? 0.92 : 1
      let duration = reduced ? 0 : (isPressed ? KeyMotion.pressIn : KeyMotion.release)
      if isPressed { refreshFill() }
      UIView.animate(
        withDuration: duration, delay: 0,
        usingSpringWithDamping: isPressed ? 1 : 0.72, initialSpringVelocity: 0,
        options: [.allowUserInteraction, .beginFromCurrentState]
      ) {
        if !self.isPressed { self.refreshFill() }
        self.transform = CGAffineTransform(scaleX: scale, y: scale)
          .translatedBy(x: 0, y: self.isPressed && !reduced ? 1.5 : 0)
      }
    }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    layer.cornerCurve = .continuous
    layer.cornerRadius = KeyMetrics.cornerRadius
    layer.shadowOffset = CGSize(width: 0, height: 1)
    layer.shadowRadius = 0
    layer.shadowOpacity = 0
    label.textAlignment = .center
    label.adjustsFontSizeToFitWidth = true
    label.minimumScaleFactor = 0.6
    icon.contentMode = .center
    ring.borderWidth = 1.5
    ring.cornerCurve = .continuous
    ring.isHidden = true
    layer.addSublayer(ring)
    addSubview(label)
    addSubview(icon)
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: KeyView, _) in
      view.refreshColors()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  override func layoutSubviews() {
    super.layoutSubviews()
    layoutGlyphs()
    layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath
    ring.frame = bounds.insetBy(dx: 2, dy: 2)
    ring.cornerRadius = max(layer.cornerRadius - 2, 2)
  }

  func configure(style: KeyStyle, content: KeyContent) {
    self.style = style
    isOn = content.isOn
    label.font = content.font
    label.text = content.text
    label.isHidden = content.text == nil
    if let symbol = content.symbol {
      // The action key's symbol matches the weight of its semibold word.
      let configuration = UIImage.SymbolConfiguration(
        pointSize: content.symbolSize, weight: style == .action ? .semibold : .medium)
      icon.image = UIImage(systemName: symbol, withConfiguration: configuration)
    } else {
      icon.image = nil
    }
    icon.isHidden = content.symbol == nil
    setRecording(content.isRecording)
    refreshFill()
    setNeedsLayout()
  }

  /// One glyph fills the key. A symbol with a word (send, search) is set as a centred pair; when
  /// the pair does not fit, even with the word slightly condensed, the symbol stays alone and the
  /// word remains the spoken name.
  private func layoutGlyphs() {
    label.frame = bounds.insetBy(dx: 2, dy: 0)
    icon.frame = bounds
    guard let image = icon.image, let text = label.text, !text.isEmpty else { return }
    let spacing: CGFloat = 4
    let padding: CGFloat = 6
    let iconWidth = ceil(image.size.width)
    let font: UIFont = label.font ?? KeyFont.rounded(15, .semibold)
    let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
    let room = bounds.width - 2 * padding - iconWidth - spacing
    guard room >= textWidth * Self.pairCondenseLimit else {
      label.isHidden = true
      return
    }
    label.isHidden = false
    let wordWidth = min(textWidth, room)
    let start = (bounds.width - iconWidth - spacing - wordWidth) / 2
    icon.frame = CGRect(x: start, y: 0, width: iconWidth, height: bounds.height)
    label.frame = CGRect(
      x: start + iconWidth + spacing, y: 0, width: wordWidth, height: bounds.height)
  }

  /// How far the word of a symbol-and-word pair may shrink before the symbol stands alone.
  private static let pairCondenseLimit: CGFloat = 0.88

  /// Fades glyphs while the space bar acts as a trackpad.
  func setDimmed(_ dimmed: Bool) {
    UIView.animate(
      withDuration: KeyMotion.reduced ? 0 : 0.15, delay: 0,
      options: [.allowUserInteraction, .beginFromCurrentState]
    ) {
      self.label.alpha = dimmed ? 0.25 : 1
      self.icon.alpha = dimmed ? 0.25 : 1
    }
  }

  // MARK: Appearance

  private func refreshColors() {
    refreshFill()
    layer.shadowColor = KeyPalette.shadow.resolvedColor(with: traitCollection).cgColor
  }

  private func refreshFill() {
    let fill: UIColor
    let glyph: UIColor
    switch style {
    case .letter:
      fill = isPressed ? KeyPalette.violet : KeyPalette.letterFill
      glyph = isPressed ? .white : KeyPalette.glyph
    case .function:
      fill = (isPressed || isOn) ? KeyPalette.violet : KeyPalette.functionFill
      glyph = (isPressed || isOn) ? .white : KeyPalette.glyph
    case .mic:
      fill =
        isRecording ? KeyPalette.ink : (isPressed ? KeyPalette.violetPressed : KeyPalette.violet)
      glyph = isRecording ? KeyPalette.lime : .white
    case .action:
      fill = KeyPalette.actionFill.withAlphaComponent(isPressed ? 0.8 : 1)
      glyph = KeyPalette.actionText
    }
    backgroundColor = fill
    label.textColor = glyph
    icon.tintColor = glyph
    layer.shadowColor = KeyPalette.shadow.resolvedColor(with: traitCollection).cgColor
    ring.borderColor = KeyPalette.lime.cgColor
  }

  private func setRecording(_ recording: Bool) {
    guard recording != isRecording else { return }
    isRecording = recording
    ring.isHidden = !recording
    ring.removeAllAnimations()
    guard recording, !KeyMotion.reduced else { return }
    let pulse = CABasicAnimation(keyPath: "opacity")
    pulse.fromValue = 1
    pulse.toValue = 0.25
    pulse.duration = 1.0
    pulse.autoreverses = true
    pulse.repeatCount = .infinity
    pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    ring.add(pulse, forKey: "pulse")
  }
}
