import SwiftUI

struct InputChoice: View {
    let typing: TypingSession
    let speech: any SpeechSource
    let message: String
    let offer: String
    let preview: SpeechPreview?
    let dismiss: (() -> Void)?
    let accept: (() -> Void)?
    let hide: (() -> Void)?
    @State private var began: Date?
    @State private var startedRight = false
    @GestureState private var down = false

    var body: some View {
        GeometryReader { proxy in
            let space = KeySpace(proxy)
            VStack(spacing: 0) {
                if !offer.isEmpty, let accept {
                    DictationOffer(text: offer, message: message, preview: preview, dismiss: dismiss, accept: accept)
                } else {
                    choice(space)
                    if typing.speechHeld, let display = speech.display {
                        heldFooter(display)
                    } else { bottom }
                }
            }
            .frame(width: space.width, height: proxy.size.height)
            .offset(x: space.offset)
        }
        .onChange(of: down) { _, isDown in
            if !isDown { interrupt() }
        }
        .onDisappear { interrupt() }
    }

    private func choice(_ space: KeySpace) -> some View {
        GlassEffectContainer(spacing: 6) {
            MovingChoices(typing: typing, gutter: space.gutter, level: speech.display?.level ?? 0)
        }
        .contentShape(Rectangle())
        .gesture(slide(width: space.width - 28))
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private func heldFooter(_ display: SpeechDisplay) -> some View {
        let cancelling = typing.speechDirection == 1
        return HStack(spacing: 10) {
            Image(systemName: "lock.open").foregroundStyle(Ink.violet)
            if typing.cloudID != nil { Image(systemName: "cloud.fill").foregroundStyle(Ink.violet) }
            Group {
                if cancelling {
                    Text("loslassen zum abbrechen").foregroundStyle(.red)
                } else if display.phase == .starting {
                    Text("mikrofon startet …").foregroundStyle(.secondary)
                } else if display.transcript.isEmpty {
                    Text("← freihändig     abbrechen →")
                } else {
                    Text(display.transcript).truncationMode(.head)
                }
            }
            .lineLimit(1).frame(maxWidth: .infinity)
            Image(systemName: "xmark").foregroundStyle(.red)
        }
        .font(.subheadline.weight(.medium))
        .frame(height: 44).padding(.horizontal, 24)
        .allowsHitTesting(false)
    }

    private var bottom: some View {
        HStack(spacing: 0) {
            if typing.needsGlobe {
                Button { typing.handle(.nextKeyboard) } label: {
                    Image(systemName: "globe").frame(width: 44, height: 44)
                }.accessibilityLabel("nächste tastatur")
            }
            if message.isEmpty {
                Spacer(minLength: 0)
                if typing.holdHint {
                    Label("zum sprechen halten", systemImage: "hand.tap")
                        .font(.subheadline.weight(.medium)).accessibilityAddTraits(.isStaticText)
                } else {
                    ModeControl(typing: typing)
                }
                Spacer(minLength: 0)
                if let hide {
                    Button(action: hide) {
                        Image(systemName: "chevron.down").frame(width: 44, height: 44)
                    }.accessibilityLabel("ausblenden")
                }
            } else {
                Text(message).font(.footnote.weight(.medium))
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                close
            }
        }.frame(height: 44).foregroundStyle(.primary).padding(.horizontal, 10)
    }

    private var close: some View {
        Button { dismiss?() } label: {
            Image(systemName: "xmark").frame(width: 44, height: 44)
        }.accessibilityLabel("abbrechen")
    }

    private func slide(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($down) { _, state, _ in state = true }
            .onChanged { value in
                if began == nil {
                    began = value.time
                    startedRight = value.startLocation.x >= width / 2
                    typing.pressChoice(voice: startedRight)
                }
                typing.choiceTravel = value.translation.width
                if startedRight {
                    let distance = value.translation.width
                    let reach = distance < 0 ? lockDistance(width) : rightThreshold(value, width: width)
                    typing.speechTravel = max(-1, min(1, distance / reach))
                    typing.speechDirection = direction(value, width: width)
                }
            }
            .onEnded { value in
                guard let start = began else { return }
                began = nil
                if !startedRight {
                    if value.location.x >= width / 2 {
                        typing.endChoice()
                        typing.hintToHold()
                    } else {
                        if !message.isEmpty { dismiss?() }
                        typing.releaseChoice(type: true)
                    }
                    return
                }
                typing.releaseChoice(type: false)
                let destination = direction(value, width: width)
                if destination < 0 {
                    typing.lockSpeech()
                } else {
                    typing.clearHold()
                    let tap = value.time.timeIntervalSince(start) < 0.17
                    if destination > 0 || tap { typing.cancelVoice() } else { typing.endVoice() }
                    if tap && destination == 0 { typing.hintToHold() }
                }
            }
    }

    private func lockDistance(_ width: CGFloat) -> CGFloat {
        min(146, max(88, width * 0.32))
    }

    private func rightThreshold(_ drag: DragGesture.Value, width: CGFloat) -> CGFloat {
        min(48, max(18, (width - drag.startLocation.x + 10) * 0.7))
    }

    private func direction(_ drag: DragGesture.Value, width: CGFloat) -> Int {
        let delta = drag.translation.width
        let right = rightThreshold(drag, width: width)
        let threshold = lockDistance(width)
        if delta <= -(typing.speechDirection == -1 ? threshold * 0.78 : threshold) { return -1 }
        if delta > (typing.speechDirection == 1 ? right * 0.72 : right) { return 1 }
        return 0
    }

    private func interrupt() {
        guard began != nil else { return }
        began = nil
        typing.endChoice()
        if startedRight {
            typing.clearHold()
            typing.cancelVoice()
        }
    }
}
