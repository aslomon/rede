#if REDE_NATIVE_PREVIEW
  import AppKit
  import Combine
  import SwiftUI
  import XCTest

  @testable import Rede

  /// MANUAL native preview of the recording pill. Not part of any normal build or test run: the file
  /// compiles to nothing unless the test target is built with `-DREDE_NATIVE_PREVIEW`.
  ///
  /// It puts the REAL pill on screen: the production `RecordingPillView` hosted by the production
  /// controller's panel (`makePanel` / `positionPanel`, real margins, real Liquid Glass and shadow),
  /// in front of a plain code-authored test window. `ImageRenderer` cannot show any of that.
  /// Nothing records, transcribes or talks to a network: the audio level is a sine, the live text is
  /// synthetic, and the AppState is the isolated one the geometry tests use (no prewarm, no
  /// credentials, unique temp root). Clicking the pill's ✓ / ✕ is a no-op (no active workflow).
  ///
  /// It opens at most `maxSeconds`, then closes both windows by itself (or earlier: "Close preview").
  /// Even in a build that contains it, it only runs from an xctestrun that sets
  /// `REDE_NATIVE_PREVIEW=1`; any other run of the bundle skips it.
  ///
  /// Observability for window-level captures, which can pick up the titled backdrop and miss the
  /// sibling panel: the panel gets an explicit title / accessibility label, and "Hide backdrop"
  /// orders the backdrop out (never closes it) for `backdropHideSeconds`, leaving only the
  /// production-created panel on screen. The backdrop returns by itself. Switch scene and
  /// appearance BEFORE hiding. None of this touches the panel's style, level, shadow or bounds.
  @MainActor
  final class RecordingPillNativePreviewTests: XCTestCase {
    private static let maxSeconds: TimeInterval = 120

    func testManualNativePreview() throws {
      let environment = ProcessInfo.processInfo.environment
      guard environment["REDE_NATIVE_PREVIEW"] == "1" else {
        throw XCTSkip("manual native preview: needs the dedicated preview xctestrun")
      }
      let expectedHome = try XCTUnwrap(
        environment["REDE_EXPECTED_TEST_HOME"], "run through an isolated xctestrun")
      guard environment["CFFIXED_USER_HOME"] == expectedHome,
        URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().standardizedFileURL
          == URL(fileURLWithPath: expectedHome).resolvingSymlinksInPath().standardizedFileURL
      else {
        XCTFail("home is not the isolated one: refusing to open anything")
        return
      }
      let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("rede-pill-preview-\(UUID().uuidString)", isDirectory: true)
      let session = PillPreviewSession(root: root)
      addTeardownBlock { session.close() }
      defer { session.close() }

      session.open()
      print("REDE_NATIVE_PREVIEW_OPEN max=\(Int(Self.maxSeconds))s root=\(root.path)")
      fflush(stdout)
      let seconds = session.run(maxSeconds: Self.maxSeconds)
      session.close()
      print("REDE_NATIVE_PREVIEW_CLOSED after=\(Int(seconds))s")
      fflush(stdout)
    }
  }

  // MARK: - Session

  private enum PreviewScene: String, CaseIterable, Identifiable {
    case recording = "recording"
    case liveCard = "live card"
    case processing = "processing"
    case cancelled = "cancelled"
    var id: Self { self }
  }

  @MainActor
  private final class PreviewControls: ObservableObject {
    /// How long "Hide backdrop" keeps the backdrop ordered out before it comes back by itself.
    static let backdropHideSeconds: TimeInterval = 15

    @Published var isDark = false
    @Published var scene = PreviewScene.liveCard
    @Published var probePresses = 0
    /// The panel's footprint in the backdrop's own coordinates (top-left origin).
    @Published var footprint = CGRect.zero
    @Published var report = ""
    @Published var secondsLeft = 0
    var closeRequested = false
    var hideBackdropRequested = false
  }

  @MainActor
  private final class PillPreviewSession {
    let controls = PreviewControls()
    private let state: AppState
    private let controller: RecordingPillController
    private let panel: NSPanel
    private let backdrop: NSWindow
    private var subscriptions = Set<AnyCancellable>()
    private var tickCount = 0
    /// Set while the backdrop is ordered out: when it is due back.
    private var backdropReshowAt: Date?

    init(root: URL) {
      state = AppState(
        appSettings: AppSettings(),
        localModelManager: LocalModelManager(store: LlamaCppModelStore(rootDirectory: root)),
        prewarmEnginesAtLaunch: false,
        credentialPresence: { _ in false },
        settingsFileURL: root.appendingPathComponent("settings.json")
      )
      controller = RecordingPillController(appState: state)
      panel = controller.makePanel()
      backdrop = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
        styleMask: [.titled, .closable, .fullSizeContentView],
        backing: .buffered, defer: false)
      backdrop.title = "rede pill · native preview"
      backdrop.titlebarAppearsTransparent = true
      backdrop.titleVisibility = .hidden
      backdrop.isReleasedWhenClosed = false
      backdrop.contentView = NSHostingView(rootView: PillPreviewBackdrop(controls: controls))
      panel.isReleasedWhenClosed = false
      // A borderless panel has no title bar, so a capture / accessibility client has nothing to name
      // it by. Name only: style, level, shadow and bounds stay exactly as `makePanel` set them.
      panel.title = "rede pill · production panel"
      panel.setAccessibilityRole(.window)
      panel.setAccessibilityLabel("rede pill production panel")
    }

    /// Same order as the controller's `show()`: panel in first, then positioned, so it lands on the
    /// screen it is really on. The backdrop hangs from the top of that screen under the panel.
    func open() {
      // The host is an accessory (LSUIElement) app; a regular one can make the backdrop key.
      NSApp.setActivationPolicy(.regular)
      applyAppearance(dark: controls.isDark)
      panel.orderFrontRegardless()
      controller.positionPanel(panel)
      let visible = (panel.screen ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame
      let size = CGSize(width: min(980, visible.width), height: min(640, visible.height))
      backdrop.setFrame(
        NSRect(
          x: visible.midX - size.width / 2, y: visible.maxY - size.height,
          width: size.width, height: size.height), display: true)
      backdrop.makeKeyAndOrderFront(nil)
      NSApp.activate()
      panel.orderFrontRegardless()

      // Closing the backdrop (its title-bar button) ends the preview too, pill included.
      NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: backdrop)
        .sink { [weak self] _ in self?.controls.closeRequested = true }
        .store(in: &subscriptions)
      controls.$isDark.dropFirst().sink { [weak self] in self?.applyAppearance(dark: $0) }
        .store(in: &subscriptions)
      controls.$scene.dropFirst().sink { [weak self] in self?.apply($0) }
        .store(in: &subscriptions)
      apply(controls.scene)
    }

    func close() {
      NSApp.setActivationPolicy(.accessory)
      backdropReshowAt = nil
      subscriptions.removeAll()
      panel.orderOut(nil)
      panel.close()
      backdrop.orderOut(nil)
      backdrop.close()
    }

    /// Event pump instead of a bare run loop wait: mouse and key events reach both windows. Returns
    /// the seconds actually shown.
    func run(maxSeconds: TimeInterval) -> TimeInterval {
      let started = Date()
      let deadline = started.addingTimeInterval(maxSeconds)
      var lastTick = Date.distantPast
      while Date() < deadline, !controls.closeRequested {
        let next = Date().addingTimeInterval(1.0 / 60)
        let event = NSApp.nextEvent(matching: .any, until: next, inMode: .default, dequeue: true)
        if let event { NSApp.sendEvent(event) }
        let now = Date()
        serviceBackdropVisibility(now: now)
        guard now.timeIntervalSince(lastTick) >= 1.0 / 30 else { continue }
        lastTick = now
        tick(elapsed: now.timeIntervalSince(started), left: deadline.timeIntervalSince(now))
      }
      return Date().timeIntervalSince(started)
    }

    // MARK: Backdrop visibility

    /// Honours the "Hide backdrop" button and brings the backdrop back when it is due. The preview's
    /// own `maxSeconds` deadline still ends everything, hidden or not.
    private func serviceBackdropVisibility(now: Date) {
      if controls.hideBackdropRequested {
        controls.hideBackdropRequested = false
        hideBackdrop(now: now)
      }
      if let reshowAt = backdropReshowAt, now >= reshowAt { showBackdrop() }
    }

    /// `orderOut`, never `close`: closing would end the preview. The panel is not touched, so a
    /// window-level capture of this app sees it alone. The printed traits show that the panel kept
    /// its production configuration while it was the only window.
    private func hideBackdrop(now: Date) {
      guard backdropReshowAt == nil else { return }
      backdrop.orderOut(nil)
      guard panel.isVisible else {
        // Nothing would be left on screen: undo at once.
        showBackdrop()
        return
      }
      backdropReshowAt = now.addingTimeInterval(PreviewControls.backdropHideSeconds)
      print(
        "REDE_NATIVE_PREVIEW_BACKDROP_HIDDEN "
          + "reshow_in=\(Int(PreviewControls.backdropHideSeconds))s \(panelTraits)")
      fflush(stdout)
    }

    private func showBackdrop() {
      backdropReshowAt = nil
      backdrop.makeKeyAndOrderFront(nil)
      print("REDE_NATIVE_PREVIEW_BACKDROP_SHOWN")
      fflush(stdout)
    }

    private var panelTraits: String {
      let clear = panel.backgroundColor == NSColor.clear && !panel.isOpaque
      return "panel title=\"\(panel.title)\" visible=\(panel.isVisible) "
        + "statusBar=\(panel.level == .statusBar) "
        + "nonactivating=\(panel.styleMask.contains(.nonactivatingPanel)) "
        + "hasShadow=\(panel.hasShadow) clear=\(clear) frame=\(NSStringFromRect(panel.frame))"
    }

    // MARK: Scenes

    private func applyAppearance(dark: Bool) {
      let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      panel.appearance = appearance
      backdrop.appearance = appearance
    }

    /// Phases are set directly on the production model. Like the production cancel path, the
    /// cancelled scene leaves `live` untouched and re-fits the panel 30 ms later; the real flash
    /// would hide after 550 ms, the preview holds it.
    private func apply(_ scene: PreviewScene) {
      let model = controller.model
      switch scene {
      case .recording:
        model.phase = .recording
        model.live = nil
      case .liveCard:
        model.phase = .recording
        model.live = LiveTranscriptModel(
          snapshot: LiveTranscriptSnapshot(
            stableText: "synthetic words for the native preview", provisionalText: "still arriving",
            revision: 1),
          state: .streaming)
      case .processing:
        model.phase = .processing
        model.live = nil
        model.audioLevel = 0
      case .cancelled:
        model.phase = .cancelled
      }
      Task { @MainActor [weak self] in
        try? await Task.sleep(for: .milliseconds(30))
        guard let self else { return }
        self.controller.positionPanel(self.panel)
        self.refreshReport()
      }
    }

    private func tick(elapsed: TimeInterval, left: TimeInterval) {
      let model = controller.model
      if model.phase == .recording {
        model.audioLevel = Float(max(0, min(1, 0.45 + 0.4 * sin(elapsed * 5) * sin(elapsed * 1.3))))
      }
      controls.secondsLeft = max(0, Int(left.rounded(.up)))
      tickCount += 1
      if tickCount % 8 == 0 { refreshReport() }
    }

    // MARK: Readout

    /// Screen rect -> top-left origin of the primary display (what a screenshot shows).
    private func topLeft(_ rect: NSRect) -> CGRect {
      let top = NSScreen.screens.first?.frame.maxY ?? 0
      return CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
    }

    private func refreshReport() {
      let margins = RecordingPillPanelGeometry.margins
      let panelRect = topLeft(panel.frame)
      let glass = glassRect()
      let backdropRect = backdrop.frame
      controls.footprint = CGRect(
        x: panel.frame.minX - backdropRect.minX, y: backdropRect.maxY - panel.frame.maxY,
        width: panel.frame.width, height: panel.frame.height)
      let mouse = topLeft(NSRect(origin: NSEvent.mouseLocation, size: .zero)).origin
      func text(_ rect: CGRect) -> String {
        "x\(Int(rect.minX)) y\(Int(rect.minY)) w\(Int(rect.width)) h\(Int(rect.height))"
      }
      func point(_ atX: CGFloat, _ atY: CGFloat) -> String { "(\(Int(atX)), \(Int(atY)))" }
      func flag(_ value: Bool) -> String { value ? "yes" : "no" }
      let below = point(glass.midX, glass.maxY + margins.bottom / 2)
      let beside = point(glass.minX - margins.leading / 2, glass.midY)
      var lines = ["pt, origin = top-left of the primary display"]
      lines.append(
        "panel \(text(panelRect))  margins L/R \(Int(margins.leading)) "
          + "top \(Int(margins.top)) bottom \(Int(margins.bottom))")
      lines.append("glass \(text(glass))")
      lines.append(
        "click targets: glass \(point(glass.midX, glass.midY)) · below \(below) · beside \(beside)")
      lines.append("cursor \(point(mouse.x, mouse.y)) · probe presses \(controls.probePresses)")
      lines.append(
        "key window: pill \(flag(panel.isKeyWindow)) · backdrop \(flag(backdrop.isKeyWindow))"
          + " · app active \(flag(NSApp.isActive))")
      controls.report = lines.joined(separator: "\n")
    }

    /// The visible capsule / card: the hosting view minus the transparent margins (AppKit rects are
    /// y-up, so the visual top margin is cut from `maxY`).
    private func glassRect() -> CGRect {
      guard let content = panel.contentView, let host = content.subviews.first else { return .zero }
      let margins = RecordingPillPanelGeometry.margins
      let screenRect = panel.convertToScreen(content.convert(host.frame, to: nil))
      return topLeft(
        NSRect(
          x: screenRect.minX + margins.leading, y: screenRect.minY + margins.bottom,
          width: screenRect.width - margins.leading - margins.trailing,
          height: screenRect.height - margins.top - margins.bottom))
    }
  }

  // MARK: - Backdrop

  /// Plain test surface: grid, a pass-through probe under the panel's footprint, a focus field and
  /// ordinary controls. Deliberately not product design.
  private struct PillPreviewBackdrop: View {
    @ObservedObject var controls: PreviewControls
    @State private var typed = ""

    var body: some View {
      ZStack(alignment: .topLeading) {
        grid
        probe
        VStack(alignment: .leading, spacing: 10) {
          Text("rede pill · native preview").font(.headline)
          HStack(spacing: 16) {
            Picker("appearance", selection: $controls.isDark) {
              Text("Light").tag(false)
              Text("Dark").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 160)
            Picker("state", selection: $controls.scene) {
              ForEach(PreviewScene.allCases) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 400)
          }
          TextField("focus field: type here, then click the pill", text: $typed)
            .frame(width: 360)
          Text(controls.report).font(.system(size: 11, design: .monospaced))
          HStack(spacing: 12) {
            Button("Hide backdrop for \(Int(PreviewControls.backdropHideSeconds)) s") {
              controls.hideBackdropRequested = true
            }
            Button("Close preview") { controls.closeRequested = true }
            Text("closes by itself in \(controls.secondsLeft) s")
              .font(.system(size: 11)).foregroundStyle(.secondary)
          }
          Text("hiding leaves only the real pill panel on screen; this window comes back by itself")
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(.leading, 24).padding(.top, 250)
      }
      .ignoresSafeArea()
    }

    private var grid: some View {
      Canvas { context, size in
        for step in stride(from: CGFloat(0), through: max(size.width, size.height), by: 40) {
          var line = Path()
          line.move(to: CGPoint(x: step, y: 0))
          line.addLine(to: CGPoint(x: step, y: size.height))
          line.move(to: CGPoint(x: 0, y: step))
          line.addLine(to: CGPoint(x: size.width, y: step))
          let major = Int(step) % 200 == 0
          context.stroke(
            line, with: .color(Color.primary.opacity(major ? 0.28 : 0.1)), lineWidth: 0.5)
        }
      }
      .background(Color(nsColor: .windowBackgroundColor))
    }

    /// A button exactly under the panel's footprint. Where the panel is transparent (the shadow
    /// margins) a native click must reach it and raise the counter; on the glass it must not.
    private var probe: some View {
      Button {
        controls.probePresses += 1
      } label: {
        ZStack(alignment: .bottom) {
          Rectangle().fill(Color.orange.opacity(0.1))
          Rectangle().strokeBorder(Color.orange, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
          Text("probe · \(controls.probePresses)")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color.orange).padding(.bottom, 4)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .frame(width: controls.footprint.width, height: controls.footprint.height)
      .offset(x: controls.footprint.minX, y: controls.footprint.minY)
      .accessibilityLabel("Background probe button under the pill panel")
    }
  }
#endif
