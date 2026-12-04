import XCTest

@testable import Rede

final class TranscriptionFallbackTests: XCTestCase {
  private final class State: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var allowed = true
    func next() -> Int { lock.lock(); defer { lock.unlock() }; count += 1; return count }
    func block() { lock.lock(); defer { lock.unlock() }; allowed = false }
    func isAllowed() -> Bool { lock.lock(); defer { lock.unlock() }; return allowed }
    func attempts() -> Int { lock.lock(); defer { lock.unlock() }; return count }
  }

  private func audioFile() throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("rede-fallback-test-\(UUID().uuidString).m4a")
    try Data([1, 2, 3]).write(to: url)
    return url
  }

  private func reply(_ request: URLRequest, status: Int, payload: String) throws -> (Data, URLResponse) {
    (Data(payload.utf8), try XCTUnwrap(HTTPURLResponse(url: XCTUnwrap(request.url), statusCode: status,
      httpVersion: nil, headerFields: nil)))
  }

  func testUnavailableModelRetriesLegacyWireShapeOnce() async throws {
    let errors = [
      (404, #"{"error":{"code":"model_not_found"}}"#),
      (400, #"{"error":{"code":"model_not_found"}}"#)
    ]
    for (status, payload) in errors {
      let state = State()
      let url = try audioFile()
      let text = try await TranscriptionService.transcribe(audioURL: url,
        customTerms: ["rede"], language: "de", apiKey: "fixture", transport: { request in
          let body = try XCTUnwrap(String(data: XCTUnwrap(request.httpBody), encoding: .utf8))
          if state.next() == 1 { return try self.reply(request, status: status, payload: payload) }
          XCTAssertTrue(body.contains("name=\"model\"\r\n\r\nwhisper-1\r\n"))
          XCTAssertTrue(body.contains("name=\"response_format\"\r\n\r\ntext\r\n"))
          XCTAssertTrue(body.contains("name=\"language\"\r\n\r\nde\r\n"))
          XCTAssertTrue(body.contains("name=\"prompt\""))
          XCTAssertTrue(body.contains("rede"))
          XCTAssertFalse(body.contains("name=\"keywords[]\""))
          XCTAssertFalse(body.contains("name=\"languages[]\""))
          XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "text/plain")
          return try self.reply(request, status: 200, payload: "  Hallo  ")
        })
      XCTAssertEqual(text, "Hallo")
      XCTAssertEqual(state.attempts(), 2)
      XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
  }

  func testUnsupportedHintRetriesCurrentModelKeepingOtherHint() async throws {
    let errors = [
      ("keywords", #"{"error":{"code":"unsupported_parameter","param":"keywords[]"}}"#),
      ("languages", #"{"error":{"message":"Unknown parameter: languages[]"}}"#)
    ]
    for (rejected, payload) in errors {
      let state = State(), url = try audioFile()
      let text = try await TranscriptionService.transcribe(audioURL: url, customTerms: ["rede"],
        language: "de", apiKey: "fixture", transport: { request in
          if state.next() == 1 { return try self.reply(request, status: 400, payload: payload) }
          let body = try XCTUnwrap(String(data: XCTUnwrap(request.httpBody), encoding: .utf8))
          XCTAssertTrue(body.contains("gpt-transcribe"))
          XCTAssertEqual(body.contains("keywords[]"), rejected != "keywords")
          XCTAssertEqual(body.contains("languages[]"), rejected != "languages")
          return try self.reply(request, status: 200, payload: #"{"text":"Hallo"}"#)
        })
      XCTAssertEqual(text, "Hallo")
      XCTAssertEqual(state.attempts(), 2)
      XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
  }

  func testDistinctHintRejectionsAndModelFailureEachRetryJustOnce() async throws {
    let state = State(), url = try audioFile()
    let text = try await TranscriptionService.transcribe(audioURL: url, customTerms: ["rede"],
      language: "de", apiKey: "fixture", transport: { request in
        let body = try XCTUnwrap(String(data: XCTUnwrap(request.httpBody), encoding: .utf8))
        switch state.next() {
        case 1:
          return try self.reply(request, status: 400,
            payload: #"{"error":{"code":"unsupported_parameter","param":"keywords[]"}}"#)
        case 2:
          XCTAssertFalse(body.contains("keywords[]"))
          XCTAssertTrue(body.contains("languages[]"))
          return try self.reply(request, status: 400,
            payload: #"{"error":{"code":"unsupported_parameter","param":"languages[]"}}"#)
        case 3:
          XCTAssertFalse(body.contains("keywords[]"))
          XCTAssertFalse(body.contains("languages[]"))
          return try self.reply(request, status: 404, payload: #"{"error":{"code":"model_not_found"}}"#)
        default:
          XCTAssertTrue(body.contains("whisper-1"))
          return try self.reply(request, status: 200, payload: "Hallo")
        }
      })
    XCTAssertEqual(text, "Hallo")
    XCTAssertEqual(state.attempts(), 4)
  }

  func testRetriesReuseTheOriginalPreparedAudio() async throws {
    let state = State(), url = try audioFile()
    let text = try await TranscriptionService.transcribe(audioURL: url, language: "de",
      apiKey: "fixture", transport: { request in
        let body = try XCTUnwrap(request.httpBody)
        XCTAssertNotNil(body.range(of: Data([1, 2, 3])))
        if state.next() == 1 {
          try FileManager.default.removeItem(at: url)
          return try self.reply(request, status: 400,
            payload: #"{"error":{"code":"unsupported_parameter","param":"languages[]"}}"#)
        }
        return try self.reply(request, status: 200, payload: #"{"text":"Hallo"}"#)
      })
    XCTAssertEqual(text, "Hallo")
    XCTAssertEqual(state.attempts(), 2)
  }

  func testPolicyChangePreventsHintRetryAndKeyLookup() async throws {
    let state = State(), url = try audioFile()
    do {
      _ = try await TranscriptionService.transcribe(audioURL: url, language: "de",
        apiKeyProvider: {
          XCTAssertTrue(state.isAllowed())
          return "fixture"
        }, isRemoteAllowed: { state.isAllowed() }, transport: { request in
          _ = state.next()
          state.block()
          return try self.reply(request, status: 400,
            payload: #"{"error":{"code":"unsupported_parameter","param":"languages[]"} }"#)
        })
      XCTFail("Expected policy block")
    } catch is OpenAIRemotePolicyError { }
    XCTAssertEqual(state.attempts(), 1)
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
  }

  func testRepeatedRejectedHintDoesNotTriggerMoreRetries() async throws {
    let state = State(), url = try audioFile()
    do {
      _ = try await TranscriptionService.transcribe(audioURL: url, language: "de",
        apiKey: "fixture", transport: { request in
          _ = state.next()
          return try self.reply(request, status: 400,
            payload: #"{"error":{"code":"unsupported_parameter","param":"languages[]"}}"#)
        })
      XCTFail("Expected repeated rejection to fail")
    } catch TranscriptionError.apiError { }
    XCTAssertEqual(state.attempts(), 2)
  }

  func testPolicyChangeDuringCredentialLookupPreventsUpload() async throws {
    let state = State(), url = try audioFile()
    do {
      _ = try await TranscriptionService.transcribe(audioURL: url,
        apiKeyProvider: {
          state.block()
          return "fixture"
        }, isRemoteAllowed: { state.isAllowed() }, transport: { _ in
          XCTFail("Unexpected upload after policy change")
          throw URLError(.unknown)
        })
      XCTFail("Expected policy block")
    } catch is OpenAIRemotePolicyError { }
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
  }

  func testGeneralErrorsNeverRetryOrAcceptRawResponse() async throws {
    for status in [400, 401, 403, 404, 429, 500] {
      let state = State()
      let url = try audioFile()
      do {
        _ = try await TranscriptionService.transcribe(audioURL: url, apiKey: "fixture",
          transport: { request in
            _ = state.next()
            return try self.reply(request, status: status,
              payload: #"{"error":{"message":"Request failed"}}"#)
          })
        XCTFail("Expected failure")
      } catch TranscriptionError.apiError { }
      XCTAssertEqual(state.attempts(), 1)
    }
  }

  func testLegacyFailureExhaustsSharedRetryBudget() async throws {
    let state = State()
    let url = try audioFile()
    do {
      _ = try await TranscriptionService.transcribe(audioURL: url, apiKey: "fixture",
        transport: { request in
          _ = state.next()
          return try self.reply(request, status: 404, payload: #"{"error":{"code":"model_not_found"}}"#)
        })
      XCTFail("Expected legacy failure")
    } catch TranscriptionError.apiError { }
    XCTAssertEqual(state.attempts(), 2)
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
  }

  func testRemoteGateBlocksInitialAndFallbackAttempts() async throws {
    for initiallyAllowed in [false, true] {
      let state = State()
      if !initiallyAllowed { state.block() }
      let url = try audioFile()
      do {
        _ = try await TranscriptionService.transcribe(audioURL: url, apiKey: "fixture",
          isRemoteAllowed: { state.isAllowed() }, transport: { request in
            _ = state.next()
            state.block()
            return try self.reply(request, status: 404, payload: #"{"error":{"code":"model_not_found"}}"#)
          })
        XCTFail("Expected remote block")
      } catch let error as OpenAIRemotePolicyError {
        XCTAssertEqual(error, .remoteNotAllowed)
      }
      XCTAssertEqual(state.attempts(), initiallyAllowed ? 1 : 0)
      XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
  }

  func testCancellationBeforeLegacyFallbackDoesNotUploadAgain() async throws {
    let state = State()
    let url = try audioFile()
    let task = Task {
      try await TranscriptionService.transcribe(audioURL: url, apiKey: "fixture",
        transport: { request in
          _ = state.next()
          withUnsafeCurrentTask { $0?.cancel() }
          return try self.reply(request, status: 404, payload: #"{"error":{"code":"model_not_found"}}"#)
        })
    }
    do { _ = try await task.value; XCTFail("Expected cancellation") } catch is CancellationError { }
    XCTAssertEqual(state.attempts(), 1)
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
  }

  func testProductionEntryPointBlocksAndCleansAudioBeforeCredentialLookup() async throws {
    let url = try audioFile()
    do {
      _ = try await TranscriptionService.transcribe(audioURL: url, isRemoteAllowed: { false })
      XCTFail("Expected policy block")
    } catch is OpenAIRemotePolicyError { }
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
  }

}
