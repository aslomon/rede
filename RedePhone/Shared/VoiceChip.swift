import SwiftUI

/// The tile and the finish control reserve space. One waveform stays mounted above
/// both, even when SwiftUI briefly draws both layouts during the transition.
struct VoiceChipAnchor: View {
    let expansion: CGFloat
    var docked = false

    var body: some View {
        Color.clear
            .frame(width: docked ? 46 : 68 + 12 * expansion, height: docked ? 28 : 34 + 6 * expansion)
            .anchorPreference(key: VoiceAnchors.self, value: .bounds) { anchor in
                docked ? VoiceAnchors(finish: anchor) : VoiceAnchors(tile: anchor)
            }
            .accessibilityHidden(true)
    }
}

private struct VoiceAnchors: PreferenceKey {
    var tile: Anchor<CGRect>?
    var finish: Anchor<CGRect>?
    static var defaultValue: Self { Self() }

    static func reduce(value: inout Self, nextValue: () -> Self) {
        let next = nextValue()
        value.tile = next.tile ?? value.tile
        value.finish = next.finish ?? value.finish
    }
}

struct VoiceChipLayer: ViewModifier {
    let speech: any SpeechSource
    let typing: TypingSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(VoiceAnchors.self) { anchors in
            GeometryReader { proxy in
                let docked = anchors.finish != nil && !typing.speechHeld
                let anchor = docked ? anchors.finish : anchors.tile
                let rect = anchor.map { proxy[$0] } ?? .zero
                let display = speech.display
                if display != nil || typing.speechHeld {
                    VoiceTrace(level: display?.level ?? 0, docked: docked)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .opacity(anchor == nil || typing.showingModes ? 0 : 1)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.19), value: docked)
                        .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A short history of real amplitudes. Keep quiet speech visible while letting silence
/// settle to a row of dots. Horizontal geometry never depends on loudness.
private struct VoiceTrace: View {
    let level: CGFloat
    let docked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var samples = Array(repeating: CGFloat.zero, count: 11)
    @State private var latest: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let width = max(0, proxy.size.width - (docked ? 2 : 20))
            let height = max(0, proxy.size.height - (docked ? 2 : 10))
            let pitch = width / CGFloat(samples.count)
            let stroke = min(3.6, pitch * 0.62)
            ZStack {
                Capsule().fill(Ink.dark)
                ForEach(samples.indices, id: \.self) { index in
                    let intensity = amplitude(index)
                    Capsule()
                        .fill(Ink.lime.opacity(0.55 + min(0.45, intensity)))
                        .frame(width: stroke, height: stroke + max(0, height - stroke) * intensity)
                        .offset(x: CGFloat(index - 5) * pitch)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.105), value: samples)
        .onChange(of: level, initial: true) { _, value in
            let live = max(0, min(1, value))
            latest = live > 0.03 ? pow(live, 0.68) : 0
        }
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(65)) } catch { return }
                if latest > 0 || samples.contains(where: { $0 > 0 }) {
                    samples = [latest] + samples.dropLast()
                }
            }
        }
    }

    private func amplitude(_ index: Int) -> CGFloat {
        let offset = index - 5
        let distance = abs(offset)
        let sampleIndex = 2 * distance - (offset < 0 ? 1 : 0)
        let sample = reduceMotion ? (latest * 4).rounded() / 4 : samples[sampleIndex]
        return sample * (1 - 0.66 * pow(CGFloat(distance) / 5, 1.65))
    }
}
