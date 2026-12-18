import UIKit

/// Builds the four rows of every page. Weights inside a row sum to the page's reference width
/// (11 wide letters, 10 narrow letters / punctuation, 4 pad) so the key unit stays equal across rows.
enum KeyLayoutBuilder {
  static func rows(for context: KeyContext) -> [RowSpec] {
    switch context.page {
    case .letters: letters(context)
    case .numbers: punctuation(context, symbols: false)
    case .symbols: punctuation(context, symbols: true)
    case .pad: pad(context)
    case .emoji: emoji()
    }
  }

  // MARK: Letters

  private static func letters(_ context: KeyContext) -> [RowSpec] {
    let wide = context.dedicatedUmlauts
    let top = Array("qwertzuiop" + (wide ? "ü" : "")).map(String.init)
    let middle = Array("asdfghjkl" + (wide ? "öä" : "")).map(String.init)
    let lower = Array("yxcvbnm").map(String.init)

    let row1 = top.map { letter($0, context) }
    var row2 = middle.map { letter($0, context) }
    if !wide { row2 = [spacer(0.5)] + row2 + [spacer(0.5)] }
    var row3 = [shift] + lower.map { letter($0, context) }
    if wide { row3.append(character("ß")) }
    row3.append(delete(1.5))

    let total: CGFloat = wide ? 11 : 10
    let (left, right) = bottomPunctuation(context)
    let bottom = bottomRow(
      context, total: total, lead: pageKey(.numbers, "123"), left: left, right: right)
    return [
      RowSpec(items: row1, splitAfter: 5),
      RowSpec(items: row2, splitAfter: 5),
      RowSpec(items: row3, splitAfter: 6),
      bottom
    ]
  }

  /// Comma / period slots, adapted to the field type.
  private static func bottomPunctuation(_ context: KeyContext) -> (KeySpec, KeySpec) {
    let period = { (extras: [String]) in
      character(
        ".", weight: 0.85,
        alternates: extras.isEmpty
          ? KeyAlternates.options(for: ".", dedicatedUmlauts: true) : extras)
    }
    switch context.keyboardType {
    case .emailAddress:
      return (
        character(
          "@", weight: 0.9, alternates: KeyAlternates.options(for: "@", dedicatedUmlauts: true)),
        period([])
      )
    case .URL:
      return (
        character(
          "/", weight: 0.9, alternates: KeyAlternates.options(for: "/", dedicatedUmlauts: true)),
        period(KeyAlternates.domainSuffixes)
      )
    default:
      return (
        character(
          ",", weight: 0.85, alternates: KeyAlternates.options(for: ",", dedicatedUmlauts: true)),
        period([])
      )
    }
  }

  // MARK: Numbers and symbols

  private static func punctuation(_ context: KeyContext, symbols: Bool) -> [RowSpec] {
    let row1Characters = symbols ? "[]{}#%^*+=" : "1234567890"
    let row2Characters = symbols ? "_\\|~<>$£¥•" : "-/:;()€&@\""
    let row1 = Array(row1Characters).map { punct(String($0)) }
    let row2 = Array(row2Characters).map { punct(String($0)) }
    let toggle =
      symbols ? pageKey(.numbers, "123", weight: 1.5) : pageKey(.symbols, "#+=", weight: 1.5)
    let row3 = [toggle] + Array(".,?!'").map { punct(String($0), weight: 1.4) } + [delete(1.5)]
    let bottom = bottomRow(
      context, total: 10, lead: pageKey(.letters, "abc"), left: nil, right: nil)
    return [
      RowSpec(items: row1, splitAfter: 5),
      RowSpec(items: row2, splitAfter: 5),
      RowSpec(items: row3, splitAfter: 3),
      bottom
    ]
  }

  // MARK: Numeric pad

