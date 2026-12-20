import SwiftUI

struct Proposal: Identifiable {
    let id = UUID()
    let request: RewriteRequest
    let choices: [String]
    let note: String?
}

struct RewriteRequest {
    let source: String
    let range: NSRange
    let input: String
    let mode: WritingMode
    let dictated: Bool
    var cloud: CloudPermit?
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
    var approving = false
    var microphoneApproved = VoicePermissionSetup.granted
    private var pending: RewriteRequest?
    private var unclaimedSpeech: String?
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
        pad.typing.cloudID = library.cloudID
        library.onProviderChange = { [weak self] id in
            self?.pad.typing.cloudID = id
            self?.microphoneApproved = VoicePermissionSetup.granted
        }
        pad.typing.onLocal = { [weak library] in library?.refreshProvider() }
        dictation.currentInstructions = { [weak library] in library?.preferences.instructions ?? [:] }
        library.onKeyboardChange = { [weak pad] options in
            pad?.typing.options = options
            pad?.typing.refresh()
        }
        pad.typing.lookback.onDiscard = { [weak self] in
            guard let self else { return }
            dictation.discardEditorWindow(visible: pad.typing.lookback.visible)
        }
        pad.typing.startVoice = { [weak self] in self?.toggle(inline: true) }
        pad.typing.cancelVoice = { [weak self] in
            guard let self, !dictation.armed, !dictation.preparingStandby,
                  dictation.recording || dictation.phase == .preparing else { return }
            dictation.stop()
        }
        pad.typing.endVoice = { [weak self] in
            guard let self, !dictation.armed, !dictation.preparingStandby else { return }
            if dictation.recording {
                dictation.finish()
            } else if dictation.phase == .preparing { dictation.stop() }
        }
        pad.typing.onEdit = { [weak self] in
            guard let self, dictation.recording, !dictation.armed else { return }
            dictation.finish()
        }
        dictation.onKeyboardText = { [weak self] words, mode, recover, generated in
            guard let self else { return }
            if library.preferences.rememberHistory { library.save(words, mode: mode, generated: generated) }
            guard recover, !words.isEmpty else { return }
            deferredText += (deferredText.isEmpty ? "" : "\n") + words
            pad.typing.resetEntry()
        }
        dictation.onResult = { [weak self] words, cloud in
            guard let self else { return }
            receive(words, cloud: cloud)
        }
        pad.typing.refresh()
    }

    func prepareInsertion() {
        insertAt = pad.selectedRange
        previousDraft = pad.text
    }

    private func receive(_ words: String, cloud: CloudPermit?) {
        defer { insertAt = nil; previousDraft = "" }
        if library.preferences.rememberHistory { library.save(words, mode: .dictation) }
        guard previousDraft == pad.text, insertAt == pad.selectedRange else {
            deferredText = words
            if !pad.boardVisible { show("diktat zum einfügen bereit") }
            return
        }
        let draft = pad.text
        let range = pad.selectedRange
        let requested = mode
        unclaimedSpeech = words
        working = true
        rewriteJob = Task {
            do {
                let resolved = try await ModeDecision.choose(requested, words: words, field: .standard, cloud: cloud)
                try Task.checkCancellation()
                working = false
                guard draft == pad.text, range == pad.selectedRange else { return recoverProposal() }
                let canStyle = !RhythmGuide.current.isEmpty
                    && (cloud != nil || ModeInstructions.unavailableReason == nil)
                if resolved == .dictation && !pad.hasSelection && !canStyle {
                    unclaimedSpeech = nil
                    pad.dictate(words)
                } else {
                    request(RewriteRequest(source: draft, range: range, input: words, mode: resolved,
                                           dictated: true, cloud: cloud))
                }
            } catch {
                working = false
                recoverProposal()
            }
        }
    }

    func insertDeferred() {
        guard !deferredText.isEmpty else { return }
        pad.dictate(deferredText)
        deferredText = ""
    }

    func toggle(inline: Bool = false) {
        guard !working else { return }
        if dictation.recording { dictation.finish(); return }
        guard dictation.phase != .importing && dictation.phase != .finishing else { return }
        guard deferredText.isEmpty else { return }
        if !inline && (!pad.boardVisible || !pad.typing.choosingInput) { pad.showBoard() }
        if inline && pad.typing.lookback.releasing && dictation.editorWindow != nil {
            prepareInsertion()
            dictation.commitEditorWindow(library.preferences, cloudID: library.cloudID)
            return
        }
        if dictation.armed { dictation.stop() }
        if dictation.phase == .idle {
            prepareInsertion()
            dictation.prepare(library.preferences, forKeyboard: false, cloudID: library.cloudID)
        } else { dictation.stop() }
    }

    func askForMicrophone() {
        guard !approving, !working, !dictation.armed, dictation.phase == .idle else { return }
        approving = true
        Task {
            defer { approving = false }
            do {
                let setup = VoicePermissionSetup()
                if library.cloudID == nil { try await setup.authorizeSpeech() }
                try await setup.authorizeMicrophone()
                microphoneApproved = VoicePermissionSetup.granted
                show("freigegeben · zurück zur tastatur")
            } catch { problem = error.localizedDescription }
        }
    }

    func arm() {
        guard !dictation.armed, !working, !approving else { return }
        dictation.prepare(library.preferences, forKeyboard: true, cloudID: library.cloudID)
    }

    func requestRewrite() {
        guard mode != .dictation, !pad.source.isEmpty, !working else { return }
        let range = pad.hasSelection ? pad.selectedRange : NSRange(location: 0, length: pad.text.utf16.count)
        do {
            let cloud = try CloudPermit.resolve(library.cloudID)
            request(RewriteRequest(source: pad.text, range: range,
                                   input: library.preferences.applyDictionary(pad.source),
                                   mode: mode, dictated: false, cloud: cloud))
        } catch { problem = error.localizedDescription }
    }

    private func request(_ job: RewriteRequest) {
        pending = job
        if job.dictated { unclaimedSpeech = job.input }
        if job.mode == .dictation && RhythmGuide.current.isEmpty {
            offerOriginal()
        } else if job.cloud != nil && !job.dictated {
            showOnlineConsent = true
        } else { rewrite() }
    }

    func recoverProposal() {
        guard let words = unclaimedSpeech else { return }
        unclaimedSpeech = nil
        deferredText += (deferredText.isEmpty ? "" : "\n") + words
        pad.typing.resetEntry()
        if !pad.boardVisible { show("original zum einfügen bereit") }
    }

    func consentClosed() {
        guard !showOnlineConsent, pending != nil else { return }
        pending = nil
        recoverProposal()
    }

    func offerOriginal() {
        guard let job = pending else { return }
        pending = nil
        if job.dictated { present(job, choices: [], note: nil) }
    }

    func rewrite() {
        guard let job = pending else { return }
        pending = nil
        let service = RewriteService(preferences: library.preferences, cloud: job.cloud)
        working = true
        rewriteJob = Task {
            defer { working = false }
            do {
                let output = try await service.choices(for: job.input, mode: job.mode)
                try Task.checkCancellation()
                let choices = output.values.filter { !job.dictated || $0 != job.input }
                present(job, choices: choices, note: output.note)
            } catch {
                if job.dictated {
                    let note = Task.isCancelled ? nil : "kein vorschlag verfügbar. du kannst das original einfügen."
                    present(job, choices: [], note: note)
                } else if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    /// Only a new, unchanged insertion point may receive the original automatically.
    /// Keep a review step for selections, cancellation, or a cursor that has moved.
    private func present(_ job: RewriteRequest, choices: [String], note: String?) {
        if job.dictated, job.mode == .dictation, choices.isEmpty, !Task.isCancelled,
           job.range.length == 0, pad.selectedRange == job.range, pad.text == job.source {
            unclaimedSpeech = nil
            pad.dictate(job.input)
            if note != nil { show("original eingefügt") }
            return
        }
        proposal = Proposal(request: job, choices: choices, note: note)
    }

    func cancelRewrite() { rewriteJob?.cancel() }

    func apply(_ value: String, from result: Proposal) {
        let job = result.request
        if job.dictated { unclaimedSpeech = nil }
        proposal = nil
        guard pad.text == job.source, !job.dictated || pad.selectedRange == job.range else {
            if job.dictated { deferredText = value }
            problem = "dein text hat sich geändert. bitte prüfe die einfügestelle."
            return
        }
        pad.editor?.selectedRange = job.range
        if job.dictated { pad.dictate(value) } else { pad.type(value) }
        if library.preferences.rememberHistory {
            library.save(job.dictated ? value : pad.text, mode: job.mode, generated: value != job.input)
        }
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
