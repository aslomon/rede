import SwiftUI

/// The typing / dictation chooser as content of `InputChoice`'s `GlassEffectContainer`.
/// Purely visual: the parent owns the gesture, haptics, timing and speech lifecycle and
/// drives this view through `TypingSession`.
///
/// The two real glass surfaces mirror each other. Holding the microphone and sliding left
/// grows the violet glass over the keyboard, which shrinks toward the leading edge and
/// disappears. Sliding the keyboard right (`typing.keyExpansion`, also while it retreats from
/// the open key field) grows the keyboard glass over the microphone, which shrinks toward the
/// trailing edge and disappears. Every dimension is continuous in its progress, so both sides
/// can be pulled back until release and nothing jumps at the thresholds. At progress 1 the
/// winning glass fills the whole field. Accessibility lives on two fixed slots, so VoiceOver
/// frames never move with the glass.
struct MovingChoices: View {
  let typing: TypingSession
  let gutter: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var wave = 0

  var body: some View {
    let drive = ChoiceDrive(typing)
    GeometryReader { proxy in
      let stage = ChoiceStage(
        drive: drive, size: proxy.size, gutter: gutter, still: reduceMotion, wave: wave)
      ZStack(alignment: .topLeading) {
        keyboard(stage)
        microphone(stage)
        slots(stage)
      }
      .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
    }
    .animation(reduceMotion ? nil : drive.animation, value: drive)
    .choiceWave($wave)
  }

  private func keyboard(_ stage: ChoiceStage) -> some View {
    let tile = stage.keyboard
    return ChoiceSurface(
      symbol: "keyboard", symbolSize: 39, foreground: .primary,
      tint: stage.keyboardPressed ? Color.primary.opacity(0.13) : nil,
      scale: tile.scale, sink: tile.sink, cue: stage.keyboardCue
    ) {
      ChoiceTitle("tastatur")
    }
    .frame(width: tile.rect.width, height: tile.rect.height)
    .offset(x: tile.rect.minX, y: tile.rect.minY)
    .opacity(tile.opacity)
    .allowsHitTesting(tile.opacity > 0)
    .accessibilityHidden(true)
  }

  private func microphone(_ stage: ChoiceStage) -> some View {
    let tile = stage.microphone
    return VoiceTile(stage: stage)
      .frame(width: tile.rect.width, height: tile.rect.height)
      .offset(x: tile.rect.minX, y: tile.rect.minY)
      .opacity(tile.opacity)
      .allowsHitTesting(tile.opacity > 0)
      .accessibilityHidden(true)
  }

  /// Fixed hit frames for VoiceOver with the original labels, hint and actions. A slot
  /// leaves the accessibility tree only while its glass is gone.
  private func slots(_ stage: ChoiceStage) -> some View {
    HStack(spacing: gutter) {
      Color.clear
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("tastatur")
        .accessibilityHint(
          "nach rechts ziehen zum tippen. doppeltippen öffnet die tastatur ebenfalls."
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityHidden(stage.keyboard.opacity == 0)
        .accessibilityAction { typing.choosingInput = false }
      Color.clear
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("mikrofon")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(
          "halten zum sprechen. dabei nach links ziehen für freihändig, nach rechts zum abbrechen."
        )
        .accessibilityHidden(stage.microphone.opacity == 0)
        .accessibilityAction { typing.hintToHold() }
        .accessibilityAction(named: "freihändig diktieren") { typing.accessibleLock() }
    }
    .allowsHitTesting(false)
  }
}

/// A snapshot of everything the session feeds the chooser. It is the single value the
/// animation watches, so the spring is chosen once per change instead of per property.
private struct ChoiceDrive: Equatable {
  var pressed: Bool?
  var held: Bool
  var direction: Int
  var locked: Bool
  var speechTravel: CGFloat
  var finger: CGFloat
  var expansion: CGFloat

  @MainActor init(_ typing: TypingSession) {
    pressed = typing.pressedChoice
    held = typing.speechHeld
    direction = typing.speechDirection
    // Ignore any previous lock as soon as the speech session ends.
    locked = typing.speechLocked && typing.voiceActive
    speechTravel = typing.speechTravel
    finger = typing.choiceTravel
    expansion = typing.keyExpansion
  }

