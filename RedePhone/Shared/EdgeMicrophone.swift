import SwiftUI

extension TypingSession {
    func handleEdge(_ action: KeyAction) -> Bool {
        switch action {
        case .edgePull(let movement): trackEdge(movement)
        case .edgeRelease(let locked): releaseEdge(locked: locked)
        default: return false
        }
        return true
    }

    private func trackEdge(_ movement: EdgeMovement) {
        guard movement.downward ? options.topPull : options.sidePull else {
            releaseEdge(locked: false)
            return
        }
        let opening = movement.started && !edgeMovement.started
        edgeMovement = movement
        if opening {
            lookback.pendingRelease = lookback.enabled || LookbackPermission.current != nil
            if !lookback.pendingRelease { beginHold() }
        }
        if movement.started && speechHeld {
            speechDirection = movement.ready ? -1 : 0
            speechTravel = -movement.progress
        }
    }

    func releaseEdge(locked: Bool) {
        let claimed = edgeMovement.claimed
        let captured = edgeMovement.started && speechHeld
        edgeMovement = .resting
        if lookback.pendingRelease {
            lookback.pendingRelease = false
            guard locked, lookback.visible else { return lookback.discard() }
            lookback.releasing = true
            defer { lookback.releasing = false }
            accessibleLock()
            return
        }
        if claimed && !locked && lookback.enabled { lookback.discard() }
        guard captured else { return }
        if locked {
            lockSpeech()
        } else {
            clearHold()
            cancelVoice()
        }
    }
}

/// UIKit tracks both the handle and the adjacent keys in one stationary coordinate space.
struct EdgeMicrophone<Keys: View>: View {
    let typing: TypingSession
    let split: Bool
    let freeSide: CGFloat
    @ViewBuilder let keys: (CGFloat, CGFloat) -> Keys
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = typing.edgeMovement.downward ? EdgeMovement.resting : typing.edgeMovement
        let moving = typing.edgeMovement.claimed
        GeometryReader { proxy in
            let width = proxy.size.width
            let span = split ? width * (1 - KeyMetrics.splitGapFraction) / 2 : width
            let strip = typing.options.sidePull ? MicrophoneStrip.width(for: width) : 0
            let margin = strip > 0 ? max(0, freeSide) + typing.trailingClearance : 0
            let extent = min(span, strip + (reduceMotion ? 0 : state.travel))
            ZStack(alignment: .trailing) {
                keys(strip, margin)
                    .padding(.trailing, -margin)
                    .padding(.leading, split ? strip : 0)
                    .opacity(reduceMotion ? 1 : 1 - state.progress * 0.52)
                    .accessibilityHidden(moving)
                if strip > 0 {
                    MicrophoneStrip(progress: state.progress, ready: state.ready, recording: state.started)
                        .frame(width: extent)
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("mikrofon")
                        .accessibilityHint("freihändig diktieren")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { typing.accessibleLock() }
                }
            }
            .animation(reduceMotion || state != .resting ? nil : .smooth(duration: 0.22), value: state)
        }
        .sensoryFeedback(.selection, trigger: moving) { _, next in
            typing.options.feedback && next && !typing.edgeMovement.started
        }
        .onDisappear { typing.releaseEdge(locked: false) }
    }
}

struct MicrophoneStrip: View {
    var progress: CGFloat = 0
    var ready = false
    var recording = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func width(for width: CGFloat) -> CGFloat { min(36, max(28, width * 0.072)) }

    private var symbol: String {
        if ready { return "lock.fill" }
        if recording { return "xmark" }
        return progress > 0.55 ? "lock.open" : "mic.fill"
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let emphasis = reduceMotion ? 0 : min(1, progress * 2.5)
            let diameter = 13 + 10 * emphasis
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: diameter, weight: .semibold))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                if !recording {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                }
            }
            .frame(width: width, height: proxy.size.height)
            .overlay(alignment: .bottom) {
                if recording && width >= 94 {
                    VoiceChipAnchor(expansion: progress)
                        .padding(.bottom, 12)
                }
            }
        }
        .foregroundStyle(.white)
        .glassEffect(.regular.tint(ready ? Color(uiColor: KeyPalette.violetPressed) : Ink.violet),
                     in: .rect(cornerRadius: reduceMotion ? 9 : 9 + 12 * progress))
        .padding(.vertical, 4)
        .padding(.trailing, 3)
    }
}
