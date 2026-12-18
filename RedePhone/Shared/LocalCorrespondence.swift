import Foundation
import FoundationModels

/// Separate drafting directions from the text intended for the recipient.
@Generable
private struct MessageDraft {
    @Guide(description: """
        Only the recipient and editing instructions such as tone. Any request or question \
        for the recipient belongs in message.
        """)
    var directions: String
    @Guide(description: """
        Email body. Include every stated fact and every request to the recipient. No \
        extra sentences, well-wishes, offers or signature.
        """)
    var message: String
}

enum LocalCorrespondence {
    static func write(_ words: String, english: Bool, style: String, variation: String,
                      instruction: String) async throws -> String {
        let assignment = english ? instruction : WritingMode.mail.localTask(instruction)
        let task = ModeInstructions.localRules(english: english, instruction: assignment,
                                               style: style, variation: variation)
        let source = english ? words : separateDirections(words)
        let role = english ? """
            Keep only stated details. Preserve payment status and contrasts verbatim.
            """ : """
            Schreibe aus Sicht des Absenders. Übertrage indirekte Bitten in die direkte Anrede.
            Setze jede Frage an den Empfänger als direkte Frage mit Fragezeichen um.
            Beende die Mail nach dem letzten Inhalt. Keine Floskeln, neuen Bitten oder Angebote.
            """
        let session = LanguageModelSession(instructions: task + "\n" + role)
        #if compiler(>=6.4)
        let options = GenerationOptions(samplingMode: .greedy)
        #else
        let options = GenerationOptions(sampling: .greedy)
        #endif
        let draft = try await session.respond(to: source, generating: MessageDraft.self, options: options).content
        let raw = draft.message.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = !english && instruction == WritingMode.mail.instruction
            ? groundedBody(raw, from: words) : raw
        guard !body.isEmpty, !body.contains("["), !leaksDirection(body) else { throw LLMError.noContent }
        guard !english, instruction == WritingMode.mail.instruction else { return body }
        let omitGreeting = #"(?i)\b(?:ohne|keine?) (?:anrede|begrüßung)\b"#
        guard words.range(of: omitGreeting, options: .regularExpression) == nil else { return body }
        return addressed(body, from: source)
    }

    /// Annotate unambiguous German writing instructions for small on-device models.
    /// Keep every other clause, especially imperatives that are addressed to the recipient.
    private static func separateDirections(_ words: String) -> String {
        let request = #"(?i)(?:^\s*(?:bitte )?(?:schreibe?|formuliere?|verfasse?)|\bmache? daraus) (?:mir |bitte )*"#
            + #"(?:eine? |die )?(?:kurze |freundliche )?(?:(?:e-?)?mail|nachricht) an "#
            + #"((?:herrn? |frau )?[\p{L}’-]+(?: (?-i:\p{Lu}[\p{L}’-]+))?)(?=\s*[,.:!?]|\s+dass\b|\s*$)"#
        let named = #"(?i)^(?:bitte )?schreibe? (?:bitte )?(?:an )?(?!mir\b|uns\b)"#
            + #"((?:herrn? |frau )?[\p{L}’-]+),?\s+dass "#
        let formal = words.range(of: #"(?i)\b(?:herrn?|frau) \p{L}+"#, options: .regularExpression) != nil
        let question = #"(?i)(?:^|(?<=[.!?\n]))\s*(?:bitte )?frage? (?:ihn|sie)(?: bitte)?,?\s+ob "#
        let availability = question + #"(?:er|sie) ([^.!?\n]*?\bzeit) hat(?=[.?!]|$)[.?!]?"#
        return words
            .replacingOccurrences(of: availability, with: formal ? " Haben Sie $1?" : " Hast du $1?",
                                  options: .regularExpression)
            .replacingOccurrences(of: named, with: "\nEmpfänger: $1\nInhalt: ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:bitte )?entschuldige dich (?:dafür|dafuer) und (?=mach(?:e)? daraus)"#,
                                  with: "Das tut mir leid. ", options: .regularExpression)
            .replacingOccurrences(of: question,
                                  with: "\nFrage an den Empfänger: Ob ", options: .regularExpression)
            .replacingOccurrences(of: request, with: "\nEmpfänger: $1\n",
                                  options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:bitte )?(?:erwähne?|schreibe?)(?: auch| noch)*,?\s+dass "#,
                                  with: "\nTeile der angesprochenen Person mit, dass ", options: .regularExpression)
    }

    /// Small local models sometimes append a stock follow-up after the complete message.
    /// Drop only an unsupported closing, never a request found in the dictation.
    private static func groundedBody(_ draft: String, from words: String) -> String {
        let request = #"(?i)\b(?:bescheid|meld\w*|rückmeldung|antwort\w*|informier\w*|wissen|wann|frag\w*|ob)\b"#
        let anticipation = #"(?i)\b(?:freu\w*|zusammenarbeit|wiedersehen)\b"#
        var text = draft
        let closings = [
            (request, #"bitte (?:gib mir|geben sie mir) (?:[^.!?\n]{0,40} )?bescheid\b"#),
            (anticipation, #"ich freue mich (?:darauf|auf)\b"#)
        ]
        for (cue, phrase) in closings where words.range(of: cue, options: .regularExpression) == nil {
            let suffix = #"(?is)(?<=[.!?])\s+"# + phrase + #"[^.!?]*[.!?]?(?:\s*danke[.!]?)?\s*$"#
            text = text.replacingOccurrences(of: suffix, with: "", options: .regularExpression)
        }
        return text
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
        let first = ["Ich ", "Unser ", "Das ", "Die ", "Wir ", "Der ", "Bitte "].contains(where: body.hasPrefix)
        let message = first ? body.prefix(1).lowercased() + body.dropFirst() : body
        return "\(greeting) \(name),\n\n\(message)"
    }

    private static func leaksDirection(_ text: String) -> Bool {
        let pattern = #"(?i)\b(?:Inhalt:|Frage an den Empfänger:|"#
            + #"Teile der angesprochenen Person|"#
            + #"Schreibstil:|Empfänger:|mach(?:e)? daraus eine|"#
            + #"formuliere? (?:es|das) (?:bitte )?(?:kurz|freundlich|höflich))"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }
}
