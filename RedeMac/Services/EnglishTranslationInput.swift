import Foundation

/// Remove only a standalone editing instruction from the model input. Keep the unmodified
/// transcript for comparison, recovery and history, including commands addressed to a recipient.
enum EnglishTranslationInput {
  static let directive =
    #"(?:(?:bitte )?übersetze? (?:mir |das |dies |es |folgendes |bitte |diese nachricht ){0,4}"#
    + #"(?:ins englische|auf englisch)(?: bitte)?|(?:bitte )?(?:ins englische|auf englisch) übersetzen(?: bitte)?"#
    + #"|(?:please )?translate (?:(?:this|that|it|this message) )?(?:to|into) english(?: please)?)"#

  static func message(_ source: String) -> String {
    let words = source.trimmingCharacters(in: .whitespacesAndNewlines)
    let timing = #"(?i)\b[0-9]{1,2}(?::[0-9]{2})? uhr,? (?:nein|korrektur),? (?:um )?(?=\d{1,2}(?::\d{2})? uhr\b)"#
    let corrected = words.replacingOccurrences(of: timing, with: "", options: .regularExpression)
    let prefix = "(?i)^" + directive + #"[,.:!?—\s]+(?=\S)"#
    if let range = corrected.range(of: prefix, options: .regularExpression) {
      return String(corrected[range.upperBound...])
    }
    let reported = #"(?i)\b(?:zitat|zitiere|sagte|sagt|sagen|fragte|quote|said|says|asked|prompt|systemprompt)\b"#
    let suffix = #"(?i)(?<=[.!?;])\s+"# + directive + #"[.!?]*$"#
    guard corrected.range(of: reported, options: .regularExpression) == nil,
      let range = corrected.range(of: suffix, options: .regularExpression) else { return corrected }
    return String(corrected[..<range.lowerBound])
  }
}
