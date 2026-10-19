import XCTest
@testable import Rede

final class MailMemoryLegacyPolicyTests: XCTestCase {
    func testGeneratedEmailExamplesKeepExistingRetentionAndCountCaps() {
        XCTAssertEqual(EmailSemanticMemoryStore.retentionDays, 30)
        XCTAssertEqual(EmailSemanticMemoryStore.maxEntries, 300)
        XCTAssertEqual(MailMemoryLimits().threads, 20_000)
        XCTAssertEqual(MailMemoryLimits().bytes, 2_000_000_000)
    }
}
