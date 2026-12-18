import SwiftUI

/// A single, continuous touch can choose typing, hold to dictate, or latch hands-free.
struct InputChoice: View {
    let typing: TypingSession
    let recording: Bool
    let message: String
    let offer: String
    let otherVersion: String?
    let startTyping: () -> Void
    let dismiss: (() -> Void)?
    let accept: (() -> Void)?
    let hide: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pickingMode = false
    @State private var began: Date?
    @State private var startedRight = false
    @State private var originalX: CGFloat = 0
    @State private var lastX: CGFloat = 0
    @State private var holding = false
    @GestureState private var down = false

    private var slidingLeft: Bool { down && startedRight && lastX < originalX - 60 }
    private var latched: Bool { down && startedRight && lastX > originalX + 52 }
    private var live: Bool { recording || holding && down }
    private var title: String {
        if slidingLeft { return "abbrechen" }
        if latched { return "freihändig" }
        if live { return down ? "loslassen" : "einfügen" }
        return "mikrofon"
    }

    var body: some View {
        GeometryReader { proxy in
            let space = KeySpace(proxy)
            VStack(spacing: 0) {
                if pickingMode {
                    KeyboardModeMenu(typing: typing) { pickingMode = false }
                } else {
                    if !offer.isEmpty, let accept {
                        DictationOffer(text: offer, message: message, accept: accept)
                    } else {
                        choice(space)
                    }
                    bottom
                }
            }
            .frame(width: space.width, height: proxy.size.height)
            .offset(x: space.offset)
        }
        .onChange(of: down) { _, isDown in
            if !isDown, began != nil {
                if holding { typing.cancelVoice() }
                reset()
            }
        }
        .onDisappear {
            if holding { typing.cancelVoice() }
            reset()
        }
    }

    private func choice(_ space: KeySpace) -> some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: space.gutter) {
                side("tastatur", "keyboard", voice: false)
                    .accessibilityAction { chooseTyping() }
                side(title, voiceIcon, voice: true)
                    .accessibilityHint("halten und loslassen oder für freihändiges diktat tippen")
                    .accessibilityAction { typing.onMic() }
            }
        }
        .contentShape(Rectangle())
        .gesture(slide(width: space.width - 28))
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    private var voiceIcon: String {
        if slidingLeft { return "xmark" }
        if latched { return "lock.fill" }
        if live { return down ? "waveform" : "checkmark" }
        return "mic.fill"
    }

    private func side(_ label: String, _ symbol: String, voice: Bool) -> some View {
        let pressed = down && (voice == (startedRight && !slidingLeft || !startedRight && lastX > originalX + 52))
        let color: Color? = voice ? (live ? Ink.dark : Ink.violet) : nil
        return VStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: voice ? 43 : 39, weight: .medium))
                .frame(height: 50)
                .contentTransition(.symbolEffect(.replace))
            VStack(spacing: 3) {
                Text(label).font(.system(size: 19, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
                if !live {
                    Text(voice ? "halten oder antippen" : "nach rechts zum diktat")
                        .font(.footnote).lineLimit(1).minimumScaleFactor(0.72)
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(voice ? live ? Ink.lime : .white : Color.primary)
        .glassEffect(.regular.tint(color).interactive(), in: .rect(cornerRadius: 35))
        .scaleEffect(pressed && !reduceMotion ? 0.965 : 1)
        .animation(reduceMotion ? nil : .snappy(duration: 0.19), value: pressed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }

    private var bottom: some View {
        HStack(spacing: 0) {
            if typing.needsGlobe && !live {
                Button { typing.handle(.nextKeyboard) } label: {
                    Image(systemName: "globe").frame(width: 44, height: 44)
                }.accessibilityLabel("nächste tastatur")
            }
            if !offer.isEmpty {
                Button("tippen", action: startTyping).frame(minWidth: 58, minHeight: 44)
                Spacer()
                if let otherVersion {
                    Button(otherVersion) { typing.chooseOriginal?() }.frame(minHeight: 44)
                    Spacer()
                }
            } else {
                if let mode = typing.keyboardMode, !live, message.isEmpty {
                    Button { pickingMode = true } label: {
                        HStack(spacing: 4) {
                            Text(mode == .custom ? "eigener" : mode.rawValue.lowercased())
                            Image(systemName: "chevron.up.chevron.down").font(.caption2.bold())
                        }
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 7).frame(minHeight: 44)
                    }.accessibilityLabel("diktiermodus, " + mode.rawValue)
                }
                if live || !message.isEmpty {
                    Text(hint).font(.footnote.weight(.medium))
                        .lineLimit(2).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                } else {
                    RevisionButtons(typing: typing)
                }
            }
            if live || !message.isEmpty || !offer.isEmpty {
                Button { dismiss?() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("abbrechen")
            } else if let hide {
                Button(action: hide) {
                    Image(systemName: "chevron.down").frame(width: 44, height: 44)
                }.accessibilityLabel("ausblenden")
            }
        }.frame(height: 44).foregroundStyle(.primary).padding(.horizontal, 8)
    }

    private var hint: String {
        if slidingLeft { return "loslassen und tippen" }
        if latched { return "loslassen und weitersprechen" }
        if !message.isEmpty { return message }
        if live { return "← abbrechen     ·     freihändig →" }
        return "halten zum diktieren"
    }

    private func slide(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($down) { _, state, _ in state = true }
            .onChanged { value in
                lastX = value.location.x
                guard began == nil else { return }
                began = Date()
                originalX = value.startLocation.x
                startedRight = originalX >= width / 2
                if startedRight && !recording && offer.isEmpty {
                    holding = true
                    typing.startVoice()
                }
            }
            .onEnded { value in
                guard let began else { return }
                defer { reset() }
                let delta = value.translation.width
                if !startedRight {
                    if value.location.x >= width / 2 { typing.onMic() } else { chooseTyping() }
                } else if delta < -60 {
                    chooseTyping(discard: true)
                } else if !holding {
                    if !offer.isEmpty { accept?() } else { typing.onMic() }
                } else if delta <= 52 && -began.timeIntervalSinceNow > 0.24 {
                    typing.endVoice()
                }
            }
    }

    private func chooseTyping(discard: Bool = false) {
        if discard || holding {
            typing.cancelVoice()
        } else if recording {
            typing.endVoice()
        } else if !message.isEmpty {
            dismiss?()
        }
        startTyping()
    }

    private func reset() { began = nil; holding = false }
}
