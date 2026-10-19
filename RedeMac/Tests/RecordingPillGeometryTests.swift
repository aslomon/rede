import AppKit
import SwiftUI
import XCTest

@testable import Rede

/// Source-level checks of the pill panel contract: shadow margins, centring while the panel frame is
/// stale, and the centring of the cancel capsule. The panel is built by the real controller but
/// never ordered in, so nothing appears on screen.
///
/// Limits: `ImageRenderer` (ink checks below) and offscreen layout prove geometry only. They do NOT
/// render Liquid Glass, materials or window shadows, and say nothing about WindowServer click
/// pass-through — real shadow falloff has to be judged on the native panel.
@MainActor
final class RecordingPillGeometryTests: XCTestCase {
  // MARK: - Pure geometry

  /// Share of a Gaussian shadow's peak still present `distance` outside its edge (sigma = radius / 2).
  private func residual(radius: CGFloat, distance: CGFloat) -> Double {
    0.5 * erfc(Double(distance) / (Double(radius) / 2 * 2.0.squareRoot()))
  }

  func testMarginsLetEveryPillShadowFadeOutInsideThePanel() {
    let margins = RecordingPillPanelGeometry.margins
    // (radius, y) of the shadows the pill and its cards use on macOS 14–25 and on macOS 26.
    let shadows: [(CGFloat, CGFloat)] = [(20, 5), (16, 4), (10, 3), (8, 2)]
    for (radius, offset) in shadows {
      XCTAssertLessThan(residual(radius: radius, distance: margins.leading), 0.01)
      XCTAssertLessThan(residual(radius: radius, distance: margins.trailing), 0.01)
      XCTAssertLessThan(residual(radius: radius, distance: margins.bottom - offset), 0.01)
      XCTAssertLessThan(residual(radius: radius, distance: margins.top + offset), 0.01)
    }
    // The former 12pt margin cut the card shadow at a visible straight edge.
    XCTAssertGreaterThan(residual(radius: 20, distance: 12), 0.05)
  }

  func testTopMarginStaysInsideTheVisibleFrame() {
    XCTAssertLessThanOrEqual(
      RecordingPillPanelGeometry.margins.top, RecordingPillPanelGeometry.capsuleTopGap)
    let visible = NSRect(x: 1440, y: 40, width: 1512, height: 900)
    let frame = RecordingPillPanelGeometry.frame(
      contentSize: NSSize(width: 400, height: 140), in: visible)
    XCTAssertLessThanOrEqual(frame.maxY, visible.maxY)
    XCTAssertEqual(
      frame.maxY - RecordingPillPanelGeometry.margins.top,
      visible.maxY - RecordingPillPanelGeometry.capsuleTopGap, accuracy: 0.001)
  }

  func testFrameIsCentredOnTheVisibleFrameAndKeepsItsMinimumSize() {
    let visible = NSRect(x: -1920, y: 0, width: 1920, height: 1055)
    let frame = RecordingPillPanelGeometry.frame(
      contentSize: NSSize(width: 100, height: 20), in: visible)
    XCTAssertEqual(frame.midX, visible.midX, accuracy: 0.001)
    XCTAssertGreaterThanOrEqual(frame.width, 160)
    XCTAssertGreaterThanOrEqual(frame.height, 44)
  }

  // MARK: - Real panel, offscreen

  /// The isolated root is a unique, empty-by-intent folder. Tests never delete it: removals here are
  /// Trash-only and belong to the owner of the run, who can scope them to the folder-name prefix.
  private func makeController() -> RecordingPillController {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("rede-pill-geometry-\(UUID().uuidString)", isDirectory: true)
    let state = AppState(
      appSettings: AppSettings(),
      localModelManager: LocalModelManager(store: LlamaCppModelStore(rootDirectory: root)),
      prewarmEnginesAtLaunch: false,
      credentialPresence: { _ in false },
      settingsFileURL: root.appendingPathComponent("settings.json")
    )
    return RecordingPillController(appState: state)
  }

