import UIKit
import Observation

@MainActor
protocol TypingTarget: AnyObject {
    var beforeCursor: String? { get }
    var afterCursor: String? { get }
    var hasSelection: Bool { get }
    func type(_ text: String)
    func erase()
    func move(_ offset: Int)
    func nextKeyboard()
    func revisionSource() -> RevisionSource?
}

@MainActor @Observable
final class TypingSession {
    weak var target: TypingTarget?
    let revision = TextRevision()
    var options = KeyboardOptions() {
        didSet {
            if oldValue.entry != options.entry { resetEntry() }
        }
    }

    func resetEntry() {
        endChoice()
        choosingInput = options.entry == .chooser
    }
    var cloudID: UUID?
    var onLocal: () -> Void = {}
    func useLocal() {
        do {
            try CloudPermit.revoke()
            cloudID = nil
            onLocal()
            showingModes = false
        } catch { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }
    var keyboardType = UIKeyboardType.default
    var returnKey = UIReturnKeyType.default
    var capitalization = UITextAutocapitalizationType.sentences
    var needsGlobe = false
    var trailingClearance: CGFloat = 0
    var allowsSuggestions = true
    var uppercase = false
    var suggestions: [String] = []
    var choosingInput = KeyboardEntry.initial == .chooser
    var showingModes = false
    var pressedChoice: Bool?
    var choiceTravel: CGFloat = 0
    var edgeMovement = EdgeMovement.resting
    var keySlide = KeyboardSlide()
    var keyExpansion: CGFloat { keySlide.expansion }
    var pressing = false
    private var response: Task<Void, Never>?
    private var pendingTyping = false

    func pressChoice(voice: Bool) {
        response?.cancel()
        pressedChoice = voice
        pressing = true
        pendingTyping = false
        keySlide = KeyboardSlide()
        choiceTravel = 0
        response = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(voice ? 80 : 115))
            guard !Task.isCancelled, let self else { return }
            pressing = false
            if pendingTyping { choosingInput = false; keySlide = KeyboardSlide() }
            if pendingTyping || (voice && !speechHeld) {
                pressedChoice = nil
                choiceTravel = 0
            }
        }
        if voice { beginHold() }
    }

    func releaseChoice(type: Bool) {
        pendingTyping = type
        guard !pressing else { return }
        pressedChoice = nil
        choiceTravel = 0
        if type { choosingInput = false; keySlide = KeyboardSlide() }
    }

    func endChoice() {
        response?.cancel()
        keySlide = KeyboardSlide()
        choiceTravel = 0
        pressing = false
        pressedChoice = nil
        pendingTyping = false
    }
    var startVoice: () -> Void = {}
    var endVoice: () -> Void = {}
    var cancelVoice: () -> Void = {}
    var onEdit: () -> Void = {}
    var voiceActive = false
    var speechHeld = false
    var speechDirection = 0
    var speechTravel: CGFloat = 0
    var speechLocked = false
    var holdHint = false
    private var hintTask: Task<Void, Never>?

    func hintToHold() {
        holdHint = true
        hintTask?.cancel()
        hintTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { self?.holdHint = false }
        }
    }

    func lockSpeech() {
        guard speechHeld else { return }
        clearHold()
        speechLocked = true
    }

    func accessibleLock() {
        guard !voiceActive else { return }
        beginHold()
        lockSpeech()
    }

    var numeric: Bool {
        [.numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad].contains(keyboardType)
    }

    func beginHold() {
        guard !voiceActive, !speechHeld else { return }
        holdHint = false
        speechLocked = false
        speechTravel = 0
        speechHeld = true
        speechDirection = 0
        startVoice()
    }

    func clearHold() {
        speechHeld = false
        speechDirection = 0
        speechTravel = 0
        speechLocked = false
    }

    private var fragment = ""
    private var literalNextKey = false
    private var plainWord = false

    var letterPrediction: LetterPrediction {
        guard plainWord, !literalNextKey, allowsSuggestions, options.suggestions,
              !voiceActive, keyboardType == .default || keyboardType == .twitter else { return .none }
        return LetterPrediction(prefix: fragment, language: options.language, candidates: suggestions)
    }

    private let completions = WordCompletions()
    private var previousSpace: Date?
    private var completionTask: Task<Void, Never>?

    func clearWord() {
        completionTask?.cancel()
        suggestions = []
        fragment = ""
        plainWord = false
    }

    func refresh() {
        let previousFragment = fragment
        let context = target?.beforeCursor
        let prefix = String((context ?? "").suffix(80))
        uppercase = options.capitals && shouldCapitalize(prefix)
        clearWord()
        guard allowsSuggestions, options.suggestions, target?.hasSelection == false,
              keyboardType == .default || keyboardType == .twitter,
              target?.afterCursor?.first?.isLetter != true else { return }
        fragment = String(prefix.reversed().prefix { $0.isLetter }.reversed())
        // A new word context outside an insertion can come from tapping in the host editor.
        if fragment != previousFragment { literalNextKey = true }
        let boundary = prefix.dropLast(fragment.count).last
        plainWord = (1...40).contains(fragment.count) && (boundary?.isWhitespace ?? true)
        guard (2...40).contains(fragment.count) else { return }
        completionTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(65))
            guard !Task.isCancelled, let self else { return }
            suggestions = completions.candidates(for: fragment, language: options.language, terms: options.terms)
        }
    }

    private func shouldCapitalize(_ prefix: String) -> Bool {
        switch capitalization {
        case .none: return false
        case .allCharacters: return true
        case .words: return prefix.last?.isWhitespace ?? true
        default:
            if [.URL, .emailAddress, .asciiCapable].contains(keyboardType) { return false }
            if prefix.isEmpty || prefix.last == "\n" { return true }
            guard prefix.last?.isWhitespace == true else { return false }
            let trimmed = prefix.trimmingCharacters(in: .whitespaces)
            return trimmed.last.map { ".!?…\n".contains($0) } ?? true
        }
    }

    func choose(_ candidate: String) {
        guard !voiceActive else { return }
        guard let target, !target.hasSelection, suggestions.contains(candidate),
              target.beforeCursor?.hasSuffix(fragment) == true, target.afterCursor?.first?.isLetter != true else {
            refresh()
            return
        }
        let original = fragment
        if !candidate.hasPrefix(original) {
            for _ in original { target.erase() }
        }
        let insertion = candidate.hasPrefix(original) ? String(candidate.dropFirst(original.count)) : candidate
        target.type(insertion + (target.afterCursor?.first?.isWhitespace == true ? "" : " "))
        previousSpace = nil
        onEdit()
        refresh()
    }

}

