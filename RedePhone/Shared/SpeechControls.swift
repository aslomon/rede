import SwiftUI

/// Bottom control strip of the live speech view: 64 pt tall, 298–520 pt wide.
/// Holding: the ink microphone rides a rail between lock (left) and cancel (right).
/// Locked: the mode stays on the left, finish with timer and cancel sit on the right.
/// The parent owns gestures and haptics; this view only renders the session state.
struct SpeechControls: View {
    let state: SpeechDisplay
    let typing: TypingSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if typing.speechLocked {
                LockedControls(state: state, typing: typing)
                    .transition(.opacity)
            } else if typing.speechHeld && typing.choosingInput {
                Label("loslassen für freihändig", systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.violet)
            } else if typing.speechHeld {
                HoldRail(state: state, typing: typing)
                    .transition(.opacity)
            } else if state.phase == .finishing {
                MicPuck(phase: .finishing, level: 0, direction: 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("diktat wird verarbeitet")
                    .transition(.opacity)
            } else {
                // Never a dead end: anything unlocked and unheld still offers finish and cancel.
                LockedControls(state: state, typing: typing)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
        .padding(.horizontal, 14)
        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: typing.speechLocked)
        .animation(reduceMotion ? nil : .smooth(duration: 0.16), value: typing.speechHeld)
    }
}

// MARK: - Holding

private enum Rail {
    static let pocket: CGFloat = 46
    static let puck: CGFloat = 52
    static let dockGap: CGFloat = 4
    /// Before the threshold the puck follows the finger up to this share of its reach,
    /// then snaps the rest of the way when `speechDirection` reports the crossing.
    static let follow: CGFloat = 0.82
}

private struct HoldRail: View {
    let state: SpeechDisplay
    let typing: TypingSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let half = proxy.size.width / 2
            let reach = max(0, half - Rail.pocket - Rail.puck / 2 - Rail.dockGap)
            let travel = min(max(typing.speechTravel, -1), 1)
            let direction = typing.speechDirection
            let offset = direction != 0 ? CGFloat(direction) * reach : travel * reach * Rail.follow
            ZStack {
                RailTrack(offset: offset, direction: direction, half: half, travel: travel)
                HStack(spacing: 0) {
                    Pocket(kind: .lock, progress: max(0, -travel), engaged: direction == -1)
                    Spacer(minLength: 0)
                    Pocket(kind: .cancel, progress: max(0, travel), engaged: direction == 1)
                }
                MicPuck(phase: state.phase, level: state.level, direction: direction)
                    .offset(x: offset)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.16, extraBounce: 0.12), value: typing.speechDirection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.phase == .starting ? "mikrofon startet" : "aufnahme läuft")
        .accessibilityValue(releaseHint)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var releaseHint: String {
        switch typing.speechDirection {
        case -1: "loslassen sperrt die aufnahme"
        case 1: "loslassen verwirft das diktat"
        default: "loslassen beendet das diktat. nach links sperren, nach rechts verwerfen"
        }
    }
}

private struct RailTrack: View {
    let offset: CGFloat
    let direction: Int
    let half: CGFloat
    let travel: CGFloat

