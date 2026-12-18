import UIKit

extension KeyboardSurfaceView {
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

  /// Size of a letter glyph: scales with the row, larger when "larger letters" is on.
  private func letterGlyphSize() -> CGFloat {
    let larger = config.largerLetters
    if page == .pad { return larger ? 30 : 26 }
    let rowHeight = bounds.height / CGFloat(max(rows.count, 1))
    return larger ? min(max(rowHeight * 0.62, 23), 30) : min(max(rowHeight * 0.52, 20), 25)
  }

  func resolveContent(_ spec: KeySpec, uppercase: Bool) -> KeyContent {
    let larger = config.largerLetters
    var content = KeyContent(font: KeyFont.rounded(letterGlyphSize(), .medium))
    content.symbolSize = larger ? 19 : 17
    switch spec.kind {
    case .character(let base):
      content.text = spec.isCased ? KeyAlternates.cased(base, uppercase: uppercase) : base
    case .shift:
      content.symbol = shift.isCapsLock ? "capslock.fill" : (uppercase ? "shift.fill" : "shift")
      content.isOn = uppercase
    case .microphone:
      content.symbol = config.recording ? "stop.fill" : "waveform"
      content.isRecording = config.recording
      content.symbolSize = larger ? 21 : 19
    case .category(let index):
      content.text = EmojiCatalog.categories[index].icon
      content.font = .systemFont(ofSize: 21)
      content.isOn = index == emojiCategory
    case .space:
      content.symbol = "space"
      content.symbolSize = larger ? 23 : 21
    case .spacer, .blank:
      break
    default:
      content.text = spec.label
      content.symbol = spec.symbol
      content.font = KeyFont.rounded(larger ? 16.5 : 15, spec.style == .action ? .semibold : .medium)
    }
    return content
  }
}