extension TypingSession {
    func handle(_ action: KeyAction) {
        if handleEdge(action) { return }
        guard let target else { return }
        perform(action, target: target)
    }

    private func perform(_ action: KeyAction, target: TypingTarget) {
        let last = previousSpace
        previousSpace = nil
        switch action {
        case .microphone: tapMicrophone(); return
        case .startSpeech: beginHold(); return
        case .lockSpeech: lockSpeech(); return
        case .speechDrag(let direction, let travel):
            speechDirection = direction
            speechTravel = travel
            return
        case .finishSpeech: clearHold(); endVoice(); return
        case .cancelSpeech: clearHold(); cancelVoice(); return
        case .nextKeyboard: switchKeyboard(target); return
        default: break
        }
        guard !voiceActive else { return }
        edit(action, target: target, last: last)
    }

    private func edit(_ action: KeyAction, target: TypingTarget, last: Date?) {
        switch action {
        case .insert(let string): insert(string, last: last, into: target)
        case .delete: target.erase()
        case .deleteWord: eraseWord(in: target)
        case .move(let count): target.move(count)
        default: return
        }
        onEdit()
        refresh()
        // Editor callbacks may have refreshed the cursor synchronously during insertion.
        if case .insert = action { literalNextKey = false } else { literalNextKey = true }
    }

    private func tapMicrophone() {
        if voiceActive { endVoice() } else { choosingInput = true }
    }

    private func switchKeyboard(_ target: TypingTarget) {
        if voiceActive { endVoice() }
        target.nextKeyboard()
    }

    private func insert(_ string: String, last: Date?, into target: TypingTarget) {
        if string == " ", options.doubleSpace, keyboardType == .default,
           let last, -last.timeIntervalSinceNow < 0.6, !target.hasSelection,
           let prefix = target.beforeCursor, prefix.last == " ",
           let letter = prefix.dropLast().last, letter.isLetter || letter.isNumber {
            target.erase()
            target.type(". ")
        } else {
            target.type(string)
            if string == " " { previousSpace = Date() }
        }
    }

    private func eraseWord(in target: TypingTarget) {
        guard !target.hasSelection, let text = target.beforeCursor else {
            target.erase()
            return
        }
        let suffix = text.suffix(48).reversed()
        let spaces = suffix.prefix { $0 == " " }.count
        let letters = suffix.dropFirst(spaces).prefix { $0.isLetter || $0.isNumber }.count
        for _ in 0..<max(1, spaces + letters) { target.erase() }
    }
}
