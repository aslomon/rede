import SwiftUI

/// The typing / dictation chooser as content of `InputChoice`'s `GlassEffectContainer`,
/// replacing its two-tile `HStack`. Purely visual: the parent owns the gesture, haptics,
/// timing and speech lifecycle and drives this view through `TypingSession`.
///
/// At rest both tiles look exactly like the original pair. While the microphone is held,
/// the violet tile follows the finger to the left and grows over the keyboard tile, which
/// recoils, shrinks toward the leading edge and disappears before the lock threshold. At
/// the threshold (and while locked) the violet glass spans the whole chooser. An ink chip
/// with a live `VoiceSignal` replaces the label for every hold, including a quick one.
/// Accessibility lives on two fixed slots, so VoiceOver frames never move with the glass.
struct MovingChoices: View {
  let typing: TypingSession
  let gutter: CGFloat
  let level: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(typing: TypingSession, gutter: CGFloat, level: CGFloat) {
    self.typing = typing
    self.gutter = gutter
    self.level = level
  }

  var body: some View {
    GeometryReader { proxy in
      let stage = ChoiceStage(typing: typing, size: proxy.size, gutter: gutter, still: reduceMotion)
      ZStack(alignment: .topLeading) {
        keyboard(stage)
        VoiceTile(stage: stage, pressed: typing.pressedChoice == true, level: level)
          .frame(width: stage.microphone.width, height: stage.microphone.height)
          .offset(x: stage.microphone.minX, y: stage.microphone.minY)
          .accessibilityHidden(true)
        slots(stage)
      }
      .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
    }
    // Press, lock and cancel springs sit closer to the content, so they win over the
    // finger-following spring when both change in one transaction.
    .animation(settle, value: typing.pressedChoice)
    .animation(settle, value: typing.speechHeld)
    .animation(settle, value: typing.speechDirection)
    .animation(settle, value: typing.speechLocked)
    .animation(follow, value: typing.speechTravel)
    .animation(follow, value: typing.choiceTravel)
  }

  private func keyboard(_ stage: ChoiceStage) -> some View {
    ChoiceSurface(pressed: typing.pressedChoice == false, engaged: stage.engaged, scale: stage.keyboardScale)
    .frame(width: stage.tile * stage.keyboardScale, height: stage.height * stage.keyboardScale)
    .offset(y: stage.height * (1 - stage.keyboardScale) / 2)
    .opacity(stage.keyboardOpacity)
    .accessibilityHidden(true)
  }

  /// Fixed hit frames for VoiceOver with the original labels, hint and actions.
  private func slots(_ stage: ChoiceStage) -> some View {
    HStack(spacing: gutter) {
      Color.clear
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("tastatur")
        .accessibilityAddTraits(.isButton)
        .accessibilityHidden(stage.keyboardOpacity == 0)
        .accessibilityAction { typing.choosingInput = false }
      Color.clear
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("mikrofon")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("halten zum sprechen. links freihändig, rechts abbrechen.")
        .accessibilityAction { typing.hintToHold() }
        .accessibilityAction(named: "freihändig diktieren") { typing.accessibleLock() }
    }
    .allowsHitTesting(false)
  }

  private var follow: Animation? {
    reduceMotion ? nil : .interactiveSpring(duration: 0.14, extraBounce: 0.12)
  }

  private var settle: Animation? {
    reduceMotion ? nil : .spring(duration: 0.18, bounce: 0.3)
  }
}

/// Where each glass sits for the current session state. Pure geometry in the view's bounds.
@MainActor private struct ChoiceStage {
  let tile: CGFloat
  let height: CGFloat
  let engaged: Bool
  let full: Bool
  var microphone: CGRect
  var keyboardScale: CGFloat = 1
  var keyboardOpacity: Double = 1
  var sink: CGFloat = 1
  var glyph = "mic.fill"

  init(typing: TypingSession, size: CGSize, gutter: CGFloat, still: Bool) {
    tile = max(1, (size.width - gutter) / 2)
    height = size.height
    // Ignore any previous lock as soon as the speech session ends.
    let locked = typing.speechLocked && typing.voiceActive
    engaged = typing.speechHeld || locked || typing.pressedChoice == true
    full = locked || (typing.speechHeld && typing.speechDirection == -1)
    let progress = full ? 1 : engaged ? min(max(-typing.speechTravel, 0), 1) : 0
    let rest = CGRect(
      x: tile + gutter, y: 0, width: max(0, size.width - tile - gutter), height: size.height)
    if full {
      glyph = "lock.fill"
    } else if typing.speechHeld && typing.speechDirection == 1 {
      glyph = "xmark"
    }
    guard !still else {
      microphone = full ? CGRect(origin: .zero, size: size) : rest
      keyboardOpacity = full ? 0 : 1
      return
    }
    if engaged {
      microphone = Self.moving(
        size: size, rest: rest, progress: progress,
        finger: typing.choiceTravel, pressed: typing.pressedChoice == true)
      let slot = max(0, microphone.minX - gutter)
      keyboardScale = max(0.01, min(1, slot / tile))
      keyboardOpacity = Double(min(max((keyboardScale - 0.12) / 0.3, 0), 1))
    } else {
      microphone = Self.recoiled(rest, typing: typing)
    }
    sink = typing.pressedChoice == true ? 0.94 : 1
  }

