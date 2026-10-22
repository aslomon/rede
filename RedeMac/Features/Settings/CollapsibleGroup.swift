import SwiftUI

/// A collapsed group of CONTROLS (model rows, fields) behind one quiet header row. Not
/// `InfoDisclosure`: that styles its content as secondary caption text, which is wrong for rows with
/// buttons. The header reads its state to VoiceOver as `offen` / `zu`.
struct CollapsibleGroup<Content: View>: View {
  let title: String
  let count: Int?
  let content: Content

  @State private var isOpen = false

  init(_ title: String, count: Int? = nil, @ViewBuilder content: () -> Content) {
    self.title = title
    self.count = count
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button {
        withRedeAnimation(.easeInOut(duration: 0.14)) { isOpen.toggle() }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .semibold))
            .rotationEffect(.degrees(isOpen ? 90 : 0))
            .accessibilityHidden(true)
          Text(title)
          if let count {
            Text("\(count)")
              .foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(PopoverActionButtonStyle(.quiet))
      .accessibilityValue(isOpen ? "offen" : "zu")

      if isOpen {
        content
          .redeTransition(.opacity)
      }
    }
  }
}
