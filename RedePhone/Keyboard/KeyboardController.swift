import SwiftUI
import UIKit

@MainActor
final class KeyboardController: UIInputViewController, TypingTarget {
    private let typing = TypingSession()
    private let remote = RemoteVoice()
    private let border = KeyboardBorder()
    private var visibility: Task<Void, Never>?
    private var remembered = KeyboardAdjustments(KeyboardOptions())
    private var height: NSLayoutConstraint?
    private var leadingInset: NSLayoutConstraint?
    private var hosting: UIHostingController<ExtensionBoard>?
    override func viewDidLoad() {
        super.viewDidLoad()
        hasDictationKey = true
        typing.target = self
        typing.lookback.onDiscard = { [weak self] in self?.remote.capture.discard() }
        typing.offerAddress = { [weak self] in self?.currentAddresses() }
        typing.onEdit = { [weak self] in self?.remote.finishWhenReady() }
        typing.startVoice = { [weak self] in self?.mic() }
        typing.endVoice = { [weak self] in self?.remote.finishWhenReady() }
        typing.cancelVoice = { [weak self] in
            guard let self, remote.display != nil else { return }
            remote.leave()
        }
        remote.onResult = { [weak self] in self?.insertIfUnchanged() }
        remote.changed = { [weak self] in self?.sizeToFit() }
        border.install(on: view)
        let root = ExtensionBoard(typing: typing, remote: remote, border: border,
                                  hide: { [weak self] in self?.dismissKeyboard() })
        let child = UIHostingController(rootView: root)
        // The remote keyboard can pass touches through fully transparent pixels
        // between glyphs and beside the grip. Keep one continuous input surface.
        child.view.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.02)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        child.safeAreaRegions = []
        addChild(child)
        view.addSubview(child.view)
        let leading = child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor)
        leadingInset = leading
        NSLayoutConstraint.activate([
            leading,
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        child.didMove(toParent: self)
        hosting = child
        let constraint = view.heightAnchor.constraint(equalToConstant: 212)
        constraint.priority = .init(999)
        constraint.isActive = true
        height = constraint
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        typing.cloudID = hasFullAccess ? CloudPermit.currentID : nil
        var options: KeyboardOptions = VoiceLink.read(.keyboard) ?? typing.options
        do {
            if let local = try KeyboardAppearance.read(), local.baseline == options.basis {
                _ = options.apply(local)
            } else {
                _ = options.adoptAdjustments()
            }
        } catch { remote.settingsUnavailable() }
        remembered = KeyboardAdjustments(options)
        typing.options = options
        typing.resetEntry()
        refresh()
        sizeToFit()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Keep the entire right edge touchable, including the space beside the camera.
        // Reserve that space visually inside the board instead of clipping its host.
        let safe = view.safeAreaInsets
        let short = traitCollection.verticalSizeClass == .compact
        let limit: CGFloat = short ? 54 : 12
        let left = min(limit, safe.left)
        let right = min(limit, safe.right)
        if leadingInset?.constant != left { leadingInset?.constant = left }
        if typing.trailingClearance != right { typing.trailingClearance = right }
        sizeToFit()
        if typing.needsGlobe != needsInputModeSwitchKey { typing.needsGlobe = needsInputModeSwitchKey }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        visibility?.cancel()
        visibility = Task { [weak self] in
            self?.updateCapture()
            while !Task.isCancelled && self != nil {
                try? await Task.sleep(for: .milliseconds(380))
                guard !Task.isCancelled, let self else { return }
                let lead = typing.lookback
                if lead.enabled || (lead.visible && LookbackPermission.current != nil) { updateCapture() }
            }
        }
    }
    private func updateCapture() {
        guard visibility != nil else { return }
        let visible = viewIfLoaded?.window != nil && viewIfLoaded?.window?.isHidden == false
        let available = visible && textDocumentProxy.isSecureTextEntry != true
        remote.capture.update(typing.lookback, access: available && hasFullAccess,
                              document: available ? typingDocument : nil, idle: remote.idle)
    }
    override func viewWillDisappear(_ animated: Bool) {
        visibility?.cancel()
        visibility = nil
        typing.lookback.phase = .off
        border.cancel()
        typing.clearWord()
        typing.revision.close()
        remote.detach()
        originalPrefix = nil
        originalSuffix = nil
        originalSelection = ""
        super.viewWillDisappear(animated)
    }
    override func textDidChange(_ textInput: (any UITextInput)?) { refresh() }
    override func selectionDidChange(_ textInput: (any UITextInput)?) { refresh() }

    func refresh() {
        let proxy = textDocumentProxy
        if visibility != nil && remote.capture.moved(to: typingDocument, secure: proxy.isSecureTextEntry == true) {
            updateCapture()
        }
        typing.keyboardType = proxy.keyboardType ?? .default
        typing.returnKey = proxy.returnKeyType ?? .default
        typing.capitalization = proxy.autocapitalizationType ?? .sentences
        typing.allowsSuggestions = proxy.autocorrectionType != .no
        typing.refresh()
    }

    private func updatePreferences(to options: KeyboardOptions) {
        sizeToFit()
        let current = KeyboardAdjustments(options)
        guard current != remembered else { return }
        remembered = current
        remote.configure(options)
        do {
            let change = KeyboardAdjustments.Pending(baseline: options.basis, appearance: current)
            try KeyboardAppearance.save(change)
            if hasFullAccess { try VoiceLink.write(change, to: .adjustments) }
        } catch { remote.settingsUnavailable() }
    }

    private func sizeToFit() {
        let short = traitCollection.verticalSizeClass == .compact
        let choosing = typing.choosingInput || !remote.offer.isEmpty
        let size = typing.options.height(short: short, choosing: choosing, numeric: typing.numeric)
        if height?.constant != size { height?.constant = size }
    }

    private var originalPrefix: String?
    private var originalSuffix: String?
    private var originalSelection = ""

    private func insertIfUnchanged() {
        guard originalSelection.isEmpty, !hasSelection,
              beforeCursor == originalPrefix, afterCursor == originalSuffix else { return }
        insertOffer()
    }

    private func insertOffer() {
        guard originalPrefix == beforeCursor, originalSuffix == afterCursor,
              originalSelection == (textDocumentProxy.selectedText ?? "") else {
            remote.moved()
            return
        }
        guard let document = typingDocument else { remote.moved(); return }
        guard let text = remote.consume(in: document) else { return }
        let left = beforeCursor?.last
        let right = afterCursor?.first
        let separated = left.map { !$0.isWhitespace && !"([„".contains($0) } ?? false
        let space = separated && text.first?.isWhitespace == false
        let trailing = right.map { $0.isLetter || $0.isNumber } ?? false
        typing.voiceActive = false
        typing.handle(.insert((space ? " " : "") + text + (trailing ? " " : "")))
    }

    private func rememberField() {
        originalPrefix = beforeCursor
        originalSuffix = afterCursor
        originalSelection = textDocumentProxy.selectedText ?? ""
    }

    private func restore() {
        guard let document = typingDocument else { return }
        rememberField()
        remote.restore(in: document)
    }

    private func mic() {
        if remote.recording { remote.finishWhenReady(); return }
        guard hasFullAccess else { return remote.requireAccess() }
        guard let document = typingDocument else { return remote.capture.discard() }
        rememberField()
        remote.toggle(document: document,
                      options: typing.options, cloudID: typing.cloudID,
                      field: WritingDestination(type: typing.keyboardType, action: typing.returnKey),
                      released: typing.lookback.releasing && textDocumentProxy.isSecureTextEntry != true)
    }

    private struct ExtensionBoard: View {
        let typing: TypingSession
        let remote: RemoteVoice
        let border: KeyboardBorder
        let hide: () -> Void

        private var board: TypingBoard {
            let resume: (() -> Void)? = remote.hasDraft ? { restore() } : nil
            return TypingBoard(typing: typing, speech: remote, message: remote.message,
                        offer: remote.offer, preview: remote.preview, assistance: remote.guide,
                        accept: accept, dismiss: remote.leave, hide: hide,
                        restoreDraft: resume)
        }

        var body: some View {
            board
                .environment(\.keyboardBorder, border)
                .background {
                    if let stream = remote.inputStream {
                        MicrophoneMeter(stream: stream)
                            .id(ObjectIdentifier(stream))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .bottom) {
                    if remote.hasDraft && typing.choosingInput && !typing.showingModes && remote.guide == nil {
                        Button("letztes diktat prüfen", systemImage: "text.bubble") {
                            (typing.target as? KeyboardController)?.restore()
                        }
                        .buttonStyle(.glass).controlSize(.large)
                        .padding(.bottom, 46)
                    }
                }
                .onChange(of: [typing.lookback.visible, remote.idle]) {
                    (typing.target as? KeyboardController)?.updateCapture()
                }
                .onChange(of: typing.options) { _, new in
                    (typing.target as? KeyboardController)?.updatePreferences(to: new)
                }
                .onChange(of: typing.choosingInput) {
                    (typing.target as? KeyboardController)?.sizeToFit()
                }
        }

        private func restore() {
            (typing.target as? KeyboardController)?.restore()
        }

        private func accept() {
            (typing.target as? KeyboardController)?.insertOffer()
        }
    }
}

extension KeyboardController {
    var typingDocument: UUID? {
        // UIKit can return nil between two fields during textDidChange. Read
        // the public getter before Swift attempts its non-optional UUID bridge.
        let getter = #selector(getter: UITextDocumentProxy.documentIdentifier)
        return textDocumentProxy.perform(getter)?.takeUnretainedValue() as? UUID
    }
    var beforeCursor: String? { textDocumentProxy.documentContextBeforeInput }
    var afterCursor: String? { textDocumentProxy.documentContextAfterInput }
    var hasSelection: Bool { !(textDocumentProxy.selectedText ?? "").isEmpty }
    func type(_ text: String) { textDocumentProxy.insertText(text) }
    func erase() { textDocumentProxy.deleteBackward() }
    func move(_ offset: Int) { textDocumentProxy.adjustTextPosition(byCharacterOffset: offset) }
    func nextKeyboard() { advanceToNextInputMode() }

    func revisionSource() -> RevisionSource? {
        guard let document = typingDocument else { return nil }
        let before = beforeCursor
        let after = afterCursor
        let selected = textDocumentProxy.selectedText ?? ""
        let paragraph = (before ?? "").split(separator: "\n", omittingEmptySubsequences: false).last
        let text = selected.isEmpty ? String(paragraph ?? "") : selected
        guard !text.isEmpty else { return nil }
        let label = selected.isEmpty ? "vor dem cursor" : "auswahl"
        return RevisionSource(text: text, label: label) { [weak self] value in
            guard let self, typingDocument == document,
                  beforeCursor == before, afterCursor == after,
                  (textDocumentProxy.selectedText ?? "") == selected else { return false }
            if selected.isEmpty {
                guard beforeCursor?.hasSuffix(text) == true else { return false }
                let unchanged = zip(text, value).prefix { $0 == $1 }.count
                let replacement = String(value.dropFirst(unchanged))
                for _ in text.dropFirst(unchanged) { textDocumentProxy.deleteBackward() }
                if !replacement.isEmpty { textDocumentProxy.insertText(replacement) }
            } else {
                textDocumentProxy.insertText(value)
            }
            refresh()
            return true
        }
    }
}
