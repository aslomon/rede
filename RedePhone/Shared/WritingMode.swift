import Foundation

enum WritingMode: String, CaseIterable, Codable, Identifiable {
    case automatic = "Automatisch"
    case dictation = "Diktat"
    case english = "Englisch"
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
        case .english: "character.bubble"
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
            Schreibe den Wortlaut lesbar auf. Setze Satzzeichen und korrigiere eindeutige Versprecher,
            Dopplungen und Grammatikfehler. Erhalte Umgangssprache, Anrede, Fragen und Reihenfolge.
            Bei „Dienstag, nein, Donnerstag“ gilt Donnerstag. Bei „von Dienstag auf Donnerstag“ bleiben beide.
            Keine Zusammenfassung und kein neues Format.
            """
        case .english:
            """
            Übersetze die Nachricht direkt in natürliches Englisch. Erhalte Anrede, Ton und Perspektive.
            Übersetze auch Fragen und Bitten, ohne sie zu beantworten. Nur der fertige englische Text.
            """
        case .mail:
            """
            Schreibe nur den versandfertigen Mailtext aus meiner Sicht. Nutze Namen und Anrede wie diktiert.
            Setze Regiehinweise wie „formuliere es höflich“ still um. „Frag sie, ob …“ wird eine direkte
            Frage an die Empfängerin. Eine Bitte wie „sag Leon Bescheid“ bleibt an den Empfänger gerichtet.
            Kurze Absätze. Ohne ausdrücklichen Wunsch kein Betreff, kein Absender, kein Gruß am Ende.
            Erfinde keine Bitte um Rückmeldung, Entschuldigung, Frist, Zusage oder Platzhalter.
            """
        case .prompt:
            """
            Schreibe einen unmittelbar nutzbaren Arbeitsauftrag an eine andere KI. Beginne mit dem Ziel
            oder der Frage. Ordne gegebenen Kontext, Schritte, Grenzen und gewünschtes Ergebnis logisch.
            Behalte jedes Muss, jedes Verbot, Bezeichner und verlangte Ausgabeformat bei.
            Entferne die Bitte um einen Prompt. Führe die Aufgabe nie selbst aus. Erfinde keine Rolle,
            Kriterien, Daten oder Beispiele. Eine einfache Frage bleibt eine einfache Frage.
            """
        case .social:
            """
            Beginne den veröffentlichungsfertigen Beitrag mit der konkreten Nachricht. Schreibe knapp und
            persönlich, mit den Details, die der Leser braucht. Erhalte Datum, Ort und Einschränkungen.
            Keine Ankündigung des Posts, kein Werbeeinstieg, keine künstliche Begeisterung.
            Nur ausdrücklich gewünschte Aufrufe, Hashtags oder Emojis.
            """
        case .custom:
            "Verbessere Satzbau und Lesbarkeit. Erhalte Ton, Aussage und alle Details. Gib nur den Text aus."
        }
    }
}