  /// The held tile. Its leading edge runs ahead with lock progress and consumes the
  /// keyboard; its trailing edge follows the finger, so the whole tile visibly moves.
  /// Toward cancel it is squeezed against the trailing edge instead.
  private static func moving(
    size: CGSize, rest: CGRect, progress: CGFloat,
    finger: CGFloat, pressed: Bool
  ) -> CGRect {
    if progress >= 1 { return CGRect(origin: .zero, size: size) }
    let away = soft(max(0, finger), limit: 22)
    let toward = min(max(0, -finger), rest.width * 0.45) * (1 - 0.62 * progress)
    let bulge: CGFloat = pressed ? 2 : 0  // the original press flattens toward the peer
    let left = rest.minX * (1 - progress) + away - bulge
    let right = max(left + 44, size.width - toward - (pressed ? 4 : 0))
    let top = (pressed ? 10 : 3) + away * 0.3
    let bottom = (pressed ? 3 : 1.5) + away * 0.3
    return CGRect(x: left, y: top, width: right - left, height: max(0, size.height - top - bottom))
  }

  /// While the typing side is pressed, the microphone's inner edge recoils as before.
  private static func recoiled(_ rest: CGRect, typing: TypingSession) -> CGRect {
    guard typing.pressedChoice == false else { return rest }
    let push = soft(max(0, typing.choiceTravel), limit: 18)
    let inner = 7 + push * 0.8
    let edge = 1.5 + push * 0.08
    return CGRect(
      x: rest.minX + inner, y: edge, width: max(0, rest.width - inner),
      height: max(0, rest.height - edge * 2))
  }

  /// Rubber band: follows the finger at first, then gives less and less.
  static func soft(_ value: CGFloat, limit: CGFloat) -> CGFloat {
    limit * value / (value + limit)
  }
}

/// The microphone glass keeps the original resting geometry.
private struct VoiceTile: View {
  let stage: ChoiceStage
  let pressed: Bool
  let level: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 10) {
      Image(systemName: stage.glyph)
        .font(.system(size: 43, weight: .medium))
        .contentTransition(.symbolEffect(.replace))
        .frame(height: 50)
      Text("mikrofon").font(.system(size: 19, weight: .semibold, design: .rounded))
        .lineLimit(1).minimumScaleFactor(0.8)
        .opacity(stage.engaged ? 0 : 1)
        .overlay {
          if stage.engaged {
            SignalChip(level: level)
              .transition(reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity))
          }
        }
    }
    .padding(.horizontal, 8)
    .scaleEffect(stage.sink)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .foregroundStyle(.white)
    .glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: 32))
  }

  private var tint: Color {
    pressed ? Color(uiColor: KeyPalette.violetPressed) : Ink.violet
  }
}

/// Ink and lime mark live recording, so the signal sits on a small ink chip inside the
/// violet glass: the same 42 × 26 signal the locked finish control shows. The rim is the
/// compact lime halo and brightens with the current magnitude.
private struct SignalChip: View {
  let level: CGFloat

  var body: some View {
    let live = min(max(level, 0), 1)
    VoiceSignal(level: level, color: Ink.lime)
      .frame(width: 42, height: 26)
      .padding(.horizontal, 11)
      .padding(.vertical, 4)
      .background(Ink.dark, in: Capsule())
      .overlay { Capsule().strokeBorder(Ink.lime.opacity(0.22 + live * 0.5), lineWidth: 1.5) }
      .fixedSize()
  }
}

/// A compact live voice signal: five rounded bars that only grow vertically, never a
/// horizontal meter. The centre bar shows the newest sample, older samples step outward
/// alternately, so speech ripples from the middle. Sized by its frame (e.g. 42 × 26).
/// Samples advance on a ~12 Hz clock that runs only while the view is on screen and stops
/// mutating once everything is silent; silence rests as dimmed dots.
/// Reduce Motion: no interpolation and no ripple, the bars show the current magnitude in
/// four steps.
struct VoiceSignal: View {
  let level: CGFloat
  let color: Color
  @State private var latest: CGFloat = 0
  @State private var samples: [CGFloat] = Array(repeating: 0, count: 5)
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private static let order = [3, 1, 0, 2, 4]
  private static let weight: [CGFloat] = [0.62, 0.84, 1, 0.84, 0.62]

  init(level: CGFloat, color: Color) {
    self.level = level
    self.color = color
  }

  var body: some View {
    GeometryReader { proxy in
      let bar = max(2, min(proxy.size.height, proxy.size.width / 8))
      HStack(spacing: max(1, (proxy.size.width - bar * 5) / 4)) {
        ForEach(0..<5, id: \.self) { slot in
          let value = shown(slot)
          Capsule()
            .fill(color.opacity(0.5 + 0.5 * Double(min(1, value * 2.5))))
            .frame(width: bar, height: bar + max(0, proxy.size.height - bar) * value)
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.11), value: samples)
    .onChange(of: level, initial: true) { _, next in latest = Self.shaped(next) }
    .task { await tick() }
    .accessibilityHidden(true)
  }

  private func shown(_ slot: Int) -> CGFloat {
    let sample = reduceMotion ? (latest * 4).rounded() / 4 : samples[Self.order[slot]]
    return sample * Self.weight[slot]
  }

  private func tick() async {
    while !Task.isCancelled {
      try? await Task.sleep(for: .milliseconds(80))
      let next = latest
      guard !reduceMotion, next > 0 || samples.contains(where: { $0 > 0 }) else { continue }
      samples = [next] + samples.prefix(4)
    }
  }

  /// Noise floor, then a gentle curve so quiet speech still moves the bars.
  private static func shaped(_ level: CGFloat) -> CGFloat {
    let clamped = min(max(level, 0), 1)
    return clamped < 0.03 ? 0 : pow(clamped, 0.7)
  }
}
