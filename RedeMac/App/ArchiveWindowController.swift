import AppKit
import SwiftUI

/// Hosts the `MemoryPrivacyHubView` (`rede gedächtnis & privatsphäre`) in a standalone, resizable
/// window. The 410pt menu-bar popover only shows a quick view; the facets (übersicht · verlauf ·
/// gedächtnis · protokolle) get their own window. Created by `AppDelegate`; opened on the
/// `.openArchiveWindow` notification, whose optional `object` is a `MemoryHubFacet` deep link.
@MainActor
final class ArchiveWindowController {
  private let appState: AppState
  private let navigation = MemoryHubNavigation()
  private var window: NSWindow?

  init(appState: AppState) {
    self.appState = appState
  }

  /// Show (creating on first use) and focus the window, on `facet` when one is given.
  func show(facet: MemoryHubFacet? = nil) {
    if let facet { navigation.facet = facet }
    if window == nil {
      window = makeWindow()
    }
    guard let window else { return }
    window.makeKeyAndOrderFront(nil)
    if !window.isVisible || window.frame.origin == .zero {
      window.center()
    }
    NSApp.activate(ignoringOtherApps: true)
  }

  private func makeWindow() -> NSWindow {
    let hosting = NSHostingController(
      rootView: MemoryPrivacyHubView(appState: appState, navigation: navigation))
    let window = NSWindow(contentViewController: hosting)
    HubWindow.configure(window, title: HubWindow.memoryTitle)
    return window
  }
}
