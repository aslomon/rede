import SwiftUI

/// What the chooser tells one tile's arrow cue: where it points, whether it shows and how
/// far the finger has already pulled. Pure value, built by the stage from the session.
struct ChoiceCue: Equatable {
  /// 1 points right (keyboard), -1 points left (microphone).
  var direction: CGFloat
  var visible = true
  /// Nothing touches the tile: the idle sweep may play.
  var resting = true
  var pressed = false
  /// Pull progress 0...1. The arrows light up one after another and drift with it.
  var follow: CGFloat = 0
  /// Counts the sweeps; every change plays one.
  var wave = 0

  /// The keyboard opens to the right. Hidden while speech owns the field.
  static func keyboard(
    pressed: Bool, engaged: Bool, progress: CGFloat, fits: Bool, wave: Int
  ) -> ChoiceCue {
    ChoiceCue(
      direction: 1, visible: fits && !engaged && progress < 0.98,
      resting: !pressed && !engaged && progress == 0, pressed: pressed,
      follow: progress, wave: wave)
  }

  /// Sliding the held microphone left locks it. Past the lock or toward cancel the cue is
  /// spent and fades; the lock symbol and the footer take over.
  static func microphone(
    held: Bool, direction: Int, progress: CGFloat, fits: Bool, wave: Int
  ) -> ChoiceCue {
    ChoiceCue(
      direction: -1, visible: fits && (!held || direction == 0),
      resting: !held, pressed: held, follow: progress, wave: wave)
  }
}

/// Three chevrons under a tile caption: a calm running light in the direction of the pull.
/// They sit in the tile's scaled content, so press sink and squeeze carry them along.
/// With Reduce Motion they stay put at a fixed brightness.
struct ChoiceArrows: View {
  let cue: ChoiceCue
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  nonisolated private static let count = 3
  nonisolated private static let stagger = 0.09
  nonisolated private static let restLevel = 0.3
  nonisolated private static let pressedLevel = 0.5

  var body: some View {
    HStack(spacing: 3) {
      ForEach(0..<Self.count, id: \.self) { slot in
        // The light travels in pointing direction, so leftward arrows start on the right.
        arrow(order: cue.direction > 0 ? slot : Self.count - 1 - slot)
      }
    }
    .frame(height: 11)
    .offset(x: reduceMotion ? 0 : cue.direction * 10 * min(1, cue.follow))
    .opacity(cue.visible ? 1 : 0)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: cue.visible)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private func arrow(order: Int) -> some View {
    let glyph = Image(systemName: cue.direction > 0 ? "chevron.right" : "chevron.left")
      .font(.system(size: 10, weight: .bold))
    if reduceMotion {
      glyph.opacity(Self.restLevel + 0.1)
    } else {
      glyph.keyframeAnimator(initialValue: 0.0, trigger: cue.wave) { content, lit in
        content
          .opacity(Self.level(cue, order: order, lit: lit))
          .offset(x: cue.direction * 1.5 * lit)
      } keyframes: { _ in
        KeyframeTrack {
          LinearKeyframe(0, duration: max(0.001, Self.stagger * Double(order)))
          CubicKeyframe(1, duration: 0.14)
          CubicKeyframe(0, duration: 0.42)
        }
      }
    }
  }

  /// Idle sweep and pull progress share the brightness: whichever is higher wins.
  nonisolated private static func level(_ cue: ChoiceCue, order: Int, lit: Double) -> Double {
    let base = cue.pressed ? pressedLevel : restLevel
    let pulled = max(0, min(1, Double(cue.follow) * Double(count) - Double(order)))
    let sweep = cue.resting ? lit : 0
    return base + (0.95 - base) * max(sweep, pulled)
  }
}

/// Drives the idle sweep: twice shortly after the chooser appears, then every 8 seconds.
private struct ChoiceWaveClock: ViewModifier {
  @Binding var wave: Int
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content.task(id: reduceMotion) {
      guard !reduceMotion else { return }
      do {
        try await Task.sleep(for: .milliseconds(700))
        wave += 1
        try await Task.sleep(for: .milliseconds(1_100))
        wave += 1
        while true {
          try await Task.sleep(for: .seconds(8))
          wave += 1
        }
      } catch {
        return
      }
    }
  }
}

extension View {
  /// Counts up `wave` on the cue schedule. Each count plays one sweep.
  func choiceWave(_ wave: Binding<Int>) -> some View {
    modifier(ChoiceWaveClock(wave: wave))
  }
}
