import SwiftUI

struct Proposal: Identifiable {
    let id = UUID()
    let source: String
    let range: NSRange
    let choices: [String]
    let note: String?
}

@MainActor @Observable
final class Studio {
    let library = WritingLibrary()
    let pad = WritingPad()
    let dictation = Dictation()
    var problem: String?
    var notice: String?
    var proposal: Proposal?
    var working = false
    var showOnlineConsent = false
    private var insertAt: NSRange?
    private var previousDraft = ""
    var deferredText = ""
    private var rewriteJob: Task<Void, Never>?
    private var toast: Task<Void, Never>?

    var mode: WritingMode {
        get { library.preferences.mode }
        set { library.preferences.mode = newValue }
    }

    init() {
        pad.typing.options = library.preferences.keyboard
        library.onKeyboardChange = { [weak pad] options in
            pad?.typing.options = options
            pad?.typing.refresh()
        }
        pad.typing.onMic = { [weak self] in self?.toggle() }
        pad.typing.startVoice = { [weak self] in self?.toggle(inline: true) }
        pad.typing.cancelVoice = { [weak self] in
            guard let self, !dictation.armed else { return }
            dictation.stop()
        }
        pad.typing.endVoice = { [weak self] in
            guard let self, !dictation.armed else { return }
            if dictation.recording {
                dictation.finish()
            } else if dictation.phase == .preparing { dictation.stop() }
        }
        pad.typing.onEdit = { [weak self] in
            guard let self, dictation.recording, !dictation.armed else { return }
            dictation.finish()
        }
        dictation.onKeyboardText = { [weak self] words, mode, recover in
            guard let self else { return }
            if library.preferences.rememberHistory { library.save(words, mode: mode) }
            guard recover, !words.isEmpty else { return }
            deferredText += (deferredText.isEmpty ? "" : "\n") + words
            pad.typing.choosingInput = true
        }
        dictation.onResult = { [weak self] words in
            guard let self else { return }
            receive(words)
        }
        pad.typing.refresh()
    }

    func prepareInsertion() {
        insertAt = pad.selectedRange
        previousDraft = pad.text
    }

    private func receive(_ words: String) {
        defer { insertAt = nil; previousDraft = "" }
        if library.preferences.rememberHistory { library.save(words, mode: .dictation) }
        guard previousDraft == pad.text, insertAt == pad.selectedRange else {
            deferredText = words
            if !pad.boardVisible { show("diktat zum einfügen bereit") }
            return
        }
        pad.dictate(words)
        if mode != .dictation { requestRewrite() }
    }

    func insertDeferred() {
        guard !deferredText.isEmpty else { return }
        pad.dictate(deferredText)
        deferredText = ""
    }

    func toggle(inline: Bool = false) {
        if dictation.recording { dictation.finish(); return }
        guard dictation.phase != .importing && dictation.phase != .finishing else { return }
        guard deferredText.isEmpty else { return }
        if !inline && (!pad.boardVisible || !pad.typing.choosingInput) { pad.showBoard() }
        if dictation.armed { dictation.stop() }
        if dictation.phase == .idle {
            prepareInsertion()
            dictation.prepare(library.preferences, forKeyboard: false)
        } else { dictation.stop() }
    }

    func arm() {
        if dictation.armed {
            dictation.stop()
        } else { dictation.prepare(library.preferences, forKeyboard: true) }
    }

    func requestRewrite() {
        guard mode != .dictation, !pad.source.isEmpty, !working else { return }
        if library.preferences.online { showOnlineConsent = true } else { rewrite() }
    }

    func rewrite() {
        let settings = library.preferences
        let service = RewriteService(preferences: settings)
        let instruction = settings.instruction(for: mode)
        let source = pad.source
        let range = pad.hasSelection ? pad.selectedRange : NSRange(location: 0, length: pad.text.utf16.count)
        let document = pad.text
        guard !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            problem = "trage in den einstellungen eine anweisung für diesen modus ein."
            return
        }
        working = true
        rewriteJob = Task {
            defer { working = false }
            do {
                let input = settings.applyDictionary(source)
                let first = try await service.rewrite(input, instruction: instruction, alternate: false)
                var versions = [first.text]
                if settings.variants {
                    try Task.checkCancellation()
                    let second = try await service.rewrite(input, instruction: instruction, alternate: true)
                    if first.text != second.text { versions.append(second.text) }
                }
                try Task.checkCancellation()
                let note = RewriteModelRegistry.fallbackNote(requested: first.requestedModelID, used: first.usedModelID)
                proposal = Proposal(source: document, range: range, choices: versions, note: note)
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    func cancelRewrite() { rewriteJob?.cancel() }

    func apply(_ value: String, from result: Proposal) {
        proposal = nil
        guard pad.text == result.source else {
            problem = "dein text hat sich geändert. bitte erneut umschreiben."
            return
        }
        pad.editor?.selectedRange = result.range
        pad.type(value)
        if library.preferences.rememberHistory { library.save(pad.text, mode: mode) }
    }

    func copy(_ text: String) {
        UIPasteboard.general.string = text
        show("kopiert")
    }

    func show(_ message: String) {
        toast?.cancel()
        notice = message
        UIAccessibility.post(notification: .announcement, argument: message)
        toast = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { notice = nil }
        }
    }
}
