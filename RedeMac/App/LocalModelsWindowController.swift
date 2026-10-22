import AppKit
import SwiftUI

/// Hosts the `ModelsHubView` (`rede modelle`) in a standalone, resizable window. The 410pt menu-bar
/// popover is too narrow for model management (facts, fit, progress), so the heavy work gets its own
/// window; the popover keeps a quick view with the same provider choice.
/// Created by `AppDelegate`; opened on the `.openLocalModelsWindow` notification.
@MainActor
final class LocalModelsWindowController {
  private let appState: AppState
  private let manager: LocalModelManager
  private var window: NSWindow?

  init(appState: AppState, manager: LocalModelManager) {
    self.appState = appState
    self.manager = manager
  }

  /// Show (creating on first use) and focus the window. Local model state is refreshed only while
  /// the local path is chosen, so an online session never reads it.
  func show() {
    if window == nil {
      window = makeWindow()
    }
    guard let window else { return }
    window.makeKeyAndOrderFront(nil)
    if !window.isVisible || window.frame.origin == .zero {
      window.center()
    }
    NSApp.activate(ignoringOtherApps: true)
    guard appState.appSettings.secureLocalModeEnabled else { return }
    Task { await manager.refresh() }
  }

  private func makeWindow() -> NSWindow {
    let hosting = NSHostingController(
      rootView: ModelsHubView(appState: appState, manager: manager))
    let window = NSWindow(contentViewController: hosting)
    HubWindow.configure(window, title: HubWindow.modelsTitle)
    return window
  }
}
