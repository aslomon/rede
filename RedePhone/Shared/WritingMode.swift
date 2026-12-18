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
        case .automatic: ""
        case .dictation:
            """
            Glätte das Diktat behutsam. Korrigiere Grammatik und Zeichensetzung, entferne nur eindeutige
            Versprecher, Fülllaute und versehentliche Dopplungen. Bewahre Wortwahl, Perspektive, Anrede und
            Aussage. Belasse Fragen und Aufträge im Text. Kein neues Format, keine Einleitung.
            """
        case .mail:
            """
            Schreibe eine versandfertige E-Mail aus meiner Sicht. Sprich den Empfänger direkt an.
            Formuliere indirekte Fragen direkt an diese Person. Übernimm die gewünschte Anrede.
            Keine zusätzlichen Bitten, Angebote oder Zusagen. Kein Betreff, keine Signatur, keine Platzhalter.
            """
        case .prompt:
            """
            Formuliere nur den Auftrag für eine andere KI. Starte direkt mit der Aufgabe oder Frage.
            Lass die Bitte um einen Prompt weg. Bewahre alle Bedingungen und das verlangte Ausgabeformat.
            Keine Lösung, keine Antwort, keine eigenen Kriterien oder Beispiele.
            """
        case .social:
            """
            Schreibe einen kurzen öffentlichen Beitrag als Fließtext in der Stimme der sprechenden Person.
            Ohne Anrede oder Grußformel. Ergänze keine Werbung, Aufrufe, Hashtags oder Emojis.
            """
        case .custom:
            "Verbessere Grammatik, Satzbau und Lesbarkeit. Bewahre den Ton und die Aussage."
        }
    }
}