  private static func pad(_ context: KeyContext) -> [RowSpec] {
    let digit = { (value: String) in
      character(value, alternates: value == "0" && context.keyboardType == .phonePad ? ["+"] : [])
    }
    let side = KeySpec(kind: .blank, weight: 1)
    let leading: KeySpec
    let trailing: KeySpec
    switch context.keyboardType {
    case .decimalPad:
      leading = character(Locale.current.decimalSeparator ?? ",")
      trailing = side
    case .phonePad:
      leading = character("*")
      trailing = character("#")
    default:
      leading = side
      trailing = side
    }
    let globe =
      context.needsGlobe
      ? [KeySpec(kind: .globe, weight: 1, style: .function, symbol: "globe")] : [side]
    return [
      RowSpec(items: ["1", "2", "3"].map(digit) + [delete(1)], splitAfter: nil),
      RowSpec(items: ["4", "5", "6"].map(digit) + [microphone(1)], splitAfter: nil),
      RowSpec(
        items: ["7", "8", "9"].map(digit) + [returnKey(context, weight: 1)], splitAfter: nil),
      RowSpec(items: [leading, digit("0"), trailing] + globe, splitAfter: nil)
    ]
  }

  // MARK: Emoji

  private static func emoji() -> [RowSpec] {
    let tabs = EmojiCatalog.categories.indices.map { index in
      KeySpec(kind: .category(index), weight: 1, style: .function)
    }
    let bottom = [pageKey(.letters, "abc", weight: 1.5)] + tabs + [delete(1.5)]
    return [
      RowSpec(items: [], splitAfter: nil), RowSpec(items: [], splitAfter: nil),
      RowSpec(items: [], splitAfter: nil), RowSpec(items: bottom, splitAfter: nil)
    ]
  }

  // MARK: Bottom row

  private static func bottomRow(
    _ context: KeyContext, total: CGFloat, lead: KeySpec,
    left: KeySpec?, right: KeySpec?
  ) -> RowSpec {
    var leftItems = [lead]
    if context.needsGlobe {
      leftItems.append(KeySpec(kind: .globe, weight: 0.95, style: .function, symbol: "globe"))
    }
    leftItems.append(KeySpec(kind: .emoji, weight: 0.95, style: .function, symbol: "face.smiling"))
    if let left { leftItems.append(left) }
    var rightItems = [microphone(1.2), returnKey(context, weight: 1.7)]
    if let right { rightItems.insert(right, at: 0) }

    let leftWeight = leftItems.reduce(0) { $0 + $1.weight }
    let rightWeight = rightItems.reduce(0) { $0 + $1.weight }
    if context.split {
      let half = total / 2
      let items =
        leftItems + [space(max(1.2, half - leftWeight)), space(max(1.2, half - rightWeight))]
        + rightItems
      return RowSpec(items: items, splitAfter: leftItems.count + 1)
    }
    return RowSpec(
      items: leftItems + [space(max(1.5, total - leftWeight - rightWeight))] + rightItems,
      splitAfter: nil)
  }

  // MARK: Key factories

  private static func letter(_ value: String, _ context: KeyContext) -> KeySpec {
    KeySpec(
      kind: .character(value), weight: 1, style: .letter,
      alternates: KeyAlternates.options(for: value, dedicatedUmlauts: context.dedicatedUmlauts),
      isCased: true)
  }

  private static func character(_ value: String, weight: CGFloat = 1, alternates: [String] = [])
    -> KeySpec {
    KeySpec(kind: .character(value), weight: weight, style: .letter, alternates: alternates)
  }

  private static func punct(_ value: String, weight: CGFloat = 1) -> KeySpec {
    character(
      value, weight: weight, alternates: KeyAlternates.options(for: value, dedicatedUmlauts: true))
  }

  private static func pageKey(_ page: KeyPage, _ label: String, weight: CGFloat = 1.2) -> KeySpec {
    KeySpec(kind: .page(page), weight: weight, style: .function, label: label)
  }

  private static var shift: KeySpec {
    KeySpec(kind: .shift, weight: 1.5, style: .function, symbol: "shift")
  }
  private static func delete(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .delete, weight: weight, style: .function, symbol: "delete.left")
  }
  private static func spacer(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .spacer, weight: weight)
  }
  private static func space(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .space, weight: weight, style: .function)
  }
  private static func microphone(_ weight: CGFloat) -> KeySpec {
    KeySpec(kind: .microphone, weight: weight, style: .mic, symbol: "mic.fill")
  }

  private static func returnKey(_ context: KeyContext, weight: CGFloat) -> KeySpec {
    guard let label = KeyCopy.returnLabel(context.returnKey) else {
      return KeySpec(kind: .returnKey, weight: weight, style: .function, symbol: "return")
    }
    return KeySpec(kind: .returnKey, weight: weight, style: .action, label: label)
  }
}
