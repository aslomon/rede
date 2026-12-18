import Foundation

enum WritingMode: String, CaseIterable, Codable, Identifiable {
    case dictation = "Diktat"
    case mail = "E-Mail"
    case prompt = "Prompt"
    case social = "Social"
    case custom = "eigene anweisung"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .dictation: "mic"
        case .mail: "envelope"
        case .prompt: "text.bubble"
        case .social: "at"
        case .custom: "pencil.line"
        }
    }

    var instruction: String {
        switch self {
        case .dictation: ""
        case .mail: "Schreibe eine klare, freundliche E-Mail mit kurzen Absätzen. Kein Betreff. Erfinde keine Anrede."
        case .prompt: "Formuliere eine präzise Anweisung an einen KI-Assistenten. Beantworte die Aufgabe nicht."
        case .social: "Schreibe einen kompakten, persönlichen Beitrag. Keine zusätzlichen Hashtags."
        case .custom: "Verbessere Stil, Grammatik und Lesbarkeit, ohne den Ton zu verändern."
        }
    }
}
