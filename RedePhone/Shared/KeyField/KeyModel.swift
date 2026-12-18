import UIKit

enum KeyPage: Equatable, Sendable { case letters, numbers, symbols, emoji, pad }

enum KeyKind: Equatable, Sendable {
  case character(String)
  case shift, delete, space, returnKey, globe, emoji, microphone
  case page(KeyPage)
  case category(Int)
  case spacer
  /// Visible-less dead zone that still owns its touch area (number pad).
  case blank
}

enum KeyStyle: Equatable, Sendable { case letter, function, mic, action }

/// One key as the layout builder describes it. `weight` is relative width inside its row.
struct KeySpec: Equatable, Sendable {
  var kind: KeyKind
  var weight: CGFloat
  var style: KeyStyle = .letter
  var label: String?
  var symbol: String?
  /// Lowercase base alternates; cased on the fly when `isCased`.
  var alternates: [String] = []
  var isCased = false

  var isTypingKey: Bool {
    switch kind {
    case .character, .space: true
    default: false
    }
  }

  var isSpacer: Bool { kind == .spacer }
  var isInert: Bool { kind == .blank }
}

struct RowSpec: Equatable, Sendable {
  var items: [KeySpec]
  /// Number of leading items that form the left thumb cluster when the layout is split.
  var splitAfter: Int?
}

/// Everything that changes the *structure* of the keyboard. Content changes (case, recording) are not part of it.
struct KeyContext: Equatable, Sendable {
  var keyboardType: UIKeyboardType
  var returnKey: UIReturnKeyType
  var needsGlobe: Bool
  var split: Bool
  var dedicatedUmlauts: Bool
  var page: KeyPage
}

/// Local shift state. The parent supplies auto-capitalization; the user can override it.
struct ShiftState: Equatable, Sendable {
  enum Override: Equatable, Sendable { case follow, upperOnce, off, capsLock }

  var override: Override = .follow
  /// True while a thumb rests on the shift key; it inverts the case temporarily.
  var held = false

  func baseUppercase(parent: Bool) -> Bool {
    switch override {
    case .follow: parent
    case .upperOnce, .capsLock: true
    case .off: false
    }
  }

  func isUppercase(parent: Bool) -> Bool {
    held ? !baseUppercase(parent: parent) : baseUppercase(parent: parent)
  }

  var isCapsLock: Bool { override == .capsLock }
}

/// What a key shows right now.
struct KeyContent {
  var text: String?
  var symbol: String?
  var isOn = false
  var isRecording = false
  var font: UIFont = KeyFont.rounded(22)
  var symbolSize: CGFloat = 17
}

/// German lowercase copy and VoiceOver names.
enum KeyCopy {
  static func returnLabel(_ type: UIReturnKeyType) -> String? {
    switch type {
    case .default: nil
    case .go: "los"
    case .google, .search, .yahoo: "suchen"
    case .join: "beitreten"
    case .next, .continue: "weiter"
    case .route: "route"
    case .send: "senden"
    case .done: "fertig"
    case .emergencyCall: "notruf"
    @unknown default: nil
    }
  }

  private static let punctuationNames: [String: String] = [
    ",": "komma", ".": "punkt", "!": "ausrufezeichen", "?": "fragezeichen", ":": "doppelpunkt",
    ";": "semikolon", "-": "bindestrich", "/": "schrägstrich", "@": "at-zeichen",
    "&": "und-zeichen",
    "(": "klammer auf", ")": "klammer zu", "\"": "anführungszeichen", "'": "apostroph", "€": "euro",
    "#": "raute", "+": "plus", "=": "gleich", "_": "unterstrich", "*": "stern", "%": "prozent",
    "[": "eckige klammer auf", "]": "eckige klammer zu", "{": "geschweifte klammer auf",
    "}": "geschweifte klammer zu", "^": "zirkumflex", "\\": "umgekehrter schrägstrich",
    "|": "senkrechter strich",
    "~": "tilde", "<": "kleiner als", ">": "größer als", "$": "dollar", "£": "pfund", "¥": "yen",
    "•": "aufzählungspunkt", "„": "anführungszeichen unten", "“": "anführungszeichen oben",
    "…": "auslassungspunkte", "ß": "eszett", ".com": "punkt com", ".de": "punkt de",
    ".org": "punkt org", ".net": "punkt net", "°": "grad"
  ]

  static func name(forCharacter value: String) -> String {
    punctuationNames[value] ?? value
  }

  static func name(for spec: KeySpec, content: KeyContent, shift: ShiftState) -> String {
    switch spec.kind {
    case .character(let base): name(forCharacter: content.text ?? base)
    case .shift: "umschalttaste"
    case .delete: "löschen"
    case .space: "leerzeichen"
    case .returnKey: spec.label ?? "neue zeile"
    case .globe: "nächste tastatur"
    case .emoji: "emoji"
    case .microphone: "eingabe wählen"
    default: toolName(spec.kind)
    }
  }

  private static func toolName(_ kind: KeyKind) -> String {
    switch kind {
    case .page(let page): pageName(page)
    case .category(let index): EmojiCatalog.categories[index].name
    default: ""
    }
  }

  static func value(for spec: KeySpec, shift: ShiftState, uppercase: Bool) -> String? {
    guard spec.kind == .shift else { return nil }
    if shift.isCapsLock { return "feststelltaste" }
    return uppercase ? "an" : "aus"
  }

  private static func pageName(_ page: KeyPage) -> String {
    switch page {
    case .letters: "buchstaben"
    case .numbers: "zahlen"
    case .symbols: "symbole"
    case .emoji: "emoji"
    case .pad: "zifferntastatur"
    }
  }
}
