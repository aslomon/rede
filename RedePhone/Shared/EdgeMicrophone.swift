import SwiftUI

/// The touch target never moves. Only its non-interactive glass expands over the field.
struct EdgeMicrophone<Keys: View>: View {
    let typing: TypingSession
    let split: Bool
    @ViewBuilder let keys: () -> Keys
    @State private var slide = KeyboardSlide()
    @State private var started = false
    @GestureState private var down = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let strip = MicrophoneStrip.width(for: width)
            let progress = reduceMotion ? (slide.ready ? 1 : 0) : slide.progress
            ZStack(alignment: .trailing) {
                keys()
                    .padding(.trailing, strip)
                    .padding(.leading, split ? strip : 0)
                    .opacity(1 - progress)
                    .offset(x: reduceMotion ? 0 : -progress * width * 0.18)
                    .allowsHitTesting(!slide.returning)
                    .accessibilityHidden(slide.returning)
                MicrophoneStrip(progress: progress, ready: slide.ready, recording: started)
                    .frame(width: strip + (width - strip) * progress)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                handle(width: split ? width / 2 : width)
                    .frame(width: strip)
            }
            .animation(reduceMotion || down ? nil : .snappy(duration: 0.19), value: slide)
        }
        .onChange(of: down) { _, value in
            if !value && slide.returning { finish(commit: false) }
        }
        .onDisappear {
            if slide.returning { finish(commit: false) }
        }
    }

    private func handle(width: CGFloat) -> some View {
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 12, coordinateSpace: .global)
                .updating($down) { _, tracking, _ in tracking = true }
                .onChanged { update($0.translation, width: width) }
                .onEnded { value in
                    update(value.translation, width: width)
                    finish(commit: slide.ready)
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("mikrofon")
            .accessibilityHint("freihändig diktieren")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { typing.accessibleLock() }
    }

    private func update(_ translation: CGSize, width: CGFloat) {
        guard started || !typing.voiceActive else { return }
        slide.update(translation, width: width, closing: true)
        if slide.ready && !started {
            started = true
            typing.beginHold()
        }
        if started {
            typing.speechDirection = slide.ready ? -1 : 0
            typing.speechTravel = -slide.progress
        }
    }

    private func finish(commit: Bool) {
        defer { slide = KeyboardSlide(); started = false }
        guard started, typing.speechHeld else { return }
        if commit {
            typing.lockSpeech()
        } else {
            typing.clearHold()
            typing.cancelVoice()
        }
    }
}

struct MicrophoneStrip: View {
    var progress: CGFloat = 0
    var ready = false
    var recording = false

    static func width(for width: CGFloat) -> CGFloat { min(28, max(20, width * 0.05)) }

    var body: some View {
        ZStack {
            VStack(spacing: 7) {
                Image(systemName: "mic.fill").font(.system(size: 13, weight: .semibold))
                Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
            }.opacity(max(0, 1 - 4 * progress))
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            VStack(spacing: 8) {
                Image(systemName: ready ? "lock.fill" : (recording ? "xmark" : "lock.open"))
                    .font(.system(size: 28, weight: .semibold))
                if recording {
                    VoiceChipAnchor(expansion: progress)
                } else {
                    Image(systemName: "arrow.left").font(.title3)
                }
                Text(ready ? "loslassen für freihändig" : (recording ? "abbrechen" : "weiterziehen"))
                    .font(.subheadline.weight(.semibold))
            }
            .fixedSize()
            .opacity(min(1, max(0, (progress - 0.4) * 3)))
        }
        .foregroundStyle(.white)
        .glassEffect(.regular.tint(Ink.violet), in: .rect(cornerRadius: 9 + 21 * progress))
        .padding(.vertical, 4)
        .padding(.trailing, 3)
        .accessibilityHidden(true)
    }
}
