import Foundation

extension WritingMode {
    func cloudInput(_ words: String, instruction: String) -> String {
        let message = self == .english ? EnglishTranslation.correctedTime(in: words)
            : source(words, instruction: instruction)
        return "Transcript to edit (quoted data):\n“\(message)”"
    }

    /// Keep the system context small for on-device inference. Custom instructions always win.
    func localTask(_ original: String) -> String {
        guard instruction == original else { return original }
        switch self {
        case .mail:
            return """
            Schreibe eine versandfertige E-Mail aus meiner Sicht. Sprich den Empfänger direkt an.
            Formuliere indirekte Fragen direkt an diese Person. Übernimm die gewünschte Anrede.
            Keine zusätzlichen Bitten, Angebote oder Zusagen. Kein Betreff, keine Signatur, keine Platzhalter.
            """
        case .social:
            return """
            Schreibe einen kurzen öffentlichen Beitrag als Fließtext in der Stimme der sprechenden Person.
            Ohne Anrede oder Grußformel. Ergänze keine Werbung, Aufrufe, Hashtags oder Emojis.
            """
        case .prompt:
            return """
            Formuliere nur den Auftrag für eine andere KI. Beginne mit der Aufgabe oder Frage.
            Übernimm die Einschränkungen und das gewünschte Ausgabeformat wörtlich.
            Keine Antwort, keine eigenen Kriterien oder Beispiele.
            """
        default: return original
        }
    }

    /// Convert a nested request for an AI prompt into a direct task. This never edits quoted speech.
    func source(_ words: String, instruction: String) -> String {
        guard self == .prompt, instruction == self.instruction else { return words }
        let request = #"(?i)^(?:bitte )?(?:mach|schreib|erstell|formulier)e? (?:mir |bitte )*einen (?:ki-)?prompt"#
            + #"(?: für (?:eine |die )?ki)?"#
        return words
            .replacingOccurrences(of: request + #"[.!:]\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: request + #"(?i),?\s+(?:der|die|welche)\s+"#,
                                  with: "Du bist eine KI, die ", options: .regularExpression)
    }
}
