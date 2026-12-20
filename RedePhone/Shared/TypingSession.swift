import UIKit
import Observation

@MainActor
protocol TypingTarget: AnyObject {
    var typingDocument: UUID? { get }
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
    var offerAddress: () -> AddressOffer? = { nil }
    var addressOffer: AddressOffer?
    let revision = TextRevision()
    var options = KeyboardOptions() {
        didSet {
            if oldValue.dictationStart != options.dictationStart { releaseEdge(locked: false) }
            if oldValue.entry != options.entry { resetEntry() }
            if oldValue.smartKeys != options.smartKeys || oldValue.suggestions != options.suggestions ||
                oldValue.autoCorrect != options.autoCorrect ||
                oldValue.nextWords != options.nextWords || oldValue.language != options.language ||
                oldValue.terms != options.terms { refresh() }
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
    private let words = TypingWords()
    private var editing = false
    var suggestions: [String] { words.suggestions }
    var undoWord: String? { words.undoWord }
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
    let lookback = KeyboardLookback()
    var startVoice: () -> Void = {}
    var endVoice: () -> Void = {}
    var cancelVoice: () -> Void = {}
    var onEdit: () -> Void = {}
    var voiceActive = false {
        didSet { if voiceActive != oldValue { refresh() } }
    }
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

    private var previousSpace: Date?
    private var helpsTyping: Bool {
        allowsSuggestions && (options.smartKeys || options.suggestions || options.autoCorrect) && !voiceActive &&
            (keyboardType == .default || keyboardType == .twitter)
    }

    var letterPrediction: LetterPrediction { helpsTyping ? words.prediction : .none }

    func clearWord() {
        words.clear()
        addressOffer = nil
        previousSpace = nil
    }

    func refresh() {
        guard !editing else { return }
        addressOffer = offerAddress()
        let current = helpsTyping ? target?.wordContext : nil
        let prefix = current?.before ?? String((target?.beforeCursor ?? "").suffix(80))
        uppercase = options.capitals && shouldCapitalize(prefix)
        words.refresh(current, options: options)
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
        applyWord { words.choose(candidate, target: $0) }
    }

    func restoreSpelling() {
        applyWord { words.restore(in: $0) }
    }

    private func applyWord(_ apply: (TypingTarget) -> Bool) {
        guard helpsTyping, let target else { return }
        editing = true
        let applied = apply(target)
        editing = false
        previousSpace = nil
        if applied { onEdit() }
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
        editing = true
        if !helpsTyping { words.clear() }
        words.edit(action, target: target) {
            switch action {
            case .insert(let string): insert(string, last: last, into: target)
            case .delete: target.erase()
            case .deleteWord: eraseWord(in: target)
            case .move(let count): target.move(count)
            default: break
            }
        }
        if words.undoWord != nil { previousSpace = Date() }
        editing = false
        onEdit()
        refresh()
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
