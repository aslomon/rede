import SwiftUI
import UIKit

@MainActor @Observable
final class WritingPad: TypingTarget {
    let typingDocument: UUID? = UUID()
    let typing = TypingSession()
    weak var editor: UITextView?
    var text = ""
    var boardVisible = true
    var useSystem = false
    var canUndo = false
    var canRedo = false
    var selectedRange = NSRange(location: 0, length: 0)
    var beforeCursor: String? { editor?.section(before: true) }
    var afterCursor: String? { editor?.section(before: false) }
    var hasSelection: Bool { selectedRange.length != 0 }
    var source: String {
        guard hasSelection, let range = Range(selectedRange, in: text) else { return text }
        return String(text[range])
    }

    init() {
        typing.target = self
        typing.needsGlobe = true
    }

    func type(_ string: String) {
        guard let editor else { return }
        if !editor.isFirstResponder { editor.becomeFirstResponder() }
        editor.insertText(string)
        update(editor)
    }

    func dictate(_ words: String) {
        let left = beforeCursor?.last
        let right = afterCursor?.first
        let before = left.map { !$0.isWhitespace && !"([„".contains($0) } ?? false
        let after = right.map { $0.isLetter || $0.isNumber } ?? false
        type((before ? " " : "") + words + (after ? " " : ""))
    }

    func replaceAll(_ value: String) {
        guard let editor else { return }
        editor.selectedRange = NSRange(location: 0, length: editor.text.utf16.count)
        type(value)
    }

    func erase() {
        guard let editor else { return }
        editor.deleteBackward()
        update(editor)
    }

    func move(_ offset: Int) {
        guard let editor, let range = editor.selectedTextRange,
              let next = editor.position(from: range.start, offset: offset) else { return }
        editor.selectedTextRange = editor.textRange(from: next, to: next)
        update(editor)
    }

    func revisionSource() -> RevisionSource? {
        let snapshot = text
        let range = selectedRange
        let selection = hasSelection
        return RevisionSource(text: source, label: selection ? "auswahl" : "entwurf") { [weak self] value in
            guard let self, text == snapshot, selectedRange == range else { return false }
            if selection { type(value) } else { replaceAll(value) }
            return true
        }
    }

    func nextKeyboard() {
        useSystem = true
        boardVisible = false
        editor?.inputView = nil
        editor?.reloadInputViews()
        editor?.becomeFirstResponder()
    }

    func showBoard() {
        useSystem = false
        boardVisible = true
        editor?.resignFirstResponder()
        editor?.inputView = UIView(frame: .zero)
        editor?.reloadInputViews()
        typing.resetEntry()
        typing.refresh()
    }

    func hide() {
        editor?.resignFirstResponder()
        boardVisible = false
    }

    func update(_ view: UITextView) {
        text = view.text
        selectedRange = view.selectedRange
        canUndo = view.undoManager?.canUndo == true
        canRedo = view.undoManager?.canRedo == true
        typing.refresh()
    }

    func undo(redo: Bool = false) {
        guard let editor else { return }
        if redo { editor.undoManager?.redo() } else { editor.undoManager?.undo() }
        update(editor)
    }
}

private extension UITextView {
    func section(before: Bool) -> String? {
        guard let selection = selectedTextRange else { return nil }
        let edge = before ? selection.start : selection.end
        let from = before ? (position(from: edge, offset: -90) ?? beginningOfDocument) : edge
        let end = before ? edge : (position(from: edge, offset: 4) ?? endOfDocument)
        guard let range = textRange(from: from, to: end) else { return nil }
        return text(in: range)
    }
}

struct PadEditor: UIViewRepresentable {
    let pad: WritingPad

    func makeCoordinator() -> Coordinator { Coordinator(pad) }

    func makeUIView(context: Context) -> UITextView {
        let editor = UITextView()
        editor.delegate = context.coordinator
        editor.text = pad.text
        editor.selectedRange = pad.selectedRange
        editor.accessibilityLabel = "dein text"
        editor.backgroundColor = .clear
        editor.textContainerInset = UIEdgeInsets(top: 14, left: 12, bottom: 18, right: 12)
        let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .title3)
        editor.font = UIFont(descriptor: descriptor.withDesign(.rounded) ?? descriptor, size: 0)
        editor.adjustsFontForContentSizeCategory = true
        editor.tintColor = UIColor(Ink.violet)
        editor.alwaysBounceVertical = true
        editor.autocorrectionType = .no
        editor.inputView = pad.useSystem ? nil : UIView(frame: .zero)
        editor.inputAssistantItem.leadingBarButtonGroups = []
        editor.inputAssistantItem.trailingBarButtonGroups = []
        pad.editor = editor
        return editor
    }

    func updateUIView(_ uiView: UITextView, context: Context) {}

    final class Coordinator: NSObject, UITextViewDelegate {
        let pad: WritingPad
        init(_ pad: WritingPad) { self.pad = pad }
        func textViewDidChange(_ view: UITextView) { pad.update(view) }
        func textViewDidChangeSelection(_ view: UITextView) { pad.update(view) }
        func textViewDidBeginEditing(_ view: UITextView) {
            if !pad.boardVisible && !pad.useSystem { pad.typing.resetEntry() }
            pad.boardVisible = !pad.useSystem
        }
        func textViewShouldBeginEditing(_ textView: UITextView) -> Bool { true }
    }
}
