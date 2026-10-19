import Darwin
import XCTest

@testable import Rede

final class LlamaCppRuntimeTests: XCTestCase {
  func testLaunchArgumentsBindOnlyToLocalhost() throws {
    let binaryURL = URL(fileURLWithPath: "/tmp/llama-server")
    let modelURL = URL(fileURLWithPath: "/tmp/model.gguf")

    let arguments = LlamaCppRuntimeService.launchArguments(
      modelURL: modelURL,
      port: 49123,
      alias: "notabene-local",
      contextSize: 4096,
      apiKey: "token"
    )

    XCTAssertTrue(arguments.contains("--host"))
    XCTAssertTrue(arguments.contains("127.0.0.1"))
    XCTAssertFalse(arguments.contains("0.0.0.0"))
    XCTAssertTrue(arguments.contains("--api-key"))
    XCTAssertTrue(arguments.contains("token"))
    XCTAssertTrue(arguments.contains("--cache-prompt"))
    XCTAssertTrue(arguments.contains("-np"))
    XCTAssertTrue(arguments.contains("1"))
    XCTAssertTrue(arguments.contains("--reasoning"))
    XCTAssertTrue(arguments.contains("off"))
    XCTAssertTrue(arguments.contains("--reasoning-budget"))
    XCTAssertTrue(arguments.contains("0"))
    XCTAssertTrue(arguments.contains("-ngl"))
    XCTAssertTrue(arguments.contains("99"))
    XCTAssertTrue(arguments.contains("-fa"))
    XCTAssertTrue(arguments.contains("on"))
    XCTAssertEqual(LlamaCppRuntimeService.executableURLOverride(binaryURL), binaryURL)
  }

  func testFreePortSelectionAvoidsPrivilegedPorts() throws {
    let port = try LlamaCppRuntimeService.findFreeLocalPort()

    XCTAssertGreaterThanOrEqual(port, 49152)
    XCTAssertLessThanOrEqual(port, 65535)
  }

  func testStopWithoutRunningProcessIsIdempotent() async throws {
    let runtime = LlamaCppRuntimeService()

    try await runtime.stop()
    try await runtime.stop()
  }

  func testCachedLookupsDoNotStartColdServerOrRequireInstalledModel() async {
    let runtime = LlamaCppRuntimeService(store: LlamaCppModelStore(
      rootDirectory: URL(fileURLWithPath: "/nonexistent/rede-cold-cache-fixture")))
    let client = await runtime.cachedEmbeddingClient(for: "custom-embedding")
    let limit = await runtime.contextTokenLimit(for: "custom-chat")
    let budget = await runtime.contextBudget(for: "custom-chat")
    XCTAssertNil(client)
    XCTAssertNil(limit)
    XCTAssertNil(budget)
    XCTAssertFalse(FileManager.default.fileExists(atPath: "/nonexistent/rede-cold-cache-fixture"))
  }

  func testListeningPIDParserIgnoresInvalidLines() {
    XCTAssertEqual(
      LlamaCppRuntimeService.parseListeningPIDs("123\nnot-a-pid\n456\n"),
      Set([123, 456])
    )
  }

  func testConcurrentUnhealthyWarmEmbeddingUsesOneReplacementServer() async throws {
    let fixture = try EmbeddingRestartFixture()
    let oldOverride = getenv("REDE_LLAMA_SERVER").map { String(cString: $0) }
    setenv("REDE_LLAMA_SERVER", fixture.helper.path, 1)
    defer {
      if let oldOverride { setenv("REDE_LLAMA_SERVER", oldOverride, 1) } else {
        unsetenv("REDE_LLAMA_SERVER")
      }
      fixture.terminateOwnedProcesses()
    }
    let runtime = LlamaCppRuntimeService(store: fixture.store)
    let initial = try await runtime.embeddingClient(for: "fixture-embedding")
    let port = try XCTUnwrap(initial.baseURL.port)
    let pid = try XCTUnwrap(LlamaCppRuntimeService.listeningPIDs(for: port).first)
    try String(pid).write(to: fixture.unhealthyPID, atomically: true, encoding: .utf8)
    async let first = runtime.embeddingClient(for: "fixture-embedding")
    async let second = runtime.embeddingClient(for: "fixture-embedding")
    let (one, two) = try await (first, second)
    XCTAssertEqual(one.baseURL, two.baseURL)
    XCTAssertNotEqual(one.baseURL, initial.baseURL)
    XCTAssertEqual(fixture.recordedPIDs.count, 2)
    try await runtime.stop()
  }
}

private struct EmbeddingRestartFixture {
  let helper: URL
  let store: LlamaCppModelStore
  let unhealthyPID: URL
  let launchedPIDs: URL

  var recordedPIDs: [Int32] {
    let text = (try? String(contentsOf: launchedPIDs, encoding: .utf8)) ?? ""
    return text.split(whereSeparator: \.isNewline).compactMap { Int32($0) }
  }

  init() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    store = LlamaCppModelStore(rootDirectory: root)
    try store.ensureRootExists()
    helper = root.appendingPathComponent("helper.py")
    unhealthyPID = root.appendingPathComponent("unhealthy-pid.txt")
    launchedPIDs = root.appendingPathComponent("launched-pids.txt")
    let model = root.appendingPathComponent("fixture.gguf")
    try Data([0]).write(to: model)
    try store.writeManifest(modelID: "fixture-embedding", fileName: "fixture.gguf",
      sha256: "fixture", fileURL: model)
    let script = try Self.script(unhealthyPID: unhealthyPID, launchedPIDs: launchedPIDs)
    try script.write(to: helper, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
  }

  func terminateOwnedProcesses() {
    for pid in recordedPIDs { kill(pid, SIGTERM) }
  }

  private static func script(unhealthyPID: URL, launchedPIDs: URL) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .withoutEscapingSlashes
    let unhealthyPath = try XCTUnwrap(String(data: encoder.encode(unhealthyPID.path), encoding: .utf8))
    let launchedPath = try XCTUnwrap(String(data: encoder.encode(launchedPIDs.path), encoding: .utf8))
    return """
    #!/usr/bin/python3
    import http.server,json,os,pathlib,sys
    args=sys.argv[1:]
    port=int(args[args.index('--port')+1]); key=args[args.index('--api-key')+1]
    unhealthy=pathlib.Path(\(unhealthyPath))
    with open(\(launchedPath),'a') as log: log.write(str(os.getpid())+'\\n')
    class Handler(http.server.BaseHTTPRequestHandler):
      def log_message(self,*args): pass
      def do_GET(self):
        if self.path!='/health' and self.headers.get('Authorization')!='Bearer '+key:
          self.send_response(401);self.end_headers();return
        bad=unhealthy.exists() and unhealthy.read_text()==str(os.getpid())
        status=503 if self.path=='/health' and bad else 200
        data=({'status':'loading' if bad else 'ok'} if self.path=='/health'
              else {'default_generation_settings':{'n_ctx':2048}})
        self.send_response(status);self.end_headers();self.wfile.write(json.dumps(data).encode())
    http.server.ThreadingHTTPServer(('127.0.0.1',port),Handler).serve_forever()
    """
  }
}