  private func settle(_ seconds: TimeInterval = 0.12) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
  }

  private func hostingView(of panel: NSPanel) throws -> NSView {
    try XCTUnwrap(panel.contentView?.subviews.first)
  }

  func testPanelKeepsItsNonActivatingTransparentContract() {
    let panel = makeController().makePanel()
    XCTAssertFalse(panel.hasShadow, "the hosted SwiftUI shadow is the only shadow")
    XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
    XCTAssertTrue(panel.styleMask.contains(.borderless))
    XCTAssertFalse(panel.isOpaque)
    XCTAssertEqual(panel.backgroundColor, .clear)
    XCTAssertFalse(panel.ignoresMouseEvents)
    XCTAssertTrue(panel.isFloatingPanel)
    XCTAssertTrue(panel.becomesKeyOnlyIfNeeded)
    XCTAssertFalse(panel.hidesOnDeactivate)
  }

  func testLiveCardToCancelledCapsuleStaysCentredWhileTheFrameIsStale() throws {
    let screen = try XCTUnwrap(NSScreen.main ?? NSScreen.screens.first, "needs a display")
    let controller = makeController()
    let panel = controller.makePanel()
    let content = try XCTUnwrap(panel.contentView)

    controller.model.live = LiveTranscriptModel(
      snapshot: LiveTranscriptSnapshot(
        stableText: "synthetic words only", provisionalText: "for geometry", revision: 1),
      state: .streaming)
    settle()
    controller.positionPanel(panel)
    let cardWidth = panel.frame.width
    XCTAssertGreaterThan(cardWidth, LiquidGlass.pillExpandedWidth)

    controller.model.phase = .cancelled
    settle()
    content.layoutSubtreeIfNeeded()
    let stale = try hostingView(of: panel)
    XCTAssertEqual(panel.frame.width, cardWidth, "the frame has not been re-fitted yet")
    XCTAssertLessThan(stale.frame.width, cardWidth / 2, "the capsule is far narrower than the card")
    XCTAssertEqual(stale.frame.midX, content.bounds.midX, accuracy: 0.5)

    controller.positionPanel(panel)
    content.layoutSubtreeIfNeeded()
    XCTAssertLessThan(panel.frame.width, cardWidth)
    XCTAssertEqual(panel.frame.midX, screen.visibleFrame.midX, accuracy: 0.5)
    XCTAssertEqual(try hostingView(of: panel).frame.midX, content.bounds.midX, accuracy: 0.5)
  }

  // MARK: - Rendered ink (layout only: no glass, no shadow)

  private struct Ink {
    var bounds: CGRect
    var strayPixels: Int
  }

  /// The capsule's real layout (padding + cancel mark) without the glass surface: offscreen renders
  /// blank any view that carries `.glassEffect`. The surface adds no layout.
  private func cancelledCapsule(scheme: ColorScheme) -> some View {
    RecordingPillView(
      audioLevel: 0.4, accentColor: RedeBrand.violet, phase: .cancelled, live: nil,
      onStop: {}, onCancel: {}
    )
    .capsuleContent
    .padding(RecordingPillPanelGeometry.margins)
    .environment(\.colorScheme, scheme)
  }

  private func raster(_ view: some View) throws -> (rep: NSBitmapImageRep, size: CGSize) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 4
    let image = try XCTUnwrap(renderer.nsImage)
    let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
    return (rep, image.size)
  }

  /// Bounds (in points, top-left origin) of the red cancel ink; any other visible pixel is a
  /// leftover affordance.
  private func measure(_ rep: NSBitmapImageRep, pointSize: CGSize) -> Ink {
    var firstColumn = Int.max
    var lastColumn = Int.min
    var firstRow = Int.max
    var lastRow = Int.min
    var stray = 0
    for row in 0..<rep.pixelsHigh {
      for column in 0..<rep.pixelsWide {
        guard let color = rep.colorAt(x: column, y: row)?.usingColorSpace(.sRGB),
          color.alphaComponent > 0.15
        else { continue }
        if color.redComponent > 0.7 && color.greenComponent < 0.45 && color.blueComponent < 0.45 {
          firstColumn = min(firstColumn, column)
          lastColumn = max(lastColumn, column)
          firstRow = min(firstRow, row)
          lastRow = max(lastRow, row)
        } else {
          stray += 1
        }
      }
    }
    XCTAssertLessThanOrEqual(firstColumn, lastColumn, "no red cancel ink rendered")
    guard firstColumn <= lastColumn else { return Ink(bounds: .zero, strayPixels: stray) }
    let scaleX = CGFloat(rep.pixelsWide) / pointSize.width
    let scaleY = CGFloat(rep.pixelsHigh) / pointSize.height
    let bounds = CGRect(
      x: CGFloat(firstColumn) / scaleX, y: CGFloat(firstRow) / scaleY,
      width: CGFloat(lastColumn - firstColumn + 1) / scaleX,
      height: CGFloat(lastRow - firstRow + 1) / scaleY)
    return Ink(bounds: bounds, strayPixels: stray)
  }

  /// Evidence image (only when REDE_RENDER_DIR names a directory): the same capsule on a flat
  /// background with the layout centre line drawn, so a reviewer can see the centring. Never
  /// overwrites: a run that wants new images needs a new, empty directory.
  private func saveEvidence(scheme: ColorScheme) throws {
    guard let path = ProcessInfo.processInfo.environment["REDE_RENDER_DIR"], !path.isEmpty else {
      return
    }
    let view = cancelledCapsule(scheme: scheme)
      .background(
        Capsule().fill(Color.primary.opacity(0.08)).padding(RecordingPillPanelGeometry.margins)
      )
      .overlay(Rectangle().fill(Color.blue.opacity(0.5)).frame(width: 0.5))
      .background(Color(nsColor: .windowBackgroundColor))
      .environment(\.colorScheme, scheme)
    let png = try XCTUnwrap(try raster(view).rep.representation(using: .png, properties: [:]))
    try png.write(
      to: URL(fileURLWithPath: path, isDirectory: true)
        .appendingPathComponent("pill-cancelled-capsule-\(scheme).png"),
      options: .withoutOverwriting)
  }

  /// The cancel mark is a lone ✕, so the ink bounds ARE the symbol's bounds: its own centre has to sit
  /// on the capsule's centre line (not the centre of a dot + ✕ cluster).
  func testCancelledSymbolItselfIsCentredInLightAndDark() throws {
    for scheme in [ColorScheme.light, .dark] {
      let (rep, size) = try raster(cancelledCapsule(scheme: scheme))
      let ink = measure(rep, pointSize: size)
      let margins = RecordingPillPanelGeometry.margins
      let capsuleMidY = margins.top + (size.height - margins.top - margins.bottom) / 2
      XCTAssertEqual(ink.bounds.midX, size.width / 2, accuracy: 0.5, "\(scheme) \(ink.bounds)")
      XCTAssertEqual(ink.bounds.midY, capsuleMidY, accuracy: 0.75, "\(scheme) \(ink.bounds)")
      XCTAssertLessThan(ink.bounds.width, 14, "\(scheme): one ✕, no dot beside it")
      XCTAssertEqual(ink.strayPixels, 0, "no waveform/buttons/live text in the cancel flash")
      try saveEvidence(scheme: scheme)
    }
  }
}
