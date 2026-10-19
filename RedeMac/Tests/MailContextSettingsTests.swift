import XCTest
@testable import Rede

final class MailContextSettingsTests: XCTestCase {
  func testOldSettingsKeepAllNewMailFlagsOff() throws {
    let settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
    XCTAssertFalse(settings.appleMailConnectorEnabled)
    XCTAssertFalse(settings.mailThreadMemoryEnabled)
    XCTAssertFalse(settings.mailReferenceFetchEnabled)
  }

  func testMailFlagsRoundTripWithoutEnablingArchiveOrGeneratedMemory() throws {
    var settings = AppSettings()
    settings.appleMailConnectorEnabled = true
    settings.mailThreadMemoryEnabled = true
    settings.archiveEnabled = false
    settings.semanticEmailMemoryEnabled = false
    let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
    XCTAssertTrue(decoded.appleMailConnectorEnabled)
    XCTAssertTrue(decoded.mailThreadMemoryEnabled)
    XCTAssertFalse(decoded.mailReferenceFetchEnabled)
    XCTAssertFalse(decoded.archiveEnabled)
    XCTAssertFalse(decoded.semanticEmailMemoryEnabled)
  }
}
