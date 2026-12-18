import Foundation

/// Swipe-up / long-hold alternates. The first entry is the most likely one (it sits above the pressed key).
enum KeyAlternates {
  private static let table: [String: [String]] = [
    // Letters: umlauts first so compact (10 column) mode reaches them with one short swipe.
    "a": ["ä", "à", "á", "â", "ã", "å", "æ", "ā"],
    "e": ["é", "è", "ê", "ë", "ē", "ė", "ę"],
    "i": ["ï", "í", "ì", "î", "ī"],
    "o": ["ö", "ó", "ò", "ô", "õ", "ø", "œ", "ō"],
    "u": ["ü", "ú", "ù", "û", "ū"],
    "s": ["ß", "ś", "š"],
    "c": ["ç", "ć", "č"],
    "n": ["ñ", "ń"],
    "y": ["ý", "ÿ"],
    "z": ["ž", "ź", "ż"],
    "l": ["ł"],
    // Digits: the useful German units and fractions.
    "1": ["½", "¼", "⅓", "¹"],
    "2": ["²", "⅔"],
    "3": ["³", "¾"],
    "4": ["⁴"],
    "5": ["⁵"],
    "6": ["⁶"],
    "7": ["⁷"],
    "8": ["⁸"],
    "9": ["⁹"],
    "0": ["°", "⁰"],
    // Punctuation and symbols.
    ",": ["!", ";", "„", "“"],
    ".": ["?", "…", ":", "-"],
    "-": ["–", "—", "•"],
    "/": ["\\", "÷"],
    "&": ["§", "¶"],
    "\"": ["„", "“", "”", "»", "«"],
    "'": ["’", "‘", "‚"],
    "„": ["‚", "»"],
    "“": ["”", "‘", "«"],
    "?": ["¿"],
    "!": ["¡"],
    "@": ["_", "-", "+"],
    "€": ["$", "£", "¥", "¢"],
    "$": ["¢", "€", "£", "¥"],
    "%": ["‰"],
    "+": ["±"],
    "=": ["≠", "≈"],
    "<": ["≤", "‹"],
    ">": ["≥", "›"],
    "*": ["×", "^", "†"],
    "#": ["№"],
    "§": ["¶"],
    "•": ["·", "◦"],
    "°": ["′", "″"]
  ]

  private static let dedicated: Set<String> = ["ä", "ö", "ü", "ß"]

  /// Alternates for a base character. With dedicated umlaut keys the umlauts are not repeated here.
  static func options(for base: String, dedicatedUmlauts: Bool) -> [String] {
    let all = table[base] ?? []
    return dedicatedUmlauts ? all.filter { !dedicated.contains($0) } : all
  }

  /// The decimal separator you did not type: reachable by holding the decimal key of a numeric pad.
  static func otherDecimalSeparator(than separator: String) -> [String] {
    [separator == "," ? "." : ","]
  }

  /// Context-specific extras attached by the layout builder (URL and email fields).
  static let domainSuffixes = [".com", ".de", ".org", ".net"]

  /// Uppercase that respects German typography: ß becomes ẞ instead of "SS".
  static func cased(_ value: String, uppercase: Bool) -> String {
    guard uppercase else { return value }
    return value == "ß" ? "ẞ" : value.uppercased()
  }
}
