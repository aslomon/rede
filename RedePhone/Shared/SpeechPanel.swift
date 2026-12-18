import SwiftUI

@MainActor
protocol SpeechSource: AnyObject {
    var display: SpeechDisplay? { get }
}

struct SpeechDisplay {
    enum Phase { case starting, listening, finishing }
    let phase: Phase
    var transcript = ""
    var since: Date?
    var level: CGFloat = 0
}

struct SpeechPanel: View {
    let source: any SpeechSource
    let typing: TypingSession
    @State private var space: KeySpace?

    var body: some View {
        if let display = source.display {
            let menu = typing.showingModes && display.phase == .listening
            SpeechContent(state: display, typing: typing, space: space)
                .onGeometryChange(for: KeySpace.self) { KeySpace($0) } action: { space = $0 }
                .opacity(menu ? 0 : 1)
                .allowsHitTesting(!menu)
                .accessibilityHidden(menu)
                .overlay {
                    if menu { KeyboardModeMenu(typing: typing) }
                }
                .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1), trigger: display.phase) { _, next in
                    typing.options.feedback && next == .listening
                }
        }
    }
}

private struct SpeechContent: View {
    let state: SpeechDisplay
    let typing: TypingSession
    let space: KeySpace?
    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let space, space.divided && space.width >= 620 {
                HStack(spacing: space.gutter) {
                    transcript
                    controls
                }
            } else {
                VStack(spacing: 0) {
                    transcript
                    controls
                }
            }
        }
        .frame(width: space?.width)
        .offset(x: space?.offset ?? 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .offset(y: entered || reduceMotion ? 0 : 14)
        .onAppear {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.16)) { entered = true }
        }
    }

    private var controls: some View {
        SpeechControls(state: state, typing: typing)
            .frame(maxWidth: 520, minHeight: 64, maxHeight: 64)
            .frame(maxWidth: .infinity)
    }

    private var transcript: some View {
        LiveTranscript(text: state.transcript)
            .overlay {
                if state.transcript.isEmpty {
                    Text(hint).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal)
                        .contentTransition(.opacity)
                }
            }
    }

    private var hint: String {
        switch state.phase {
        case .starting: "mikrofon startet …"
        case .finishing: "wird verarbeitet …"
        case .listening:
            switch typing.speechDirection {
            case 1: "loslassen zum abbrechen"
            case -1: "loslassen für freihändig"
            default: typing.speechHeld ? "links festsetzen · rechts abbrechen" : "freihändig · sprich jetzt"
            }
        }
    }
}

/// Follow the end until the reader takes over. New partials must never steal a drag.
private struct LiveTranscript: View {
    let text: String
    @State private var following = true
    @State private var reading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    Text(text)
                        .font(.system(.body, design: .rounded))
                        .lineSpacing(2)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("diktat")
                        .accessibilityValue(text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.top, 6)
                    Color.clear.frame(height: 8).id("end")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollIndicators(.visible)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onScrollPhaseChange { _, phase, context in
                if phase == .tracking || phase == .interacting || phase == .decelerating {
                    reading = true
                    following = false
                } else if phase == .idle && reading {
                    reading = false
                    following = context.geometry.contentSize.height - context.geometry.visibleRect.maxY <= 18
                }
            }
            .onScrollGeometryChange(for: CGSize.self) { $0.contentSize } action: { _, _ in
                guard following && !reading else { return }
                reader.scrollTo("end", anchor: .bottom)
            }
            .overlay(alignment: .bottomTrailing) {
                if !following && !reading {
                    Button {
                        following = true
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.17)) {
                            reader.scrollTo("end", anchor: .bottom)
                        }
                    } label: {
                        Image(systemName: "arrow.down.to.line")
                            .font(.body.bold()).frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .accessibilityLabel("zum aktuellen text")
                    .padding(.trailing, 10).padding(.bottom, 4)
                }
            }
        }
    }
}
