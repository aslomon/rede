import UIKit

/// Key preview balloon and the alternates callout. One instance per finger; frames live in the surface's coordinates.
@MainActor
final class KeyPopupView: UIView {
  private let shape = CAShapeLayer()
  private let highlight = CALayer()
  private var labels: [UILabel] = []
  /// Cell rectangles in surface coordinates, ordered by option index (index 0 sits above the pressed key).
  private(set) var cellFrames: [CGRect] = []
  private var selected: Int?

  /// 1 = standard, larger with "larger letters". Set by the surface before showing.
  var scale: CGFloat = 1
  /// Corner radius of the key the neck joins, so the balloon follows the key face exactly.
  var keyRadius: CGFloat = KeyMetrics.cornerRadius
  private var bubbleHeight: CGFloat { 54 * scale }
  private let neckGap: CGFloat = 4
  private let pad: CGFloat = 6

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isHidden = true
    shape.shadowOpacity = 0.28
    shape.shadowRadius = 6
    shape.shadowOffset = CGSize(width: 0, height: 2)
    shape.lineWidth = 0.5
    highlight.backgroundColor = KeyPalette.violet.cgColor
    highlight.cornerRadius = 9
    highlight.cornerCurve = .continuous
    highlight.isHidden = true
    layer.addSublayer(shape)
    layer.addSublayer(highlight)
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: KeyPopupView, _) in
      view.refreshColors()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  // MARK: Showing

  func showPreview(_ text: String, over key: CGRect, in bounds: CGRect, topLimit: CGFloat) {
    let width = max(key.width + 18 * scale, 46 * scale)
    var bubble = CGRect(
      x: key.midX - width / 2, y: key.minY - bubbleHeight - neckGap, width: width,
      height: bubbleHeight)
    bubble = fit(bubble, in: bounds, topLimit: topLimit)
    cellFrames = [bubble]
    present(bubble: bubble, key: key, options: [text], size: 34 * scale)
    setSelected(nil)
  }

  func showCallout(
    _ options: [String], over key: CGRect, in bounds: CGRect, topLimit: CGFloat, selection: Int?
  ) {
    let cellWidth = max(key.width * 1.1, 36 * scale)
    let width = CGFloat(options.count) * cellWidth + 2 * pad
    let extendsRight = key.midX < bounds.midX
    var minX =
      extendsRight ? key.midX - cellWidth / 2 - pad : key.midX + cellWidth / 2 + pad - width
    minX = min(max(minX, bounds.minX + 2), bounds.maxX - 2 - width)
    let bubble = fit(
      CGRect(x: minX, y: key.minY - bubbleHeight - neckGap, width: width, height: bubbleHeight),
      in: bounds, topLimit: topLimit)
    cellFrames = options.indices.map { index in
      let originX =
        extendsRight
        ? bubble.minX + pad + CGFloat(index) * cellWidth
        : bubble.maxX - pad - CGFloat(index + 1) * cellWidth
      return CGRect(x: originX, y: bubble.minY + 5, width: cellWidth, height: bubble.height - 10)
    }
    present(bubble: bubble, key: key, options: options, size: 25 * scale)
    setSelected(selection)
  }

  func hide() {
    layer.removeAllAnimations()
    alpha = 1
    transform = .identity
    isHidden = true
    selected = nil
  }

  /// Index of the cell nearest to an x position.
  func nearestCell(toX coordinate: CGFloat) -> Int? {
    cellFrames.indices.min { abs(cellFrames[$0].midX - coordinate) < abs(cellFrames[$1].midX - coordinate) }
  }

  func setSelected(_ index: Int?) {
    selected = index
    let valid = index.flatMap { cellFrames.indices.contains($0) ? $0 : nil }
    highlight.isHidden = valid == nil || cellFrames.count < 2
    if let valid {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      highlight.frame = cellFrames[valid].offsetBy(dx: -frame.minX, dy: -frame.minY)
      CATransaction.commit()
    }
    for (position, label) in labels.enumerated() where position < cellFrames.count {
      label.textColor = (position == valid && cellFrames.count > 1) ? .white : KeyPalette.glyph
    }
  }

  // MARK: Drawing

  private func fit(_ rect: CGRect, in bounds: CGRect, topLimit: CGFloat) -> CGRect {
    var fitted = rect
    fitted.origin.x = min(max(fitted.minX, bounds.minX + 2), bounds.maxX - 2 - fitted.width)
    fitted.origin.y = max(fitted.minY, topLimit)
    return fitted
  }

  private func present(bubble: CGRect, key: CGRect, options: [String], size: CGFloat) {
    let neck = bubble.maxY < key.minY - 2
    let union = neck ? bubble.union(key) : bubble
    if !isHidden {
      layer.removeAllAnimations()
      alpha = 1
      transform = .identity
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    frame = union.insetBy(dx: -8, dy: -8)
    let local = { (rect: CGRect) in rect.offsetBy(dx: -self.frame.minX, dy: -self.frame.minY) }
    shape.frame = bounds
    let path =
      neck
      ? balloonPath(bubble: local(bubble), key: local(key))
      : UIBezierPath(roundedRect: local(bubble), cornerRadius: 10)
    shape.path = path.cgPath
    shape.shadowPath = path.cgPath
    refreshColors()
    CATransaction.commit()
    while labels.count < options.count {
      let label = UILabel()
      label.textAlignment = .center
      label.adjustsFontSizeToFitWidth = true
      label.minimumScaleFactor = 0.6
      addSubview(label)
      labels.append(label)
    }
    for (index, label) in labels.enumerated() {
      guard index < options.count else {
        label.isHidden = true
        continue
      }
      label.isHidden = false
      label.font = KeyFont.rounded(size)
      label.text = options[index]
      label.frame = local(options.count == 1 ? bubble : cellFrames[index]).insetBy(dx: 2, dy: 0)
    }
    reveal()
  }

  /// A fresh preview rises 4 pt and settles in 110 ms; moving between keys while already visible is instant.
  private func reveal() {
    guard isHidden else { return }
    isHidden = false
    guard !KeyMotion.reduced else { return }
    alpha = 0
    transform = CGAffineTransform(translationX: 0, y: 4).scaledBy(x: 0.94, y: 0.94)
    UIView.animate(
      withDuration: KeyMotion.popupIn, delay: 0,
      options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]
    ) {
      self.alpha = 1
      self.transform = .identity
    }
  }

  /// Bubble joined to the pressed key by a smooth neck, like the system keyboard.
  private func balloonPath(bubble: CGRect, key: CGRect) -> UIBezierPath {
    let radius: CGFloat = 10
        let neckTop = bubble.maxY
    let path = UIBezierPath()
    path.move(to: CGPoint(x: bubble.minX + radius, y: bubble.minY))
    path.addLine(to: CGPoint(x: bubble.maxX - radius, y: bubble.minY))
    path.addArc(
      withCenter: CGPoint(x: bubble.maxX - radius, y: bubble.minY + radius), radius: radius,
      startAngle: -.pi / 2, endAngle: 0, clockwise: true)
    path.addLine(to: CGPoint(x: bubble.maxX, y: neckTop - radius))
    path.addCurve(
      to: CGPoint(x: key.maxX, y: key.minY + keyRadius),
      controlPoint1: CGPoint(x: bubble.maxX, y: neckTop + 8),
      controlPoint2: CGPoint(x: key.maxX, y: key.minY - 10))
    path.addArc(
      withCenter: CGPoint(x: key.maxX - keyRadius, y: key.maxY - keyRadius), radius: keyRadius,
      startAngle: 0, endAngle: .pi / 2, clockwise: true)
    path.addLine(to: CGPoint(x: key.minX + keyRadius, y: key.maxY))
    path.addArc(
      withCenter: CGPoint(x: key.minX + keyRadius, y: key.maxY - keyRadius), radius: keyRadius,
      startAngle: .pi / 2, endAngle: .pi, clockwise: true)
    path.addLine(to: CGPoint(x: key.minX, y: key.minY + keyRadius))
    path.addCurve(
      to: CGPoint(x: bubble.minX, y: neckTop - radius),
      controlPoint1: CGPoint(x: key.minX, y: key.minY - 10),
      controlPoint2: CGPoint(x: bubble.minX, y: neckTop + 8))
    path.addLine(to: CGPoint(x: bubble.minX, y: bubble.minY + radius))
    path.addArc(
      withCenter: CGPoint(x: bubble.minX + radius, y: bubble.minY + radius), radius: radius,
      startAngle: .pi, endAngle: -.pi / 2, clockwise: true)
    path.close()
    return path
  }

  private func refreshColors() {
    shape.fillColor = KeyPalette.popupFill.resolvedColor(with: traitCollection).cgColor
    shape.strokeColor = KeyPalette.popupStroke.resolvedColor(with: traitCollection).cgColor
    shape.shadowColor = UIColor.black.cgColor
  }
}
