import XCTest
@testable import Rede

final class AccessibleTextExpansionTests: XCTestCase {
  func testPartialAXValueExpandsCurrentDocumentInBoundedRangeChunks() {
    let full = String(repeating: "a", count: 45_000) + "LAST DOCUMENT FACT"
    var ranges: [NSRange] = []
    let result = AccessibleTextExpansion.read(initial: "small prefix", totalUTF16: full.utf16.count) { range in
      ranges.append(range)
      return (full as NSString).substring(with: range)
    }
    XCTAssertEqual(result.text, full)
    XCTAssertEqual(result.omitted, 0)
    XCTAssertEqual(ranges.map(\.length), [20_000, 20_000, full.utf16.count - 40_000])
  }

  func testRangeFailurePreservesAvailableTextAndReportsOmissions() {
    let result = AccessibleTextExpansion.read(initial: "available", totalUTF16: 100_000) { _ in nil }
    XCTAssertEqual(result.text, "available")
    XCTAssertGreaterThan(result.omitted, 90_000)
  }

  func testExpansionNeverExceedsCaptureCapOrReadsRemainingDocument() {
    var calls = 0
    let result = AccessibleTextExpansion.read(initial: "prefix", totalUTF16: 1_000_000) { range in
      calls += 1
      return String(repeating: "x", count: range.length)
    }
    XCTAssertEqual(calls, 7)
    XCTAssertEqual(result.text.count, 128_000)
    XCTAssertEqual(result.omitted, 872_000)
  }
}
