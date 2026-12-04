import AVFoundation
import Foundation
import XCTest

@testable import Rede

final class AudioFileTranscriptionTests: XCTestCase {
  private func audioFile(bytes: Data, extension fileExtension: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("rede-\(UUID())-ä \"private\"")
      .appendingPathExtension(fileExtension)
    try bytes.write(to: url)
    return url
  }

  private func wave() -> Data {
    // Mono signed 16-bit PCM, 8 kHz, 800 samples.
    Data([82, 73, 70, 70, 100, 6, 0, 0, 87, 65, 86, 69, 102, 109, 116, 32,
      16, 0, 0, 0, 1, 0, 1, 0, 64, 31, 0, 0, 128, 62, 0, 0, 2, 0, 16, 0,
      100, 97, 116, 97, 64, 6, 0, 0]) + Data(repeating: 0, count: 1600)
  }

  func testExportsOwnedAudioAndKeepsOriginalIntact() async throws {
    let source = try audioFile(bytes: wave(), extension: "wav")
    defer { try? FileManager.default.removeItem(at: source) }
    let staging = try await AudioFileTranscription.withPreparedAudio(
      source: .file(source), enforceOnlineLimit: true
    ) { prepared in
      XCTAssertNotEqual(prepared, source)
      XCTAssertEqual(prepared.lastPathComponent, "audio.m4a")
      XCTAssertGreaterThan(try Data(contentsOf: prepared).count, 0)
      let folder = prepared.deletingLastPathComponent()
      let permissions = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions]
      XCTAssertEqual(permissions as? Int, 0o700)
      try FileManager.default.removeItem(at: prepared)
      return folder
    }
    XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
    XCTAssertEqual(try Data(contentsOf: source), wave())
  }

  func testInMemoryAudioWorksWithoutAFileExtension() async throws {
    let count = try await AudioFileTranscription.withPreparedAudio(
      source: .bytes(wave()), enforceOnlineLimit: true
    ) { try Data(contentsOf: $0).count }
    XCTAssertGreaterThan(count, 0)
  }

  func testLocalInputKeepsDecodedAudioInPCMDespiteMisleadingExtension() async throws {
    let source = try audioFile(bytes: wave(), extension: "unknown")
    defer { try? FileManager.default.removeItem(at: source) }
    try await AudioFileTranscription.withPreparedAudio(
      source: .file(source), enforceOnlineLimit: false
    ) { prepared in
      let file = try AVAudioFile(forReading: prepared)
      XCTAssertEqual(prepared.lastPathComponent, "audio.caf")
      XCTAssertEqual(file.fileFormat.streamDescription.pointee.mFormatID, kAudioFormatLinearPCM)
      XCTAssertEqual(file.length, 800)
    }
  }

  func testRejectsFakeAudioAndPreservesOriginal() async throws {
    let bytes = Data("private text".utf8)
    let source = try audioFile(bytes: bytes, extension: "m4a")
    defer { try? FileManager.default.removeItem(at: source) }
    do {
      _ = try await AudioFileTranscription.withPreparedAudio(
        source: .file(source), enforceOnlineLimit: false
      ) { _ in XCTFail("Invalid audio reached transcription") }
      XCTFail("Expected invalid audio")
    } catch AudioFileTranscriptionError.invalidAudio { }
    XCTAssertEqual(try Data(contentsOf: source), bytes)
  }

  func testFailureAndCancellationCleanExport() async throws {
    for cancel in [false, true] {
      let source = try audioFile(bytes: wave(), extension: "wav")
      defer { try? FileManager.default.removeItem(at: source) }
      let capturedURL = CapturedURL()
      let task = Task {
        try await AudioFileTranscription.withPreparedAudio(
          source: .file(source), enforceOnlineLimit: false
        ) { prepared in
          await capturedURL.save(prepared)
          if cancel {
            withUnsafeCurrentTask { $0?.cancel() }
            return
          }
          throw URLError(.notConnectedToInternet)
        }
      }
      do {
        try await task.value
        XCTFail("Expected failure")
      } catch is CancellationError {
        XCTAssertTrue(cancel)
      } catch let error as URLError {
        XCTAssertFalse(cancel)
        XCTAssertEqual(error.code, .notConnectedToInternet)
      }
      let value = await capturedURL.value
      let prepared = try XCTUnwrap(value)
      XCTAssertFalse(FileManager.default.fileExists(atPath: prepared.deletingLastPathComponent().path))
      XCTAssertEqual(try Data(contentsOf: source), wave())
    }
  }

  private actor CapturedURL {
    private(set) var value: URL?
    func save(_ url: URL) { value = url }
  }
}
