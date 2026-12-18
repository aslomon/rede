import SwiftUI

struct RedeBackground: View {
    var body: some View {
        Color(uiColor: .systemGroupedBackground)
            .ignoresSafeArea().allowsHitTesting(false)
    }
}

extension View {
    func redeSheet() -> some View {
        scrollContentBackground(.hidden)
            .background { RedeBackground() }
    }
}

extension Ink {
    static let keyboard = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.115, alpha: 1) : UIColor(white: 0.946, alpha: 1)
    })
}
