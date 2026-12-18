import Foundation

/// Resolve only direct requests about this dictation. Both processing paths use the same local
/// check, before any classifier sees app, field or selection data. No model can infer English.
enum EnglishRequest {
    private static let direct = EnglishTranslationInput.directive

    static func matches(_ transcript: String) -> Bool {
        guard transcript.localizedCaseInsensitiveContains("engl") else { return false }
        let text = transcript.lowercased()
        if contains(text, #"^(?:ich zitiere|i quote|["„“«])"#) { return false }
        let revision = #"[.!?;,]\s+(?:nein|korrektur|no|actually)[,:]?\s+"#
        if contains(text, revision + direct + #"[.!?]*$"#) { return true }
        if ConservativePurposeClassifier.explicitCorrection(in: text) != nil { return false }
        if contains(text, "^" + direct + #"[,.:!?—\s]+(?!(?:bitte|please)[.!?]*$)[\p{L}\p{N}„“"]"#) {
            return !contains(text, #"\b(?:doch nicht|nicht übersetzen|do not translate|don't translate)\b"#)
        }
        // A trailing command needs a separate clause. A prompt, quotation or request addressed
        // to someone else can itself contain a translation task.
        let indirect = #"\b(?:sag(?:e|t|te|en)?|frag(?:e|t|te|en)?|zitat|translate the|said|says|asked|quote)\b"#
        guard !text.contains(where: { "\"„“”«»".contains($0) }),
              !contains(text, #"\b(?:prompt|systemprompt|ki[- ]anweisung|schreibe?|write|ask|tell)\b"#),
              !contains(text, indirect)
        else { return false }
        let end = direct + #"[.!?]*$"#
        // "Hallo Tom, ich komme später. Übersetz das bitte ins Englische." is a complete
        // message followed by an editing instruction. "Tom, bitte übersetze das" is not.
        if contains(text, #"[.!?;]\s+"# + end) { return true }
        let recipient = #"^(?:hallo|hi|hey|dear|liebe[rn]?|guten tag|sehr geehrte[rn]?|kannst du|can you|could you)\b"#
        guard !contains(text, recipient), !contains(text, #"^\p{L}+,?\s+"# + end) else { return false }
        // Without punctuation, require an imperative or a polite request. A bare infinitive
        // can describe the speaker's own plans, e.g. "Ich muss den Vertrag ins Englische übersetzen."
        return contains(text, #"\s+(?=bitte |please |übersetze? |translate )"# + end)
    }

    private static func contains(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
