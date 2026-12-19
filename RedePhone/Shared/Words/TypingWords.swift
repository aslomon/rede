import Observation
import UIKit

@MainActor
@Observable
final class TypingWords {
    private struct Correction {
        let written: WordContext
        let typed: String
        let replacement: String
    }

    private var context: WordContext?
    private var choices: [WordOption] = []
    private var replacement: String?
    private var undo: Correction?
    private var typedLetters = 0
    private var literalNextKey = false
    private let checker = WordCompletions()
    private var lookup: Task<Void, Never>?
    private var preferences: KeyboardOptions?
    var suggestions: [String] { preferences?.suggestions == true ? choices.map(\.word) : [] }
    var undoWord: String? { undo?.typed }

    var prediction: LetterPrediction {
        guard let context, context.isPlain, context.atWordEnd, !literalNextKey, let preferences, preferences.smartKeys,
              (1...40).contains(context.fragment.count) else { return .none }
        let candidates = choices.filter { $0.original == context.fragment }.map(\.word)
        let wordEnd = typedLetters >= 2 && typedLetters == context.fragment.count && context.after.isEmpty
        return LetterPrediction(prefix: context.fragment, language: preferences.language, candidates: candidates,
                                favorsSpace: wordEnd)
    }

    func clear() {
        lookup?.cancel()
        lookup = nil
        context = nil
        preferences = nil
        choices = []
        replacement = nil
        typedLetters = 0
        literalNextKey = false
        undo = nil
    }

    func refresh(_ current: WordContext?, options: KeyboardOptions) {
        guard let current else { clear(); return }
        guard current != context || preferences != options else { return }
        lookup?.cancel()
        if current != undo?.written || !options.autoCorrect { undo = nil }
        literalNextKey = current != context
        typedLetters = 0
        preferences = options
        context = current
        replacement = nil
        choices = []
        guard current.atWordEnd, !current.fragment.isEmpty || (options.suggestions && options.nextWords) else { return }

        let base = GermanSuggestions(context: current, terms: options.terms,
                                     language: options.language, nextWords: options.nextWords)
        choices = base.choices
        if options.autoCorrect { replacement = base.correction }
        guard options.suggestions, current.acceptsCompletion,
              current.fragment.count >= 2, choices.count < 3 else { return }
        lookup = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(38))
            guard !Task.isCancelled, let self, context == current else { return }
            choices = checker.enrich(base, for: current.fragment, language: options.language)
        }
    }

    /// The caller suppresses synchronous editor callbacks until the document edit is complete.
    /// Automatic replacement requires proof that this keyboard typed the entire token.
    func edit(_ action: KeyAction, target: TypingTarget, fallback: () -> Void) {
        let prior = context
        let count = typedLetters
        let applied = performCorrection(action, target: target)
        if !applied { fallback() }
        guard let preferences else { return }
        refresh(target.wordContext, options: preferences)
        literalNextKey = true
        guard case .insert(let letter) = action else { typedLetters = 0; return }
        literalNextKey = false
        guard letter.count == 1, letter.first?.isLetter == true,
              let current = context, current.document == prior?.document,
              let prior, current.before == String((prior.before + letter).suffix(80)),
              prior.after == current.after, current.fragment == prior.fragment + letter else {
            typedLetters = 0
            return
        }
        typedLetters = count + 1
    }

    private func performCorrection(_ action: KeyAction, target: TypingTarget) -> Bool {
        if action == .delete, undo != nil { return restore(in: target) }
        undo = nil
        guard case .insert(" ") = action, let context, context.isPlain, context.after.isEmpty,
              typedLetters == context.fragment.count, let replacement,
              let options = preferences, options.autoCorrect,
              safeToCorrect(context.fragment, with: replacement),
              let verified = checker.verifiedCorrection(replacement, in: context, language: options.language),
              target.wordContext == context else { return false }
        let inserted = verified + " "
        replace(context.fragment, with: inserted, in: target)
        let expected = String((context.before.dropLast(context.fragment.count) + inserted).suffix(80))
        if let latest = target.wordContext, latest.document == context.document,
           latest.before == expected, latest.after == context.after {
            undo = Correction(written: latest, typed: context.fragment, replacement: inserted)
        }
        return true
    }

    private func safeToCorrect(_ word: String, with candidate: String) -> Bool {
        word != candidate && word.count >= 4 && word.dropFirst().allSatisfy(\.isLowercase) &&
            word.allSatisfy(\.isLetter) && candidate.allSatisfy(\.isLetter) &&
            !candidate.lowercased().hasPrefix(word.lowercased())
    }

    func restore(in target: TypingTarget) -> Bool {
        guard let undo else { return false }
        self.undo = nil
        guard target.wordContext == undo.written, undo.written.before.hasSuffix(undo.replacement) else { return false }
        replace(undo.replacement, with: undo.typed, in: target)
        typedLetters = 0
        literalNextKey = true
        return true
    }

    func choose(_ candidate: String, target: TypingTarget) -> Bool {
        guard preferences?.suggestions == true, let context,
              let option = choices.first(where: { $0.word == candidate }),
              target.wordContext == context, context.before.hasSuffix(option.original) else { return false }
        undo = nil
        replace(option.original, with: option.word + context.trailingSpace, in: target)
        return true
    }

    private func replace(_ original: String, with result: String, in target: TypingTarget) {
        let same = zip(original, result).prefix { $0 == $1 }.count
        for _ in original.dropFirst(same) { target.erase() }
        let insertion = String(result.dropFirst(same))
        if !insertion.isEmpty { target.type(insertion) }
    }
}

extension TypingTarget {
    var wordContext: WordContext? {
        guard let typingDocument, !hasSelection else { return nil }
        return WordContext(document: typingDocument, before: beforeCursor ?? "", after: afterCursor ?? "")
    }
}
