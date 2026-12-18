import SwiftUI

/// The origin of a drag owns it until release, even across the centre of the board.
struct KeyboardSlide: Equatable {
    private(set) var moved = false
    private(set) var returning = false
    private(set) var ready = false
    private(set) var progress: CGFloat = 0

    var expansion: CGFloat { returning ? 1 - progress : progress }

    static func reach(_ width: CGFloat) -> CGFloat {
        min(146, max(88, width * 0.32))
    }

    mutating func update(_ translation: CGSize, width: CGFloat, closing: Bool) {
        let travel = closing ? -translation.width : translation.width
        let horizontal = abs(travel) >= abs(translation.height)
        if closing && !returning {
            guard horizontal, travel >= 12 else { return }
            returning = true
        }
        // Once a pull has begun, going back to the start must not count as a tap.
        if max(abs(travel), abs(translation.height)) > 16 { moved = true }
        let amount = max(0, travel) / Self.reach(width)
        ready = (horizontal || ready) && amount >= (ready ? 0.78 : 1)
        progress = ready ? 1 : min(1, horizontal ? amount : 0)
    }
}

/// Restrict the reverse gesture to the toolbar. No drag recognizer sits over the keys.
struct PullToChooser: ViewModifier {
    let typing: TypingSession
    let width: CGFloat
    @GestureState private var down = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .highPriorityGesture(pull)
            .onChange(of: down) { _, value in
                if !value && typing.keySlide.returning { typing.endChoice() }
            }
            .onDisappear {
                if typing.keySlide.returning { typing.endChoice() }
            }
            .accessibilityAction(named: "zur eingabeauswahl") {
                if !typing.voiceActive { typing.choosingInput = true }
            }
    }

    private var pull: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($down) { _, down, _ in down = true }
            .onChanged { value in
                guard !typing.voiceActive && !typing.speechHeld else { return }
                typing.keySlide.update(value.translation, width: width, closing: true)
            }
            .onEnded { value in
                defer { typing.endChoice() }
                guard !typing.voiceActive && !typing.speechHeld else { return }
                typing.keySlide.update(value.translation, width: width, closing: true)
                if typing.keySlide.ready { typing.choosingInput = true }
            }
    }
}
