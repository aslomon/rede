import UIKit

/// Key factories shared by the page builders.
extension KeyLayoutBuilder {
  static func letter(_ value: String, _ context: KeyContext) -> KeySpec {
    KeySpec(
      kind: .character(value), weight: 1, style: .letter,
      alternates: KeyAlternates.options(for: value, dedicatedUmlauts: context.dedicatedUmlauts),
      isCased: true)
  }

  static func character(_ value: String, weight: CGFloat = 1, alternates: [String] = [])
    -> KeySpec {
    KeySpec(kind: .character(value), weight: weight, style: .letter, alternates: alternates)
  }

  static func punct(_ value: String, weight: CGFloat = 1) -> KeySpec {
    character(
      value, weight: weight, alternates: KeyAlternates.options(for: value, dedicatedUmlauts: true))
  }

  static func pageKey(_ page: KeyPage, _ label: String, weight: CGFloat = 1.2) -> KeySpec {
    KeySpec(kind: .page(page), weight: weight, style: .function, label: label)
  }

  static var shift: KeySpec {
    KeySpec(kind: .shift, weight: 1.5, style: .function, symbol: "shift")
  }

  static func delete(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .delete, weight: weight, style: .function, symbol: "delete.left")
  }

  static func spacer(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .spacer, weight: weight)
  }

  static func space(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .space, weight: weight, style: .function)
  }

  static func microphone(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .microphone, weight: weight, style: .mic, symbol: "mic.fill")
  }

  static func returnKey(_ context: KeyContext, weight: CGFloat) -> KeySpec {
    guard let label = KeyCopy.returnLabel(context.returnKey) else {
      return KeySpec(kind: .returnKey, weight: weight, style: .function, symbol: "return")
    }
    return KeySpec(kind: .returnKey, weight: weight, style: .action, label: label)
  }
}
