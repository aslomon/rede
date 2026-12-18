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

  /// The default return stays a quiet function key with the return glyph. Labelled variants are the
  /// violet action key; send and search add a symbol in front of the word (`KeyView` drops the word
  /// to the spoken name when the pair does not fit).
  static func returnKey(_ context: KeyContext, weight: CGFloat) -> KeySpec {
    guard let label = KeyCopy.returnLabel(context.returnKey) else {
      return KeySpec(kind: .returnKey, weight: weight, style: .function, symbol: "return")
    }
    return KeySpec(
      kind: .returnKey, weight: weight, style: .action, label: label,
      symbol: KeyCopy.returnSymbol(context.returnKey))
  }
}

// MARK: Return width

/// Widths in key units on a ten-unit row; eleven-unit rows scale them by 1.1 so the key keeps
/// its physical size. Build 8 used a fixed 1.7, which is kept as the floor.
private enum ReturnWidth {
  static let previous: CGFloat = 1.7
  static let plain: CGFloat = 2.5
  static let labelled: CGFloat = 2.75
  /// Split keys are already broad (up to 68 pt a unit), so each thumb half asks for less.
  static let splitPlain: CGFloat = 2.0
  static let splitLabelled: CGFloat = 2.25
  /// What the space bar keeps before return may take from it, unsplit and per split half.
  static let spaceFloor: CGFloat = 2.8
  static let splitSpaceFloor: CGFloat = 1.5
}

extension KeyLayoutBuilder {
  /// Return width for a bottom row of `total` units.
  ///
  /// It is planned once on the alphabet page, the tightest bottom row because it also carries
  /// comma and period, and carried to 123 and #+= at the same physical size, so the key edge does
  /// not jump on a page switch or a 123 slide. Only the space bar pays for it, and only down to
  /// its floor; comma, period, emoji, globe and the waveform key keep their widths.
  static func returnWeight(_ context: KeyContext, total: CGFloat) -> CGFloat {
    let alphabetTotal: CGFloat = context.dedicatedUmlauts ? 11 : 10
    let (left, right) = bottomPunctuation(context)
    let alphabet = returnBudget(
      context, total: alphabetTotal, lead: pageKey(.numbers, "123"), left: left, right: right)
    guard context.page != .letters else { return alphabet }
    let page = returnBudget(
      context, total: total, lead: pageKey(.letters, "abc"), left: nil, right: nil)
    // A split ten-column alphabet is drawn on eleven units (its `unitFloor` of 5.5 a side).
    let alphabetUnits: CGFloat = context.split && !context.dedicatedUmlauts ? 11 : alphabetTotal
    let carried = alphabet * total / alphabetUnits
    return max(ReturnWidth.previous, min(carried, page))
  }

  /// The widest return the row can give while the space bar keeps its floor.
  private static func returnBudget(
    _ context: KeyContext, total: CGFloat, lead: KeySpec, left: KeySpec?, right: KeySpec?
  ) -> CGFloat {
    let scale = total / 10
    let labelled = KeyCopy.returnLabel(context.returnKey) != nil
    let target =
      switch (context.split, labelled) {
      case (false, false): ReturnWidth.plain * scale
      case (false, true): ReturnWidth.labelled * scale
      case (true, false): ReturnWidth.splitPlain * scale
      case (true, true): ReturnWidth.splitLabelled * scale
      }
    let (leftItems, beforeReturn) = bottomSides(context, lead: lead, left: left, right: right)
    let leftWeight = leftItems.reduce(0) { $0 + $1.weight }
    let rightWeight = beforeReturn.reduce(0) { $0 + $1.weight }
    let room =
      context.split
      ? total / 2 - rightWeight - ReturnWidth.splitSpaceFloor * scale
      : total - leftWeight - rightWeight - ReturnWidth.spaceFloor * scale
    return max(ReturnWidth.previous, min(target, room))
  }
}
