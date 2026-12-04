import Foundation
import XCTest

@testable import Rede

final class LocalWhisperTokenizerTests: XCTestCase {
  func testMissingAndMalformedTokenizersFailWithRepairMessage() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    func assertRepairRequired() {
      XCTAssertThrowsError(
        try LocalWhisperTokenizer.load(modelFolder: folder, vocabularySize: 51865, documentsFolder: nil)
      ) { error in
        guard case LocalTranscriptionError.tokenizerUnavailable = error else {
          return XCTFail("Expected a tokenizer repair error, got \(error)")
        }
      }
    }

    assertRepairRequired()
    try Data(#"{"tokenizer_class":"WhisperTokenizer"}"#.utf8)
      .write(to: folder.appendingPathComponent("tokenizer_config.json"))
    // The dependency can trap on unsupported tokenizer factories and incomplete BPE models.
    try Data(#"{"pre_tokenizer":{"type":"Unknown"},"model":{"type":"BPE"}}"#.utf8)
      .write(to: folder.appendingPathComponent("tokenizer.json"))
    assertRepairRequired()
  }

  func testTurboUsesLargeV3TokenizerAndLegacyCacheLocation() throws {
    let name = LocalTranscriptionService.fastModelName
    let source = try XCTUnwrap(WhisperTokenizerSource.source(for: name))
    XCTAssertEqual(source.repository, "openai/whisper-large-v3")
    XCTAssertEqual(LocalWhisperTokenizer.vocabularySize(name), 51866)
    let documents = URL(fileURLWithPath: "/Documents")
    let paths = LocalWhisperTokenizer.folders(
      modelFolder: URL(fileURLWithPath: "/Whisper/\(name)"), documentsFolder: documents)
    XCTAssertTrue(paths.contains(
      documents.appendingPathComponent("huggingface/models/openai/whisper-large-v3", isDirectory: true)))
  }

  func testRenamedModelFindsTokenizerCacheFromCoreMLDimensions() throws {
    let folder = URL(fileURLWithPath: "/Whisper/My German Model")
    let documents = URL(fileURLWithPath: "/Documents")
    let paths = LocalWhisperTokenizer.folders(
      modelFolder: folder, vocabularySize: 51865, encoderSize: 768, documentsFolder: documents)
    XCTAssertTrue(paths.contains(
      documents.appendingPathComponent("huggingface/models/openai/whisper-small", isDirectory: true)))
    if case .tokenizerUnavailable(_, let repairable) = LocalWhisperTokenizer.unavailable(
      folder, vocabularySize: 51865, encoderSize: 768)
    {
      XCTAssertTrue(repairable)
    }

    let legacyLarge = LocalWhisperTokenizer.folders(
      modelFolder: folder, vocabularySize: 51865, encoderSize: 1280, documentsFolder: documents)
    XCTAssertTrue(legacyLarge.contains(
      documents.appendingPathComponent("huggingface/models/openai/whisper-large", isDirectory: true)))
  }

  func testTamperedDownloadCannotPublishEvenWithSuccessfulHTTPResponse() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = try XCTUnwrap(
      WhisperTokenizerSource.source(for: LocalTranscriptionService.recommendedFastModelName))
    do {
      try await source.download(into: folder) { url in
        XCTAssertEqual(url.host, "huggingface.co")
        XCTAssertTrue(url.path.contains("/resolve/\(source.revision)/"))
        return (Data("tampered".utf8), try XCTUnwrap(HTTPURLResponse(
          url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
      }
      XCTFail("Expected checksum validation error")
    } catch LocalTranscriptionError.tokenizerDownloadInvalid {
      XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }
  }
}
