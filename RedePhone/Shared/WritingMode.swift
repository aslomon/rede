import Foundation

enum WritingMode: String, CaseIterable, Codable, Identifiable {
    case automatic = "Automatisch"
    case dictation = "Diktat"
    case mail = "E-Mail"
    case prompt = "Prompt"
    case social = "Social"
    case custom = "eigene anweisung"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "auto"
        case .custom: "eigener"
        default: rawValue.lowercased()
        }
    }

    var symbol: String {
        switch self {
        case .automatic: "a.circle"
        case .dictation: "mic"
        case .mail: "envelope"
        case .prompt: "text.bubble"
        case .social: "at"
        case .custom: "pencil.line"
        }
    }

    var instruction: String {
        switch self {
        case .automatic, .dictation: ""
        case .mail:
            "Kurze E-Mail. Ein einfacher Satz je Aussage. Kein Kommentar, kein Betreff, keine Signatur."
        case .prompt:
            "Erstelle aus dem Rohtext einen direkt nutzbaren KI-Prompt. Beginne mit „Hilf mir“. " +
            "Übernimm alle Fakten und Bedingungen."
        case .social:
            "Ein öffentlicher Social-Media-Post in ein bis zwei Sätzen. Keine Mail, keine Grußformel, keine Hashtags."
        case .custom: "Verbessere Stil, Grammatik und Lesbarkeit, ohne den Ton zu verändern."
        }
    }
}
