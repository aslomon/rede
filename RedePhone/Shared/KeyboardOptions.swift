import SwiftUI

enum KeySize: String, CaseIterable, Codable {
    case compact = "kompakt"
    case regular = "normal"
    case large = "groß"
    case extraLarge = "XL"

    func height(short: Bool) -> CGFloat {
        switch self {
        case .compact: short ? 144 : 164
        case .regular: short ? 156 : 192
        case .large: short ? 176 : 216
        case .extraLarge: short ? 192 : 240
        }
    }
}

enum ThumbLayout: String, CaseIterable, Codable {
    case automatic = "automatisch"
    case full = "durchgehend"
    case left = "links"
    case right = "rechts"

    var symbol: String {
        switch self {
        case .automatic: "a.circle"
        case .full: "arrow.left.and.right"
        case .left: "rectangle.lefthalf.filled"
        case .right: "rectangle.righthalf.filled"
        }
    }
}

enum KeyboardEntry: String, CaseIterable, Codable {
    case chooser = "auswahl"
    case edge = "direkt"

    static let initial = KeyboardEntry.edge

    var hint: String {
        switch self {
        case .chooser: "tastatur nach rechts ziehen. mikrofon halten oder für freihändig nach links ziehen."
        case .edge: "zieh die leiste nach unten oder wisch von rechts nach links. beim schloss loslassen."
        }
    }
}

struct EntryPicker: View {
    @Binding var entry: KeyboardEntry

    var body: some View {
        Picker("startansicht", selection: $entry) {
            ForEach(KeyboardEntry.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
    }
}

struct KeyboardOptions: Codable, Equatable {
    var entry = KeyboardEntry.initial
    var basis: UUID?
    var mode = WritingMode.automatic
    var variants = false
    var size = KeySize.regular
    var layout = ThumbLayout.automatic
    var suggestions = true
    var smartKeys = true
    var autoCorrect = true
    var nextWords = false
    var capitals = true
    var doubleSpace = true
    var feedback = true
    var terms: [String] = []
    var language = "de-DE"
    var largerLetters = false
    var compactAlphabet = false
    var numberRow = false
    var previews = true

    static let toolbarHeight: CGFloat = 44
    var railHeight: CGFloat { Self.toolbarHeight }

    func height(short: Bool, choosing: Bool, numeric: Bool = false) -> CGFloat {
        let base = size.height(short: short)
        if choosing { return (short ? 144 : 168) + railHeight }
        let extra = numberRow && !numeric ? min(short ? 32 : 46, base / 4) : 0
        return base + extra + railHeight
    }

    init() {}

    // Build 1 persisted the entire dictionary. Decode its values without losing custom vocabulary.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        entry = try values.decodeIfPresent(KeyboardEntry.self, forKey: .entry) ?? .initial
        basis = try values.decodeIfPresent(UUID.self, forKey: .basis)
        mode = try values.decodeIfPresent(WritingMode.self, forKey: .mode) ?? .automatic
        variants = try values.decodeIfPresent(Bool.self, forKey: .variants) ?? false
        size = try values.decode(KeySize.self, forKey: .size)
        layout = try values.decode(ThumbLayout.self, forKey: .layout)
        suggestions = try values.decode(Bool.self, forKey: .suggestions)
        smartKeys = try values.decodeIfPresent(Bool.self, forKey: .smartKeys) ?? suggestions
        autoCorrect = try values.decodeIfPresent(Bool.self, forKey: .autoCorrect) ?? suggestions
        nextWords = try values.decodeIfPresent(Bool.self, forKey: .nextWords) ?? false
        capitals = try values.decode(Bool.self, forKey: .capitals)
        doubleSpace = try values.decode(Bool.self, forKey: .doubleSpace)
        feedback = try values.decode(Bool.self, forKey: .feedback)
        terms = try values.decode([String].self, forKey: .terms)
        language = try values.decode(String.self, forKey: .language)
        largerLetters = try values.decodeIfPresent(Bool.self, forKey: .largerLetters) ?? false
        compactAlphabet = try values.decodeIfPresent(Bool.self, forKey: .compactAlphabet) ?? false
        numberRow = try values.decodeIfPresent(Bool.self, forKey: .numberRow) ?? false
        previews = try values.decodeIfPresent(Bool.self, forKey: .previews) ?? true
    }
}

struct ThumbLayoutPicker: View {
    @Binding var selection: ThumbLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ThumbLayout.allCases, id: \.self) { position in
                let selected = selection == position
                Button {
                    selection = position
                } label: {
                    Image(systemName: position.symbol)
                        .font(.system(size: 19, weight: .medium))
                        .environment(\.layoutDirection, .leftToRight)
                        .foregroundStyle(selected ? Ink.violet : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selected {
                                Capsule().fill(Ink.violet.opacity(0.13)).padding(.vertical, 4)
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(position.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: selection)
    }
}

enum Ink {
    static let violet = Color(red: 110 / 255, green: 86 / 255, blue: 248 / 255)
    static let lime = Color(red: 204 / 255, green: 1, blue: 26 / 255)
    static let dark = Color(red: 14 / 255, green: 11 / 255, blue: 26 / 255)
}
