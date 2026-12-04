import Foundation

/// Pure, side-effect-free matcher for the "Verbesserungs-Erkennung" (MEM-2). Given the text
/// rede inserted and the field's CURRENT value (re-read later via AX), it decides whether the
/// user edited our text in place — and if so, recovers the edited version.
///
/// Conservative by design: it only reports an edit when an edited region is CLEARLY the same
/// neighborhood as what we inserted (anchored on a stable prefix + suffix, gated by a token/char
/// similarity check). When the inserted text can't be located at all (the user navigated away or
/// replaced everything), it returns `nil` rather than guessing. Fully testable without any AX state.
enum ImprovementDiff {
  /// Minimum similarity (0...1) between the inserted text and a candidate edited region for it to
  /// count as "the same text, edited" rather than unrelated field content. Tuned to accept typical
  /// copy-edits (a few words changed) while rejecting wholly different surrounding content.
  static let minimumSimilarity = 0.55

  /// Anchors shorter than this (in characters) are too weak to trust as a unique locator, so an
  /// anchored edited-region extraction is rejected to avoid matching on incidental short fragments.
  static let minimumAnchorLength = 4

  /// Bounds recovery to the same input length as the AX field reader. Oversized inputs can still
  /// be recognized as unchanged by the verbatim check.
  static let maxDiffInputLength = 20_000

  static func observeInBackground(
    inserted: String, fieldValue: String
  ) async -> (changed: Bool, finalText: String)? {
    guard !Task.isCancelled else { return nil }
    let comparison = Task.detached(priority: .utility) { () -> (changed: Bool, finalText: String)? in
      guard !Task.isCancelled else { return nil }
      return observe(inserted: inserted, fieldValue: fieldValue)
    }
    return await withTaskCancellationHandler {
      let result = await comparison.value
      return Task.isCancelled ? nil : result
    } onCancel: {
      comparison.cancel()
    }
  }

  /// Result: whether our text was changed, and the text that now stands where we inserted it.
  /// `nil` (from `observe`) means "can't locate our insertion" — never recorded.
  ///
  /// - Parameters:
  ///   - inserted: the exact text rede pasted.
  ///   - fieldValue: the field's current full value, re-read later via AX.
  static func observe(inserted: String, fieldValue: String) -> (changed: Bool, finalText: String)? {
    let insertedTrimmed = inserted.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !insertedTrimmed.isEmpty else { return nil }

    // 1. Verbatim (or trimmed / whitespace-normalized) substring → unchanged.
    if containsVerbatim(inserted: insertedTrimmed, fieldValue: fieldValue) {
      return (changed: false, finalText: insertedTrimmed)
    }

    guard insertedTrimmed.count <= maxDiffInputLength, fieldValue.count <= maxDiffInputLength else {
      return nil
    }

    // 2. Try to recover an edited-in-place region anchored on a stable prefix + suffix.
    if let edited = editedRegion(inserted: insertedTrimmed, fieldValue: fieldValue) {
      return (changed: true, finalText: edited)
    }

    // 3. Can't locate our insertion at all — don't guess.
    return nil
  }

  // MARK: - Verbatim detection

  /// True when the inserted text still appears in the field unchanged, allowing for surrounding
  /// edits and whitespace differences (exact substring, then whitespace-normalized substring).
  private static func containsVerbatim(inserted: String, fieldValue: String) -> Bool {
    if contains(inserted, in: fieldValue) { return true }
    let normalizedField = normalizeWhitespace(fieldValue)
    let normalizedInserted = normalizeWhitespace(inserted)
    guard !normalizedInserted.isEmpty else { return false }
    return contains(normalizedInserted, in: normalizedField)
  }

  private static func contains(_ pattern: String, in text: String) -> Bool {
    let patternCharacters = Array(pattern)
    return longestAnchorLength(pattern: patternCharacters, in: Array(text)) == patternCharacters.count
  }

  // MARK: - Edited-region recovery

  /// Recovers the text that now stands where we inserted, when the user edited it in place.
  /// Strategy: find the longest stable prefix and suffix of the inserted text that still appear in
  /// the field (in order); the span between them is the edited region. Guarded by a similarity check
  /// so unrelated content between two incidentally-matching anchors isn't mistaken for an edit.
  private static func editedRegion(inserted: String, fieldValue: String) -> String? {
    guard !fieldValue.isEmpty else { return nil }

    let insertedCharacters = Array(inserted)
    let fieldCharacters = Array(fieldValue)
    let prefixLength = longestAnchorLength(pattern: insertedCharacters, in: fieldCharacters)
    let suffixLength = longestAnchorLength(
      pattern: Array(insertedCharacters.reversed()), in: Array(fieldCharacters.reversed())
    )

    // Need at least one trustworthy anchor; otherwise we'd be guessing.
    guard prefixLength >= minimumAnchorLength || suffixLength >= minimumAnchorLength else {
      return nil
    }

    let prefix = String(insertedCharacters.prefix(prefixLength))
    let suffix = String(insertedCharacters.suffix(suffixLength))
    guard let region = span(in: fieldValue, between: prefix, and: suffix) else { return nil }
    let edited = region.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !edited.isEmpty, edited != inserted else { return nil }

    // Similarity guard: the recovered region must clearly be a corrected version of our text,
    // not a stretch of unrelated field content that merely sits between two matching anchors.
    guard similarity(inserted, edited) >= minimumSimilarity else { return nil }
    return edited
  }