  /// A finger (or the retreat gesture) is steering the glass: follow it closely. Press
  /// release, cancel and lock settle with a softer spring on the final values.
  var animation: Animation {
    let steering = pressed != nil || (expansion > 0 && expansion < 1)
    return steering
      ? .interactiveSpring(duration: 0.16, extraBounce: 0.06)
      : .spring(duration: 0.19, bounce: 0.16)
  }
}

/// The microphone glass: violet, with the lock / cancel symbol and the live voice chip.
private struct VoiceTile: View {
  let stage: ChoiceStage
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ChoiceSurface(
      symbol: stage.glyph, symbolSize: 43, foreground: .white, tint: tint,
      scale: stage.microphone.scale, sink: stage.microphone.sink, cue: stage.microphoneCue
    ) {
      // The label keeps its place in layout, so the symbol never moves. While engaged the
      // chip replaces it as an overlay; at rest only the label shows, as before.
      ChoiceTitle("mikrofon")
        .opacity(stage.voiceEngaged ? 0 : 1)
        .overlay {
          if stage.voiceEngaged {
            VoiceChipAnchor(expansion: stage.voiceProgress)
              .allowsHitTesting(false)
              .accessibilityHidden(true)
              .transition(reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity))
          }
        }
    }
  }

  private var tint: Color {
    stage.microphonePressed ? Color(uiColor: KeyPalette.violetPressed) : Ink.violet
  }
}

/// Where each glass sits for the current session state. Pure geometry in the view's bounds.
/// All offsets are multiplied by `1 - progress` of the side that grows, so the growing glass
/// reaches the full field exactly at progress 1 and no value jumps on the way.
private struct ChoiceStage {
  let voiceEngaged: Bool
  let voiceProgress: CGFloat
  let keyboardPressed: Bool
  let microphonePressed: Bool
  let glyph: String
  let keyboard: ChoiceTile
  let microphone: ChoiceTile
  let keyboardCue: ChoiceCue
  let microphoneCue: ChoiceCue

  init(drive: ChoiceDrive, size: CGSize, gutter: CGFloat, still: Bool, wave: Int) {
    let metrics = ChoiceMetrics(size: size, gutter: gutter)
    let engaged = drive.held || drive.locked || drive.pressed == true
    let voiceFull = drive.locked || (drive.held && drive.direction == -1)
    let keyProgress = engaged ? 0 : Self.clamp(drive.expansion)
    let voice = drive.locked ? 1 : engaged ? Self.clamp(-drive.speechTravel) : 0
    voiceEngaged = engaged
    voiceProgress = still ? (voiceFull ? 1 : 0) : voice
    // Tint always follows the press, also with Reduce Motion.
    keyboardPressed = drive.pressed == false
    microphonePressed = drive.pressed == true
    glyph = Self.glyph(drive)
    keyboardCue = .keyboard(
      pressed: drive.pressed == false, engaged: engaged, progress: keyProgress,
      fits: metrics.cueFits, wave: wave)
    microphoneCue = .microphone(
      held: engaged, direction: drive.direction, progress: voice,
      fits: metrics.cueFits && !drive.locked, wave: wave)
    let tiles =
      still
      ? Self.still(metrics, voiceFull: voiceFull, keyboardFull: keyProgress >= 1)
      : engaged
        ? Self.voiceDriven(metrics, drive, progress: voice)
        : Self.keyDriven(metrics, drive, progress: keyProgress)
    keyboard = tiles.keyboard
    microphone = tiles.microphone
  }

  /// The lock and cancel symbols show only while the finger is still down.
  private static func glyph(_ drive: ChoiceDrive) -> String {
    guard drive.held else { return "mic.fill" }
    switch drive.direction {
    case -1: return "lock.fill"
    case 1: return "xmark"
    default: return "mic.fill"
    }
  }

  /// Reduce Motion: no travelling glass. A tile either rests or takes the whole field.
  private static func still(
    _ metrics: ChoiceMetrics, voiceFull: Bool, keyboardFull: Bool
  ) -> (keyboard: ChoiceTile, microphone: ChoiceTile) {
    var keyboard = ChoiceTile(rect: metrics.keyboardRest)
    var microphone = ChoiceTile(rect: metrics.microphoneRest)
    if voiceFull {
      microphone.rect = metrics.whole
      keyboard.opacity = 0
    } else if keyboardFull {
      keyboard.rect = metrics.whole
      microphone.opacity = 0
    }
    return (keyboard, microphone)
  }

