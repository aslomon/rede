import SwiftUI

/// One status row of a popover quick view: concept icon, title, optional one-line detail, a status
/// pill and an optional jump button. Flat `.tokenCard` surface, like every list row.
struct QuickStatusRow<Pill: View>: View {
  let icon: String
  let title: String
  var detail: String? = nil
  var jump: (label: String, perform: () -> Void)? = nil
  let pill: Pill

  init(
    icon: String, title: String, detail: String? = nil,
    jump: (label: String, perform: () -> Void)? = nil,
    @ViewBuilder pill: () -> Pill
  ) {
    self.icon = icon
    self.title = title
    self.detail = detail
    self.jump = jump
    self.pill = pill()
  }

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: icon)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
        .frame(width: 16)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 1) {
        Text(title)
          .font(.system(size: 11.5, weight: .semibold))
        if let detail {
          Text(detail)
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      Spacer(minLength: 6)
      pill

      if let jump {
        Button(jump.label, action: jump.perform)
          .buttonStyle(PopoverActionButtonStyle(.quiet))
          .accessibilityLabel("\(title) \(jump.label)")
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tokenCard(cornerRadius: 8)
    .accessibilityElement(children: .contain)
  }
}
