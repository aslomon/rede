import XCTest

@testable import Rede

final class LlamaCppTokenizationTests: XCTestCase {
  func testServedCapacityIsReadFromActualServerProperties() throws {
    let data = Data(#"{"default_generation_settings":{"n_ctx":2048}}"#.utf8)
    XCTAssertEqual(try LlamaCppServerClient.decodeServedContext(data, requested: 4_096), 2_048)
  }

  func testServedCapacityRejectsMissingInvalidAndLargerValues() {
    for payload in [#"{}"#, #"{"default_generation_settings":{"n_ctx":0}}"#,
      #"{"default_generation_settings":{"n_ctx":8192}}"#] {
      XCTAssertThrowsError(try LlamaCppServerClient.decodeServedContext(
        Data(payload.utf8), requested: 4_096))
    }
  }

  func testTokenCountRejectsMalformedOrOversizedResult() throws {
    XCTAssertEqual(try LlamaCppServerClient.decodeTokenCount(
      Data(#"{"tokens":[1,2,3]}"#.utf8), limit: 10), 3)
    for payload in [#"{}"#, #"{"tokens":[]}"#, #"{"tokens":[1,-1]}"#,
      #"{"tokens":[1,2,3]}"#] {
      XCTAssertThrowsError(try LlamaCppServerClient.decodeTokenCount(
        Data(payload.utf8), limit: 2))
    }
  }

  func testChatCountsFormattedPromptBeforeCappingCompletion() async throws {
    let fixture = TokenizationFixture(tokenCount: 4_090)
    let client = fixture.client()
    let result = try await client.chatCompletion(modelID: "fixture", systemPrompt: "system",
      userText: "short", temperature: 0)
    XCTAssertEqual(result, "Hallo")
    XCTAssertEqual(fixture.paths, ["/apply-template", "/tokenize", "/v1/chat/completions"])
    XCTAssertEqual(fixture.requestedCompletion, 6)
  }

  func testInvalidTokenizerReplyPreventsCompletionRequest() async {
    let fixture = TokenizationFixture(tokenCount: 4_096)
    do {
      _ = try await fixture.client().chatCompletion(modelID: "fixture", systemPrompt: "system",
        userText: "short", temperature: 0)
      XCTFail("Expected overflow rejection")
    } catch {
      XCTAssertEqual(fixture.paths, ["/apply-template", "/tokenize"])
    }
  }
}

private final class TokenizationFixture: @unchecked Sendable {
  let token = "Bearer " + UUID().uuidString
  let tokenCount: Int
  var paths: [String] = []
  var requestedCompletion: Int?

  init(tokenCount: Int) { self.tokenCount = tokenCount }

  func client() -> LlamaCppServerClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [TokenizationURLProtocol.self]
    TokenizationURLProtocol.register(self)
    return LlamaCppServerClient(baseURL: URL(string: "http://127.0.0.1:49002")!,
      apiKey: String(token.dropFirst(7)), session: URLSession(configuration: configuration))
  }

  func response(for request: URLRequest) throws -> Data {
    let path = try XCTUnwrap(request.url).path
    paths.append(path)
    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), token)
    if path == "/apply-template" { return Data(#"{"prompt":"formatted"}"#.utf8) }
    if path == "/tokenize" {
      return try JSONSerialization.data(withJSONObject: ["tokens": Array(repeating: 1, count: tokenCount)])
    }
    let payload = try JSONSerialization.jsonObject(with: requestBody(request)) as? [String: Any]
    requestedCompletion = payload?["max_tokens"] as? Int
    return Data(#"{"choices":[{"message":{"content":"Hallo"}}]}"#.utf8)
  }

  private func requestBody(_ request: URLRequest) throws -> Data {
    if let body = request.httpBody { return body }
    let stream = try XCTUnwrap(request.httpBodyStream)
    stream.open()
    defer { stream.close() }
    var result = Data()
    var buffer = [UInt8](repeating: 0, count: 1_024)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: buffer.count)
      if count < 0 { throw try XCTUnwrap(stream.streamError) }
      if count == 0 { break }
      result.append(contentsOf: buffer.prefix(count))
      XCTAssertLessThan(result.count, 65_536)
    }
    return result
  }
}

private final class TokenizationURLProtocol: URLProtocol, @unchecked Sendable {
  private final class Registry: @unchecked Sendable {
    let lock = NSLock()
    var fixtures: [String: TokenizationFixture] = [:]
  }
  private static let registry = Registry()

  static func register(_ fixture: TokenizationFixture) {
    registry.lock.lock()
    registry.fixtures[fixture.token] = fixture
    registry.lock.unlock()
  }

  private static func fixture(for request: URLRequest) -> TokenizationFixture? {
    registry.lock.lock()
    defer { registry.lock.unlock() }
    return registry.fixtures[request.value(forHTTPHeaderField: "Authorization") ?? ""]
  }
  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    do {
      let data = try XCTUnwrap(Self.fixture(for: request)).response(for: request)
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
        headerFields: ["Content-Type": "application/json"])!
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch { client?.urlProtocol(self, didFailWithError: error) }
  }
  override func stopLoading() {}
}
