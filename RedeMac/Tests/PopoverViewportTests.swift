import AppKit
import SwiftUI
import XCTest
@testable import Rede

@MainActor
final class PopoverViewportTests: XCTestCase {
  func testAvailableHeightUsesAnchorAndVisibleScreenInSameCoordinates() {
    let visibleFrame = CGRect(x: -1440, y: -300, width: 1440, height: 660)
    let anchor = CGRect(x: -200, y: 360, width: 30, height: 24)

    XCTAssertEqual(PopoverPresentation.availableHeight(visibleFrame: visibleFrame, anchor: anchor), 636)
  }

  func testMenuBarOverhangDoesNotAddExtraHeight() {
    let visibleFrame = CGRect(x: 0, y: 40, width: 1280, height: 600)
    let anchor = CGRect(x: 1000, y: 660, width: 30, height: 24)

    XCTAssertEqual(PopoverPresentation.availableHeight(visibleFrame: visibleFrame, anchor: anchor), 576)
  }

  func testHostingSizeGrowsForNoticesAndCapsLongContent() {
    XCTAssertEqual(hostedHeight(contentHeight: 100), 190)
    XCTAssertEqual(hostedHeight(contentHeight: 230), 320)
    XCTAssertEqual(hostedHeight(contentHeight: 800), 450)
  }

  func testSettingsHeightShrinksWithTheScreen() {
    XCTAssertEqual(hostedHeight(contentHeight: 800, preferredHeight: 600), 450)
    XCTAssertEqual(
      hostedHeight(contentHeight: 800, preferredHeight: 600, availableHeight: 750),
      600)
  }

  private func hostedHeight(
    contentHeight: CGFloat, preferredHeight: CGFloat? = nil, availableHeight: CGFloat = 450
  ) -> CGFloat {
    let viewport = PopoverViewport(
      availableHeight: availableHeight, preferredHeight: preferredHeight
    ) {
      VStack(spacing: 0) {
        Color.clear.frame(height: 50)
        ScrollView { Color.clear.frame(height: contentHeight) }
      }
    } footer: {
      Color.clear.frame(height: 40)
    }
    return NSHostingController(rootView: viewport).view.fittingSize.height
  }
}
