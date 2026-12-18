import Foundation
import FoundationModels

/// Keep planning and drafting instructions out of the recipient-facing text.
@Generable
private struct MessageDraft {
    @Guide(description: "The recipient's name and the speaker's instructions to the writer. Never part of the email.")
    var directions: String
    @Guide(description: "Complete email with all facts, dates, times. No commentary, signature or placeholders.")
    var message: String
}

enum LocalCorrespondence {
    static func write(_ words: String, english: Bool, style: String, variation: String,
                      instruction: String) async throws -> String {
        let task = english ? """
            Write on behalf of the speaker. Only say what the sender wants the recipient to read.
            Apply editing instructions silently, even when they occur at the end. No invented details.
            """ : """
            Du schreibst im Auftrag der sprechenden Person. Trenne Regieanweisungen vom Inhalt.
            Übernimm alle Fakten und Zeitangaben exakt. Setze die gewünschte Formulierung direkt um.
            Übertrage indirekte Bitten in die direkte Anrede. Sprich den Empfänger an.
            Füge weder Rückfragen noch neue Angebote noch Bitten hinzu. Verwende nur die genannten Fakten.
            Schreibe vollständige deutsche Sätze.
            """
        let source = english ? words : separateDirections(words)
        let session = LanguageModelSession(instructions: task + "\n" + style + instruction + variation)
        #if compiler(>=6.4)
        let options = GenerationOptions(samplingMode: .greedy)
        #else
        let options = GenerationOptions(sampling: .greedy)
        #endif
        let draft = try await session.respond(to: source, generating: MessageDraft.self, options: options).content
        let body = draft.message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !body.contains("["), !leaksDirection(body) else { throw LLMError.noContent }
        guard !english, instruction == WritingMode.mail.instruction else { return body }
        return addressed(body, from: source)
    }

    /// Annotate unambiguous German writing instructions for small on-device models.
    /// Keep every other clause, especially imperatives that are addressed to the recipient.
    private static func separateDirections(_ words: String) -> String {
        let request = #"(?i)\b(?:schreibe?|formuliere?|verfasse?|mach(?:e)? daraus) (?:mir |bitte )*"#
            + #"(?:eine? |die )?(?:kurze |freundliche )?(?:(?:e-?)?mail|nachricht) an "#
            + #"((?:herrn? |frau )?[\p{L}-]+)"#
        let named = #"(?i)^(?:bitte )?schreibe? (?:bitte )?(?:an )?((?:herrn? |frau )?[\p{L}-]+),?\s+dass "#
        return words
            .replacingOccurrences(of: named, with: "\nEmpfänger: $1\nInhalt: ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:bitte )?entschuldige dich (?:dafür|dafuer) und (?=mach(?:e)? daraus)"#,
                                  with: "Das tut mir leid. ", options: .regularExpression)
            .replacingOccurrences(of: request, with: "\nEmpfänger: $1\n",
                                  options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:bitte )?(?:erwähne?|schreibe?)(?: auch| noch)*,?\s+dass "#,
                                  with: "\nTeile der angesprochenen Person mit, dass ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:bitte )?(?:formuliere?|sage?) (?:es|das) ([^.!?]+)"#,
                                  with: "\nSchreibstil: $1\n", options: .regularExpression)
    }

    private static func addressed(_ body: String, from source: String) -> String {
        let salutation = #"(?i)^(?:hallo|liebe[rn]?|guten tag|sehr geehrte[rn]?) [^,.!?\n]{1,60},"#
        guard body.range(of: salutation, options: .regularExpression) == nil else { return body }
        if let original = source.range(of: salutation, options: .regularExpression) {
            return source[original] + "\n\n" + body
        }
        guard let line = source.split(separator: "\n").first(where: { $0.hasPrefix("Empfänger: ") }) else {
            return body
        }
        let name = String(line.dropFirst("Empfänger: ".count))
            .replacingOccurrences(of: "^Herrn ", with: "Herr ", options: .regularExpression)
        let informal = !name.hasPrefix("Herr ") && !name.hasPrefix("Frau ")
        guard !name.isEmpty, !body.localizedCaseInsensitiveContains(name) else { return body }
        let greeting = informal ? "Hallo" : "Guten Tag"
        let first = body.hasPrefix("Ich ") || body.hasPrefix("Unser ") || body.hasPrefix("Das ")
        let message = first ? body.prefix(1).lowercased() + body.dropFirst() : body
        return "\(greeting) \(name),\n\n\(message)"
    }

    private static func leaksDirection(_ text: String) -> Bool {
        let pattern = #"(?i)\b(?:Teile der angesprochenen Person|Schreibstil:|Empfänger:|mach(?:e)? daraus eine|"#
            + #"erwähne? (?:auch|noch)|formuliere? (?:es|das) (?:bitte )?(?:kurz|freundlich|höflich))"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }
}
