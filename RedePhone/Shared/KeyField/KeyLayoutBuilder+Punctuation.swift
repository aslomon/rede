import UIKit

/// The German number and symbol pages.
///
/// Four rows: digits · everyday punctuation · punctuation with toggle · bottom.
/// Five rows (number row on): the extra row carries the symbols a German text actually needs —
/// `% § + = × ÷ ° # * …` on the number page, `^ ± ≠ ≈ ≤ ≥ © ® ™ ∞` on the symbol page.
/// `.` `,` `?` `!` stay reachable on both pages, so entering "3,5 %" or a quote never needs a third page.
extension KeyLayoutBuilder {
  static func punctuation(_ context: KeyContext, symbols: Bool) -> [RowSpec] {
    let tall = context.numberRow
    var characterRows: [String]
    if symbols {
      characterRows = ["[]{}#%§*+=", "_\\|~<>$£¥•"] + (tall ? ["^±≠≈≤≥©®™∞"] : [])
    } else {
      characterRows = ["1234567890", "-/:;()€&@\""] + (tall ? ["%§+=×÷°#*…"] : [])
    }
    var rows = characterRows.map { value in
      RowSpec(items: value.map { punct(String($0)) }, splitAfter: 5)
    }
    rows.append(toggleRow(symbols: symbols))
    rows.append(
      bottomRow(context, total: 10, lead: pageKey(.letters, "abc"), left: nil, right: nil))
    return rows
  }

  /// Toggle · five or six punctuation keys · delete, summing to the same ten units as every row.
  private static func toggleRow(symbols: Bool) -> RowSpec {
    let toggle =
      symbols ? pageKey(.numbers, "123", weight: 1.5) : pageKey(.symbols, "#+=", weight: 1.5)
    let marks = symbols ? ".,?!„“" : ".,?!'"
    let weight = 7 / CGFloat(marks.count)
    let keys = marks.map { punct(String($0), weight: weight) }
    return RowSpec(items: [toggle] + keys + [delete(1.5)], splitAfter: symbols ? 4 : 3)
  }
}