  /// The held microphone. Its leading edge runs ahead with `progress` and consumes the
  /// keyboard; its trailing edge follows the finger, so the whole tile visibly moves. Toward
  /// cancel it is squeezed against the trailing edge. The keyboard shrinks toward the leading
  /// edge and stays one gutter away.
  private static func voiceDriven(
    _ metrics: ChoiceMetrics, _ drive: ChoiceDrive, progress: CGFloat
  ) -> (keyboard: ChoiceTile, microphone: ChoiceTile) {
    let calm = 1 - progress
    let rest = metrics.microphoneRest
    let pressed = drive.pressed == true
    let away = soft(max(0, drive.finger), limit: 22) * calm
    let toward = min(max(0, -drive.finger), rest.width * 0.45) * calm
    let left = rest.minX * calm + away - (pressed ? 2 * calm : 0)
    let right = max(left + 44, metrics.size.width - toward - (pressed ? 4 * calm : 0))
    let top = (pressed ? 10 : 3) * calm + away * 0.3
    let bottom = (pressed ? 3 : 1.5) * calm + away * 0.3
    var microphone = ChoiceTile(
      rect: CGRect(
        x: left, y: top, width: right - left, height: max(0, metrics.size.height - top - bottom)))
    microphone.sink = pressed ? 0.94 : 1
    let slot = max(0, microphone.rect.minX - metrics.gutter)
    let scale = clamp(slot / metrics.tile, low: 0.01)
    let inset = 2 * scale
    var keyboard = ChoiceTile(
      rect: CGRect(
        x: 0, y: metrics.size.height * (1 - scale) / 2 + inset, width: slot,
        height: max(0, metrics.size.height * scale - inset * 2)))
    keyboard.scale = scale
    keyboard.opacity = fade(scale)
    return (keyboard, microphone)
  }

  /// The mirror image. The keyboard's trailing edge runs ahead with `progress` (the
  /// `keyExpansion`) and consumes the microphone; its leading edge follows the finger. The
  /// microphone recoils from the pressed keyboard, then shrinks toward the trailing edge.
  private static func keyDriven(
    _ metrics: ChoiceMetrics, _ drive: ChoiceDrive, progress: CGFloat
  ) -> (keyboard: ChoiceTile, microphone: ChoiceTile) {
    let calm = 1 - progress
    let pressed = drive.pressed == false
    let lead = metrics.tile + (metrics.size.width - metrics.tile) * progress
    let away = pressed ? soft(max(0, -drive.finger), limit: 22) * calm : 0
    let toward = pressed ? min(max(0, drive.finger), metrics.tile * 0.45) * calm : 0
    let inset = (pressed ? 6 : 0) * calm + away * 0.3
    let right = max(toward + 44, lead - away)
    var keyboard = ChoiceTile(
      rect: CGRect(
        x: toward, y: inset, width: right - toward,
        height: max(0, metrics.size.height - inset * 2)))
    keyboard.sink = pressed ? 0.94 : 1
    let scale = clamp(
      (metrics.size.width - lead - metrics.gutter) / metrics.microphoneRest.width, low: 0.01)
    let push = pressed ? soft(max(0, drive.finger), limit: 18) : 0
    let recoil = pressed ? (7 + push * 0.8) * calm : 0  // the peer's inner edge gives way
    let edge = pressed ? (1.5 + push * 0.08) * calm : 0
    let width = max(0, metrics.microphoneRest.width * scale - recoil)
    var microphone = ChoiceTile(
      rect: CGRect(
        x: metrics.size.width - width, y: metrics.size.height * (1 - scale) / 2 + edge,
        width: width, height: max(0, metrics.size.height * scale - edge * 2)))
    microphone.scale = scale
    microphone.opacity = fade(scale)
    return (keyboard, microphone)
  }

  /// Rubber band: follows the finger at first, then gives less and less.
  static func soft(_ value: CGFloat, limit: CGFloat) -> CGFloat {
    limit * value / (value + limit)
  }

  private static func clamp(_ value: CGFloat, low: CGFloat = 0) -> CGFloat {
    min(max(value, low), 1)
  }

  /// A squeezed tile loses its glass before it gets tiny.
  private static func fade(_ scale: CGFloat) -> Double {
    Double(clamp((scale - 0.12) / 0.3))
  }
}
