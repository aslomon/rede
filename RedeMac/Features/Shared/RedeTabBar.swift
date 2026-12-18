import SwiftUI

// MARK: - rede tab bar (icon + label pills in a glass control group)
//
// THE navigation control between destinations (settings tabs, memory hub facets). One glass
// capsule groups the items (`liquidGlassControlGroup`); the active item is a solid violet capsule
// with white text that slides between items (matched geometry, Reduce-Motion aware via
// `withRedeAnimation`). The items themselves stay flat, so glass never stacks on glass. Value
// choices stay native segmented pickers (text-only) — see DESIGN.md
// "segmented = wertauswahl, RedeTabBar = navigation".
//
// Known trade-off vs. the native segmented control: no arrow-key cycling; the items are regular
// buttons (Full Keyboard Access reachable) carrying .isSelected traits. ⌘1…⌘9 select the first nine
// items, so a keyboard user reaches every destination without tabbing through the bar.

struct RedeTabItem<Tag: Hashable>: Identifiable {
  let tag: Tag
  let label: String
  let icon: String
  /// Small violet count badge over the item (e.g. pending suggestions). nil or 0 = hidden.
  var badge: Int? = nil

  var id: Tag { tag }
}

struct RedeTabBar<Tag: Hashable>: View {
  @Binding var selection: Tag
  let items: [RedeTabItem<Tag>]

  @Environment(\.colorScheme) private var colorScheme
  @State private var hoveredTag: Tag?
  @Namespace private var activePill

  var body: some View {
    HStack(spacing: 2) {
      ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
        tabButton(item, shortcutIndex: index)
      }
    }
    .padding(3)
    .liquidGlassControlGroup()
    .accessibilityElement(children: .contain)
  }

  private func tabButton(_ item: RedeTabItem<Tag>, shortcutIndex: Int) -> some View {
    let isActive = item.tag == selection
    return Button {
      withRedeAnimation(.easeInOut(duration: 0.18)) { selection = item.tag }
    } label: {
      HStack(spacing: 4) {
        Image(systemName: item.icon)
          .font(.system(size: 11, weight: .semibold))
          .accessibilityHidden(true)
        Text(item.label)
          .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
          .lineLimit(1)
      }
      // Labels never truncate: each item keeps its natural width and the bar spreads only the
      // remaining room, so a long label ("gedächtnis") never collapses to "gedäch…".
      .fixedSize()
      .foregroundStyle(isActive ? AnyShapeStyle(.white) : AnyShapeStyle(inactiveForeground))
      .padding(.horizontal, 6)
      .padding(.vertical, 5)
      .frame(maxWidth: .infinity, minHeight: 28)
      .background(pillBackground(isActive: isActive, isHovered: hoveredTag == item.tag))
      .overlay(alignment: .topTrailing) { badgeView(item.badge, isActive: isActive) }
      .contentShape(Capsule(style: .continuous))
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      hoveredTag = hovering ? item.tag : (hoveredTag == item.tag ? nil : hoveredTag)
    }
    .accessibilityLabel(accessibilityLabel(for: item))
    .accessibilityAddTraits(isActive ? .isSelected : [])
    .modifier(TabShortcut(index: shortcutIndex))
  }

  @ViewBuilder
  private func pillBackground(isActive: Bool, isHovered: Bool) -> some View {
    if isActive {
      Capsule(style: .continuous)
        .fill(RedeBrand.violet)
        .matchedGeometryEffect(id: "active", in: activePill)
    } else if isHovered {
      Capsule(style: .continuous)
        .fill(MenuBarTokens.hoverFill(colorScheme: colorScheme))
    }
  }

  private var inactiveForeground: Color {
    colorScheme == .dark ? Color.white.opacity(0.78) : Color.black.opacity(0.66)
  }

  @ViewBuilder
  private func badgeView(_ count: Int?, isActive: Bool) -> some View {
    if let count, count > 0 {
      Text("\(count)")
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(isActive ? RedeBrand.violet : .white)
        .padding(.horizontal, 4)
        .padding(.vertical, 1)
        .background(
          Capsule(style: .continuous).fill(isActive ? Color.white : RedeBrand.violet)
        )
        .offset(x: 2, y: -4)
        .accessibilityHidden(true)
    }
  }

  private func accessibilityLabel(for item: RedeTabItem<Tag>) -> String {
    if let count = item.badge, count > 0 {
      return "\(item.label), \(count) " + (count == 1 ? "Vorschlag" : "Vorschläge")
    }
    return item.label
  }
}

/// ⌘1…⌘9 for the first nine tabs. Later items simply have no shortcut.
private struct TabShortcut: ViewModifier {
  let index: Int

  func body(content: Content) -> some View {
    if index < 9, let character = String(index + 1).first {
      content.keyboardShortcut(KeyEquivalent(character), modifiers: .command)
    } else {
      content
    }
  }
}
