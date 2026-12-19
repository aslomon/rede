import UIKit

/// Builds the rows of every page. Weights inside a row sum to the page's reference width
/// (11 wide letters, 10 narrow letters / punctuation, 4 pad) so the key unit stays equal across rows.
/// Four rows normally; five on the alphabet and the two symbol pages when the number row is on.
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
    // Ten column layouts that are split keep one key size across all rows.
    let unitFloor: CGFloat = context.split && !wide ? 5.5 : 0

    let row1 = top.map { letter($0, context) }
    var row2 = middle.map { letter($0, context) }
    if !wide { row2 = [spacer(0.5)] + row2 + [spacer(0.5)] }
    var row3 = [shift] + lower.map { letter($0, context) }
    if wide { row3.append(character("ß")) }
    row3.append(delete(1.5))

    let total: CGFloat = wide ? 11 : 10
    let (left, right) = bottomPunctuation(context)
    var bottom = bottomRow(
      context, total: total, lead: pageKey(.numbers, "123"), left: left, right: right)
    bottom.unitFloor = unitFloor
    var rows = [
      RowSpec(items: row1, splitAfter: 5, unitFloor: unitFloor),
      RowSpec(items: row2, splitAfter: wide ? 5 : 6, unitFloor: unitFloor),
      RowSpec(items: row3, splitAfter: 5, unitFloor: unitFloor),
      bottom
    ]
    if context.numberRow { rows.insert(digitRow(context), at: 0) }
    return rows
  }

  /// Ten digits above the letters. On the wide layout they are staggered by half a key, like the home row.
  private static func digitRow(_ context: KeyContext) -> RowSpec {
    let digits = Array("1234567890").map { punct(String($0)) }
    guard context.dedicatedUmlauts else {
      return RowSpec(items: digits, splitAfter: 5, unitFloor: context.split ? 5.5 : 0)
    }
    return RowSpec(
      items: [spacer(0.5)] + digits + [spacer(0.5)], splitAfter: 6, unitFloor: 6)
  }

  /// Comma / period slots, adapted to the field type. Also read by the return-width plan.
  static func bottomPunctuation(_ context: KeyContext) -> (KeySpec, KeySpec) {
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
        period(KeyAlternates.domainSuffixes)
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

  // MARK: Numeric pad

  private static func pad(_ context: KeyContext) -> [RowSpec] {
    let separator = Locale.current.decimalSeparator ?? ","
    let digit = { (value: String) in
      character(value, alternates: value == "0" && context.keyboardType == .phonePad ? ["+"] : [])
    }
    let side = KeySpec(kind: .blank, weight: 1)
    let leading: KeySpec
    let trailing: KeySpec
    switch context.keyboardType {
    case .decimalPad:
      // The locale's separator is the key; the other one waits behind a hold.
      leading = character(separator, alternates: KeyAlternates.otherDecimalSeparator(than: separator))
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
      RowSpec(items: ["4", "5", "6"].map(digit) + [context.showsMicrophone ? microphone(1) : side], splitAfter: nil),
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

  static func bottomRow(
    _ context: KeyContext, total: CGFloat, lead: KeySpec,
    left: KeySpec?, right: KeySpec?
  ) -> RowSpec {
    let (leftItems, besideReturn) = bottomSides(context, lead: lead, left: left, right: right)
    let rightItems = besideReturn + [returnKey(context, weight: returnWeight(context, total: total))]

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

  /// The keys left of the space bar, and the keys between the space bar and return.
  static func bottomSides(
    _ context: KeyContext, lead: KeySpec, left: KeySpec?, right: KeySpec?
  ) -> (left: [KeySpec], beforeReturn: [KeySpec]) {
    var leftItems = [lead]
    if context.needsGlobe {
      leftItems.append(KeySpec(kind: .globe, weight: 0.95, style: .function, symbol: "globe"))
    }
    leftItems.append(KeySpec(kind: .emoji, weight: 0.95, style: .function, symbol: "face.smiling"))
    if let left { leftItems.append(left) }
    var rightItems: [KeySpec] = []
    if let right { rightItems.append(right) }
    if context.showsMicrophone { rightItems.append(microphone(1.2)) }
    return (leftItems, rightItems)
  }
}
