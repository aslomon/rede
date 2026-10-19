import Darwin
import Foundation

extension LlamaCppRuntimeService {
  static func bundledExecutableURL() throws -> URL {
    #if DEBUG
      if let override = ProcessInfo.processInfo.environment["REDE_LLAMA_SERVER"],
        !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return try validatedExecutableURL(URL(fileURLWithPath: override))
      }
    #endif

    let bundleURL = Bundle.main.bundleURL
    let candidate =
      bundleURL
      .appendingPathComponent("Contents", isDirectory: true)
      .appendingPathComponent("Helpers", isDirectory: true)
      .appendingPathComponent("llama-server", isDirectory: false)
    return try validatedExecutableURL(candidate)
  }

  static func executableURLOverride(_ url: URL) -> URL {
    url
  }

  static func launchArguments(
    modelURL: URL,
    port: Int,
    alias: String,
    contextSize: Int,
    apiKey: String,
    embedding: Bool = false
  ) -> [String] {
    var arguments = [
      "--host", "127.0.0.1",
      "--port", "\(port)",
      "--model", modelURL.path,
      "--alias", alias,
      "--ctx-size", "\(contextSize)",
      "--api-key", apiKey,
      "--no-webui",
      "--log-disable",
      "--cache-prompt",
      "-np", "1",
      "--reasoning", "off",
      "--reasoning-budget", "0",
      "-ngl", "99",
      "-fa", "on"
    ]
    if embedding {
      // nomic-embed-text-v1.5 is mean-pooled; enable the embeddings endpoint explicitly.
      arguments += ["--embedding", "--pooling", "mean"]
    }
    return arguments
  }

  static func findFreeLocalPort() throws -> Int {
    for _ in 0..<100 {
      let port = Int.random(in: 49152...65535)
      if portIsAvailable(port) { return port }
    }
    throw RuntimeError.processLaunchFailed("Kein freier lokaler Port gefunden.")
  }

  static func validatedExecutableURL(_ url: URL) throws -> URL {
    guard FileManager.default.fileExists(atPath: url.path) else {
      throw RuntimeError.helperMissing
    }
    guard FileManager.default.isExecutableFile(atPath: url.path) else {
      throw RuntimeError.helperNotExecutable
    }
    return url
  }

  static func sanitizedEnvironment() -> [String: String] {
    ProcessInfo.processInfo.environment.filter { key, _ in
      !key.hasPrefix("DYLD_")
    }
  }

  static func roleLabel(embedding: Bool) -> String {
    embedding ? "embedding" : "rewrite"
  }

  private static func portIsAvailable(_ port: Int) -> Bool {
    let descriptor = socket(AF_INET, SOCK_STREAM, 0)
    guard descriptor >= 0 else { return false }
    defer { close(descriptor) }

    var value: Int32 = 1
    setsockopt(
      descriptor,
      SOL_SOCKET,
      SO_REUSEADDR,
      &value,
      socklen_t(MemoryLayout<Int32>.size)
    )

    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = in_port_t(port).bigEndian
    address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    let result = withUnsafePointer(to: &address) { pointer in
      pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
        bind(descriptor, socketAddress, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    return result == 0
  }

  static func parseListeningPIDs(_ output: String) -> Set<Int32> {
    Set(
      output
        .split(whereSeparator: \.isNewline)
        .compactMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    )
  }

  static func listeningPIDs(for port: Int) -> Set<Int32> {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
    process.arguments = ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-t"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = Pipe()

    do {
      try process.run()
      process.waitUntilExit()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      return parseListeningPIDs(String(data: data, encoding: .utf8) ?? "")
    } catch {
      return []
    }
  }
}