  /// Finds the longest pattern prefix anywhere in the field in one pass using the KMP prefix
  /// table. Character equality preserves canonical equivalents and whole grapheme boundaries.
  private static func longestAnchorLength(pattern: [Character], in text: [Character]) -> Int {
    let prefixTable = matchingPrefixLengths(for: pattern)
    var matchLength = 0
    var longest = 0
    for character in text {
      matchLength = extendedMatch(
        character, length: matchLength, pattern: pattern, prefixTable: prefixTable
      )
      if matchLength == pattern.count { return matchLength }
      longest = max(longest, matchLength)
    }
    return longest
  }

  private static func matchingPrefixLengths(for pattern: [Character]) -> [Int] {
    var prefixTable = Array(repeating: 0, count: pattern.count)
    for index in 1..<pattern.count {
      prefixTable[index] = extendedMatch(
        pattern[index], length: prefixTable[index - 1], pattern: pattern, prefixTable: prefixTable
      )
    }
    return prefixTable
  }

  private static func extendedMatch(
    _ character: Character, length: Int, pattern: [Character], prefixTable: [Int]
  ) -> Int {
    var length = length
    while length > 0, pattern[length] != character {
      length = prefixTable[length - 1]
    }
    return pattern[length] == character ? length + 1 : length
  }

  /// The substring of `fieldValue` that lies between the prefix anchor and the suffix anchor
  /// (suffix located AFTER the prefix). Returns the full anchored span including the anchors,
  /// so a corrected region with intact ends is recovered as the user now sees it.
  private static func span(in fieldValue: String, between prefix: String, and suffix: String)
    -> String?
  {
    let startIndex: String.Index
    if prefix.isEmpty {
      startIndex = fieldValue.startIndex
    } else if let prefixRange = fieldValue.range(of: prefix) {
      startIndex = prefixRange.lowerBound
    } else {
      return nil
    }

    let endIndex: String.Index
    if suffix.isEmpty {
      endIndex = fieldValue.endIndex
    } else if let suffixRange = fieldValue.range(
      of: suffix, range: startIndex..<fieldValue.endIndex)
    {
      endIndex = suffixRange.upperBound
    } else {
      return nil
    }

    guard startIndex <= endIndex else { return nil }
    return String(fieldValue[startIndex..<endIndex])
  }

  // MARK: - Similarity

  /// A token-overlap (Jaccard) similarity in 0...1, with a character-level fallback for short or
  /// single-token strings. Pure and locale-light: lowercased, whitespace-tokenized.
  static func similarity(_ lhs: String, _ rhs: String) -> Double {
    let lhsTokens = tokenSet(lhs)
    let rhsTokens = tokenSet(rhs)
    if lhsTokens.count >= 2 && rhsTokens.count >= 2 {
      let intersection = lhsTokens.intersection(rhsTokens).count
      let union = lhsTokens.union(rhsTokens).count
      guard union > 0 else { return 0 }
      return Double(intersection) / Double(union)
    }
    return characterSimilarity(lhs, rhs)
  }

  private static func tokenSet(_ text: String) -> Set<String> {
    Set(
      text.lowercased()
        .components(separatedBy: .whitespacesAndNewlines)
        .filter { !$0.isEmpty }
    )
  }

  /// Character-bigram overlap fallback for short strings where token overlap is too coarse.
  private static func characterSimilarity(_ lhs: String, _ rhs: String) -> Double {
    let lhsGrams = bigrams(lhs.lowercased())
    let rhsGrams = bigrams(rhs.lowercased())
    if lhsGrams.isEmpty && rhsGrams.isEmpty { return lhs.lowercased() == rhs.lowercased() ? 1 : 0 }
    let intersection = lhsGrams.intersection(rhsGrams).count
    let union = lhsGrams.union(rhsGrams).count
    guard union > 0 else { return 0 }
    return Double(intersection) / Double(union)
  }

  private static func bigrams(_ text: String) -> Set<String> {
    let characters = Array(text)
    guard characters.count >= 2 else { return Set(characters.map(String.init)) }
    var grams = Set<String>()
    for index in 0..<(characters.count - 1) {
      grams.insert(String(characters[index...index + 1]))
    }
    return grams
  }

  // MARK: - Whitespace normalization

  /// Collapses every run of whitespace/newlines to a single space and trims the ends, so a field
  /// that re-wrapped or re-spaced our text still reads as "unchanged".
  private static func normalizeWhitespace(_ text: String) -> String {
    text.components(separatedBy: .whitespacesAndNewlines)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
  }
}
