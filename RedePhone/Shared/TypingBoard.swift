import SwiftUI

struct TypingBoard: View {
    let typing: TypingSession
    let speech: any SpeechSource
    var message = ""
    var offer = ""
    var preview: SpeechPreview?
    var assistance: MicrophoneGuide?
    var accept: (() -> Void)?
    var dismiss: (() -> Void)?
    var showOptions: (() -> Void)?
    var hide: (() -> Void)?
    var restoreDraft: (() -> Void)?
    @Environment(\.keyboardBorder) private var extensionBorder
    @Environment(\.isEnabled) private var enabled
    @State private var editorBorder = KeyboardBorder()
    @State private var choosing = false
    @State private var addressTools = false
    @State private var quickSettings = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var active: Bool { speech.display != nil }
    private var showingSpeech: Bool {
        guard active && !typing.pressing else { return false }
        // Keep the drag target and its signal alive until the finger actually lifts.
        return !typing.speechHeld || (!typing.choosingInput && typing.options.entry == .chooser)
    }
    private var motion: Animation? { reduceMotion ? nil : .snappy(duration: 0.19) }

    var body: some View {
        ZStack {
            // Keep only the original touch alive while held. Once released, remove
            // the field completely so it cannot be focused behind the transcript.
            if showingSpeech && !typing.speechHeld {
                Color.clear
            } else if let assistance, !typing.pressing {
                MicrophoneHelp(guide: assistance, typing: typing, dismiss: dismiss)
            } else if typing.showingModes && !active && offer.isEmpty {
                KeyboardModeMenu(typing: typing)
            } else if typing.revision.visible {
                RevisionPanel(revision: typing.revision)
                    .transition(.opacity)
            } else if quickSettings {
                QuickSettings(typing: typing) { quickSettings = false }
                    .transition(.opacity)
            } else {
                input
            }
        }
        .overlay {
            if showingSpeech {
                SpeechPanel(source: speech, typing: typing)
                    .transition(.opacity)
            }
        }
        .modifier(VoiceChipLayer(speech: speech, typing: typing))
        .padding(.trailing, typing.trailingClearance)
        .clipped()
        .buttonStyle(.plain)
        .animation(motion, value: showingSpeech)
        .animation(motion, value: typing.choosingInput)
        .animation(motion, value: typing.revision.visible)
        .animation(motion, value: quickSettings)
        .animation(motion, value: typing.showingModes)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: typing.pressedChoice) { _, choice in
            typing.options.feedback && choice != nil
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: typing.speechDirection) { _, next in
            typing.options.feedback && next != 0
        }
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1), trigger: typing.speechLocked) { _, next in
            typing.options.feedback && next
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: typing.keySlide.ready) { _, ready in
            typing.options.feedback && ready
        }
        .sensoryFeedback(.selection, trigger: typing.showingModes) { _, _ in typing.options.feedback }
        .onChange(of: active, initial: true) {
            typing.voiceActive = active
            if !active { typing.clearHold(); typing.showingModes = false }
            if active {
                quickSettings = false
                choosing = false
                if typing.keySlide.returning { typing.endChoice() }
            }
        }
        .onChange(of: assistance != nil) { _, visible in
            if visible { typing.clearHold() }
        }
        .onDisappear {
            typing.releaseEdge(locked: false)
            typing.revision.close()
            typing.clearHold()
            typing.endChoice()
            typing.showingModes = false
        }
    }

    private var input: some View {
        let selecting = typing.choosingInput || !offer.isEmpty
        let returning = typing.keySlide.returning
        let pull = returning && !reduceMotion ? typing.keySlide.progress : 0
        let reveal = min(1, pull * 2.4)
        return ZStack {
            if !selecting {
                interactiveLetters
                    .opacity(showingSpeech ? 0 : max(0.01, 1 - reveal))
                    .scaleEffect(1 - pull * 0.13, anchor: .leading)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(active || returning)
                    .transition(reduceMotion ? .identity : .scale(scale: 0.93).combined(with: .opacity))
            }
            if selecting || returning {
                InputChoice(typing: typing, speech: speech, message: message, offer: offer,
                            preview: preview, dismiss: dismiss, accept: accept, hide: hide)
                    .opacity(selecting ? 1 : reveal)
                    .allowsHitTesting(selecting)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(active || returning)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.15), value: returning)
    }

    @ViewBuilder private var interactiveLetters: some View {
        if extensionBorder == nil && typing.options.entry == .edge {
            letters.environment(\.keyboardBorder, editorBorder)
                .contentShape(Rectangle())
                .gesture(EditorBorderGesture(border: editorBorder))
        } else {
            letters
        }
    }

    private var letters: some View {
        GeometryReader { proxy in
            let space = KeySpace(proxy)
            let oneHand = typing.options.layout == .left || typing.options.layout == .right
            let limit = space.divided ? (space.width - space.gutter) / 2 : space.width
            let width = oneHand ? min(limit, max(320, min(390, space.width * 0.86))) : space.width
            let split = !oneHand && space.width >= 560 &&
                (typing.options.layout == .automatic || space.divided)
            VStack(spacing: 0) {
                if typing.options.entry == .edge {
                    rail.frame(height: typing.options.railHeight)
                        .contentShape(Rectangle())
                        .allowsHitTesting(!typing.speechHeld)
                        .overlay(alignment: .top) {
                            if !choosing && message.isEmpty {
                                DictationGrip(split: split, engaged: typing.edgeMovement.downward)
                            }
                        }
                    let freeSide = typing.options.layout == .left && !space.divided ? space.width - width : 0
                    EdgeMicrophone(typing: typing, split: split, freeSide: freeSide) { strip, margin in
                        field(split: split, handleWidth: strip, edgeMargin: margin)
                    }
                        .zIndex(1)
                } else {
                    rail.frame(height: typing.options.railHeight)
                        .modifier(PullToChooser(typing: typing, width: space.width - 28))
                    field(split: split).zIndex(1)
                        .allowsHitTesting(!typing.keySlide.returning)
                }
            }
            .frame(width: width, height: proxy.size.height)
            .modifier(DragKeyboard(typing: typing, split: split))
            .frame(width: space.width, alignment: typing.options.layout == .right ? .trailing : .leading)
            .offset(x: space.offset)
            .animation(motion, value: typing.options.layout)
        }
        .foregroundStyle(.primary)
        .fontDesign(.rounded)
        .onChange(of: message) { choosing = false }
        .onChange(of: offer) { choosing = false }
        .onChange(of: typing.addressOffer?.document) { addressTools = false }
    }

    private func field(split: Bool, handleWidth: CGFloat = 0, edgeMargin: CGFloat = 0) -> some View {
        let options = typing.options
        return KeyField(uppercase: typing.uppercase, keyboardType: typing.keyboardType,
                        returnKey: typing.returnKey, needsGlobe: typing.needsGlobe,
                        split: split, recording: active, feedback: options.feedback,
                        largerLetters: options.largerLetters, numberRow: options.numberRow && !typing.numeric,
                        compactAlphabet: options.compactAlphabet, previews: options.previews,
                        showsMicrophone: options.entry == .chooser, handleWidth: handleWidth,
                        edgeMargin: edgeMargin, action: typing.handle)
            .predictingLetters { typing.letterPrediction }
            .environment(\.toolbarPullEnabled, enabled && !choosing && message.isEmpty)
    }

    @ViewBuilder private var rail: some View {
        HStack(spacing: 0) {
            if !message.isEmpty {
                Text(message).font(.subheadline).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10)
                if let dismiss { tool("xmark", "schließen", dismiss) }
            } else if choosing {
                ThumbLayoutPicker(selection: Bindable(typing).options.layout)
                tool("checkmark", "fertig") { choosing = false }
            } else if let offer = typing.addressOffer, !addressTools {
                tool("ellipsis", "werkzeuge") { addressTools = true }
                if let restoreDraft {
                    tool("text.bubble.fill", "letztes diktat prüfen", restoreDraft)
                } else {
                    ModeControl(typing: typing, compact: true)
                }
                AddressButton(offer: offer)
                    .id(offer.document)
                if let hide { tool("keyboard.chevron.compact.down", "tastatur ausblenden", hide) }
            } else {
                if typing.addressOffer != nil {
                    tool("at", "e-mail-adresse anzeigen") { addressTools = false }
                } else if let restoreDraft {
                    tool("text.bubble.fill", "letztes diktat prüfen", restoreDraft)
                } else {
                    tool("rectangle.split.2x1", "tastatur ausrichten") { choosing = true }
                }
                RevisionButtons(typing: typing)
                if typing.addressOffer != nil && restoreDraft == nil {
                    tool("rectangle.split.2x1", "tastatur ausrichten") { choosing = true }
                } else {
                    ModeControl(typing: typing, compact: true)
                }
                if let original = typing.undoWord {
                    SpellingUndoButton(word: original) { typing.restoreSpelling() }
                } else if typing.suggestions.isEmpty || typing.addressOffer != nil {
                    Spacer(minLength: 0)
                    tool("slider.horizontal.3", "anpassen") {
                        if let showOptions { showOptions() } else { quickSettings = true }
                    }
                } else {
                    suggestions
                }
                if let hide { tool("keyboard.chevron.compact.down", "tastatur ausblenden", hide) }
            }
        }
        .padding(.horizontal, 4)
        .animation(motion, value: choosing)
    }

    private var suggestions: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(typing.suggestions.prefix(max(1, Int(proxy.size.width / 100))), id: \.self) { word in
                    Button { typing.choose(word) } label: {
                        Text(word).font(.subheadline).lineLimit(1).minimumScaleFactor(0.86)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                }
            }
        }
    }

    private func tool(_ image: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image).font(.body.weight(.medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}

/// Keep the thumb clusters on either side of the actual fold, including asymmetric windows.
struct KeySpace: Equatable {
    var width: CGFloat
    var offset: CGFloat = 0
    var divided = false
    var gutter: CGFloat = 12

    init(_ geometry: GeometryProxy) {
        width = geometry.size.width
        #if compiler(>=6.4)
        if #available(iOS 27.1, *),
           let fold = geometry.reservedRegions(kind: .division).first(where: {
               $0.isActive && $0.frame.height > $0.frame.width
           }) {
            divided = true
            let left = fold.frame.midX
            gutter = max(20, fold.frame.width + 8)
            let right = width - left
            let span = 2 * min(left, right)
            if span >= 560 {
                width = span
                offset = left - span / 2
            } else if max(left, right) >= 300 {
                gutter = 12
                offset = left >= right ? 0 : fold.frame.maxX
                width = left >= right ? fold.frame.minX : width - offset
            }
        }
        #endif
    }
}
