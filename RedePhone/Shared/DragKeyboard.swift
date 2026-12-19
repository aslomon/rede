import SwiftUI

struct DictationGrip: View {
    let split: Bool
    let engaged: Bool

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<(split ? 2 : 1), id: \.self) { _ in
                Capsule()
                    .fill(engaged ? Ink.violet : Color.secondary.opacity(0.52))
                    .frame(width: 36, height: 4)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Move the board as a unit. The input controller clips the lower edge and
/// the recognizer measures displacement in the stationary window.
struct DragKeyboard: ViewModifier {
    let typing: TypingSession
    let split: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let state = typing.edgeMovement
        let travel = state.downward ? state.travel : 0
        let progress = state.downward ? state.progress : 0
        let visibleHeight = reduceMotion ? (state.downward ? 44.0 : 0.0) : travel
        content
            .opacity(reduceMotion ? 1 : 1 - progress * 0.46)
            .offset(y: reduceMotion ? 0 : travel)
            .overlay(alignment: .top) {
                if visibleHeight > 0 {
                    DictationReveal(state: state, split: split, height: visibleHeight)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion || state.downward || typing.voiceActive ? nil : .smooth(duration: 0.19),
                       value: state.downward)
    }
}

private struct DictationReveal: View {
    let state: EdgeMovement
    let split: Bool
    let height: CGFloat

    private var symbol: String {
        if state.ready { return "lock.fill" }
        if state.started { return "xmark" }
        return state.progress > 0.6 ? "lock.open" : "mic.fill"
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.body.weight(.semibold))
                if state.ready {
                    VoiceChipAnchor(expansion: 0)
                } else {
                    Text(state.started ? "abbrechen" : "zum diktieren ziehen")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(.white)
            .frame(width: split ? proxy.size.width / 2 : proxy.size.width, height: height)
            .offset(x: split && !state.leadingHalf ? proxy.size.width / 2 : 0)
            .opacity(min(1, max(0, (height - 13) / 19)))
        }
        .frame(height: height)
        .background(Ink.violet, in: .rect(cornerRadius: min(20, height / 2)))
        .padding(.horizontal, 4)
    }
}
