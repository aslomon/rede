import AppKit
import SwiftUI

// MARK: - Reduce-Motion-aware animation (DESIGN.md D2 renewal)
//
// Every non-essential animation in Features/Views/App goes through these helpers so Reduce Motion is
// honoured in one place. The live waveform meter is essential feedback and stays exempt.

private struct RedeAnimationModifier<Value: Equatable>: ViewModifier {
  let animation: Animation?
  let value: Value
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content.animation(reduceMotion ? nil : animation, value: value)
  }
}

private struct RedeTransitionModifier: ViewModifier {
  let transition: AnyTransition
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content.transition(reduceMotion ? .identity : transition)
  }
}

extension View {
  /// `.animation(_:value:)` that is skipped while Reduce Motion is on.
  func redeAnimation<Value: Equatable>(_ animation: Animation?, value: Value) -> some View {
    modifier(RedeAnimationModifier(animation: animation, value: value))
  }

  /// `.transition(_:)` that degrades to no transition while Reduce Motion is on.
  func redeTransition(_ transition: AnyTransition) -> some View {
    modifier(RedeTransitionModifier(transition: transition))
  }
}

/// `withAnimation` that changes state immediately while Reduce Motion is on. Reads the system flag
/// directly because action closures have no SwiftUI environment.
func withRedeAnimation<Result>(
  _ animation: Animation? = .default, _ body: () throws -> Result
) rethrows -> Result {
  let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  return try withAnimation(reduce ? nil : animation, body)
}
