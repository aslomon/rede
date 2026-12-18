import SwiftUI
import UIKit

@MainActor
final class KeyboardController: UIInputViewController, TypingTarget {
    private let typing = TypingSession()
    private let remote = RemoteVoice()
    private var height: NSLayoutConstraint?
    private var hosting: UIHostingController<ExtensionBoard>?

    override func viewDidLoad() {
        super.viewDidLoad()
        typing.target = self
        typing.keyboardMode = .dictation
        typing.chooseOriginal = { [weak self] in self?.remote.toggleOriginal() }
        typing.onEdit = { [weak self] in self?.remote.finishWhenReady() }
        typing.onMic = { [weak self] in self?.mic() }
        typing.startVoice = { [weak self] in self?.mic() }
        typing.endVoice = { [weak self] in self?.remote.finishWhenReady() }
        typing.cancelVoice = { [weak self] in self?.remote.leave() }
        remote.onResult = { [weak self] in self?.insertIfUnchanged() }
        remote.changed = { [weak self] in self?.sizeToFit() }
        let root = ExtensionBoard(typing: typing, remote: remote,
                                  hide: { [weak self] in self?.dismissKeyboard() })
        let child = UIHostingController(rootView: root)
        child.view.backgroundColor = .clear
        child.view.translatesAutoresizingMaskIntoConstraints = false
        child.safeAreaRegions = []
        addChild(child)
        view.addSubview(child.view)
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            child.view.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: guide.trailingAnchor)
        ])
        child.didMove(toParent: self)
        hosting = child
        let constraint = view.heightAnchor.constraint(equalToConstant: 206)
        constraint.priority = .init(999)
        constraint.isActive = true
        height = constraint
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        typing.choosingInput = true
        typing.options = VoiceLink.read(.keyboard) ?? KeyboardOptions()
        refresh()
        sizeToFit()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        sizeToFit()
        if typing.needsGlobe != needsInputModeSwitchKey { typing.needsGlobe = needsInputModeSwitchKey }
    }

    override func viewWillDisappear(_ animated: Bool) {
        typing.revision.close()
        remote.detach()
        originalPrefix = nil
        originalSuffix = nil
        super.viewWillDisappear(animated)
    }

    override func textDidChange(_ textInput: (any UITextInput)?) { refresh() }
    override func selectionDidChange(_ textInput: (any UITextInput)?) { refresh() }

    private func refresh() {
        let proxy = textDocumentProxy
        typing.keyboardType = proxy.keyboardType ?? .default
        typing.returnKey = proxy.returnKeyType ?? .default
        typing.capitalization = proxy.autocapitalizationType ?? .sentences
        typing.allowsSuggestions = proxy.autocorrectionType != .no
        typing.refresh()
    }

    private func sizeToFit() {
        let short = traitCollection.verticalSizeClass == .compact
        let rail: CGFloat = remote.visible || typing.choosingInput ? 38 : typing.options.railHeight
        let size = typing.options.size.height(short: short) + rail
        if height?.constant != size { height?.constant = size }
    }

    private var originalPrefix: String?
    private var originalSuffix: String?
    private var originallySelected = false

    private func insertIfUnchanged() {
        guard !originallySelected, !hasSelection,
              beforeCursor == originalPrefix, afterCursor == originalSuffix else { return }
        insertOffer()
    }

    private func insertOffer() {
        guard let text = remote.consume(in: textDocumentProxy.documentIdentifier) else { return }
        let left = beforeCursor?.last
        let right = afterCursor?.first
        let separated = left.map { !$0.isWhitespace && !"([„".contains($0) } ?? false
        let space = separated && text.first?.isWhitespace == false
        let trailing = right.map { $0.isLetter || $0.isNumber } ?? false
        typing.handle(.insert((space ? " " : "") + text + (trailing ? " " : "")))
    }

    private func mic() {
        if !remote.recording {
            originalPrefix = beforeCursor
            originalSuffix = afterCursor
            originallySelected = hasSelection
        }
        remote.toggle(access: hasFullAccess, document: textDocumentProxy.documentIdentifier,
                      mode: typing.keyboardMode ?? .dictation)
    }

    var beforeCursor: String? { textDocumentProxy.documentContextBeforeInput }
    var afterCursor: String? { textDocumentProxy.documentContextAfterInput }
    var hasSelection: Bool { !(textDocumentProxy.selectedText ?? "").isEmpty }
    func type(_ text: String) { textDocumentProxy.insertText(text) }
    func erase() { textDocumentProxy.deleteBackward() }
    func move(_ offset: Int) { textDocumentProxy.adjustTextPosition(byCharacterOffset: offset) }
    func nextKeyboard() { advanceToNextInputMode() }

    func revisionSource() -> RevisionSource? {
        let document = textDocumentProxy.documentIdentifier
        let before = beforeCursor
        let after = afterCursor
        let selected = textDocumentProxy.selectedText ?? ""
        let paragraph = (before ?? "").split(separator: "\n", omittingEmptySubsequences: false).last
        let text = selected.isEmpty ? String(paragraph ?? "") : selected
        guard !text.isEmpty else { return nil }
        let label = selected.isEmpty ? "vor dem cursor" : "auswahl"
        return RevisionSource(text: text, label: label) { [weak self] value in
            guard let self, textDocumentProxy.documentIdentifier == document,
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

    private struct ExtensionBoard: View {
        let typing: TypingSession
        let remote: RemoteVoice
        let hide: () -> Void

        var body: some View {
            TypingBoard(typing: typing, recording: remote.recording, message: remote.message,
                        offer: remote.offer, otherVersion: remote.otherVersion,
                        accept: accept, dismiss: remote.leave, hide: hide)
                .background(Ink.keyboard)
                .clipShape(.rect(topLeadingRadius: 18, topTrailingRadius: 18))
                .onChange(of: typing.choosingInput) {
                    (typing.target as? KeyboardController)?.sizeToFit()
                }
        }

        private func accept() {
            (typing.target as? KeyboardController)?.insertOffer()
        }
    }
}