    var body: some View {
        let accent = offset < 0 ? Ink.violet : Color.red
        let gapCenter = Rail.puck / 2 + (half - Rail.pocket - Rail.puck / 2) / 2
        let hint = max(0, 1 - abs(travel) * 3)
        ZStack {
            Capsule().fill(Color.primary.opacity(0.07))
                .frame(width: max(0, half * 2 - Rail.pocket * 2), height: 4)
            Capsule().fill(accent.opacity(direction == 0 ? 0.45 : 0.9))
                .frame(width: abs(offset), height: 4)
                .offset(x: offset / 2)
            Image(systemName: "chevron.compact.left").offset(x: -gapCenter).opacity(hint)
            Image(systemName: "chevron.compact.right").offset(x: gapCenter).opacity(hint)
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    }
}

private struct Pocket: View {
    enum Kind { case lock, cancel }
    let kind: Kind
    let progress: CGFloat
    let engaged: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let accent = kind == .lock ? Ink.violet : Color.red
        Image(systemName: kind == .cancel ? "xmark" : engaged ? "lock.fill" : "lock.open")
            .font(.system(size: 19, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(engaged ? Color.white : accent)
            .frame(width: Rail.pocket, height: Rail.pocket)
            .background(engaged ? accent : accent.opacity(0.10 + 0.10 * progress), in: Circle())
            .overlay {
                Circle().trim(from: 0, to: min(progress, 1))
                    .stroke(accent.opacity(0.6), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .scaleEffect(x: kind == .lock ? -1 : 1)
                    .opacity(engaged ? 0 : 1)
            }
            .scaleEffect(engaged && !reduceMotion ? 1.1 : 1)
            .accessibilityHidden(true)
    }
}

/// The ink and lime microphone. Speech level breathes in a soft lime halo — never a bar.
private struct MicPuck: View {
    let phase: SpeechDisplay.Phase
    let level: CGFloat
    let direction: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let live = phase == .listening ? min(max(level, 0), 1) : 0
        ZStack {
            Circle().fill(Ink.lime.opacity(colorScheme == .dark ? 0.16 : 0.26))
                .scaleEffect(reduceMotion ? 1 : 1 + live * 0.16)
                .opacity(reduceMotion ? live : 1)
            Circle().fill(Ink.dark)
            Circle().strokeBorder(Ink.lime.opacity(0.22 + live * 0.5), lineWidth: 1.5)
            glyph
        }
        .frame(width: Rail.puck, height: Rail.puck)
        .scaleEffect(direction != 0 && !reduceMotion ? 0.92 : 1)
        .animation(reduceMotion ? nil : .smooth(duration: 0.14), value: live)
    }

    @ViewBuilder private var glyph: some View {
        if phase == .finishing {
            ProgressView().tint(Ink.lime)
        } else {
            Image(systemName: direction == -1 ? "lock.fill" : direction == 1 ? "xmark" : "mic.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Ink.lime)
                .opacity(phase == .starting ? 0.55 : 1)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: phase == .starting && !reduceMotion)
        }
    }
}

// MARK: - Locked

private struct LockedControls: View {
    let state: SpeechDisplay
    let typing: TypingSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            ModeControl(typing: typing, compact: true)
                .disabled(state.phase != .listening)
            Spacer(minLength: 4)
            finish
            Button(action: typing.cancelVoice) {
                Image(systemName: "xmark")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.red)
                    .frame(width: 46, height: 46)
                    .background(Color.red.opacity(0.10), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(state.phase == .finishing)
            .accessibilityLabel("diktat abbrechen")
        }
    }

    private var finish: some View {
        let live = state.phase == .listening ? min(max(state.level, 0), 1) : 0
        return Button(action: typing.endVoice) {
            HStack(spacing: 8) {
                if state.phase == .listening {
                    VoiceSignal(level: live, color: Ink.lime)
                        .frame(width: 42, height: 26)
                        .accessibilityHidden(true)
                    Image(systemName: "checkmark").font(.headline)
                    if let since = state.since {
                        Text(since, style: .timer).monospacedDigit().fixedSize()
                    }
                } else {
                    ProgressView().tint(Ink.lime)
                    Text(state.phase == .starting ? "startet" : "verarbeitet").fixedSize()
                }
            }
            .font(.system(.body, design: .rounded).weight(.semibold))
            .foregroundStyle(Ink.lime)
            .padding(.horizontal, 13)
            .frame(minWidth: 104, minHeight: 50)
            .background(Ink.dark, in: Capsule())
            .overlay { Capsule().strokeBorder(Ink.lime.opacity(0.22 + live * 0.5), lineWidth: 1.5) }
            .animation(reduceMotion ? nil : .smooth(duration: 0.14), value: live)
        }
        .buttonStyle(.plain)
        .disabled(state.phase != .listening)
        .accessibilityLabel(finishLabel)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var finishLabel: String {
        switch state.phase {
        case .starting: "mikrofon startet"
        case .listening: "diktat abschließen"
        case .finishing: "diktat wird verarbeitet"
        }
    }
}
