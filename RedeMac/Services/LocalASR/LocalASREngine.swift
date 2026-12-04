import Foundation

struct LocalASRSelection: Codable, Equatable, Hashable, Sendable {
    let engineID: String
    let modelID: String
    let version: String

    static let appleSpeech = Self(engineID: "apple-speech", modelID: "speech-transcriber", version: "os-managed")
    static let moonshineGermanSmall = Self(engineID: "moonshine", modelID: "small-streaming-de", version: "2026-08-24")
}

enum LocalASRFailure: Error, Equatable, Sendable {
    case unsupported, assetsMissing, notVerified, integrity, invalidAudio, noSpeech
    case engineFailed, overflow, timeout, cancelled, downloadStatus(Int)
}

struct LocalASRReadiness: Equatable, Sendable {
    enum State: Equatable, Sendable { case ready, needsDownload, notVerified, unavailable }
    let state: State
    var finalTextTrusted = false
    var canTranscribe: Bool { state == .ready }
}

struct LocalASRConfiguration: Equatable, Sendable {
    var language = "de"
    var terms: [String] = []
}

struct LocalASRAudioChunk: Sendable {
    let samples: [Float]
    let sampleRate: Int
    var duration: TimeInterval { Double(samples.count) / Double(sampleRate) }
}

enum LocalASREvent: Equatable, Sendable {
    case partial(String)
    case final(String)
}

protocol LocalASRLiveStream: Sendable {
    var events: AsyncThrowingStream<LocalASREvent, Error> { get }
    func feed(_ chunk: LocalASRAudioChunk) async throws
    func finish() async throws -> String
    func cancel() async
}

protocol LocalASREngine: Sendable {
    func readiness(_ configuration: LocalASRConfiguration) async -> LocalASRReadiness
    func prepare(_ configuration: LocalASRConfiguration) async throws
    func transcribeFile(url: URL, language: String, terms: [String]) async throws -> String
    func makeLiveStream(_ configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream
    func transcribeVerifiedFile(url: URL, language: String, terms: [String]) async throws -> String
    func makeVerifiedLiveStream(_ configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream
}

extension LocalASREngine {
    func transcribeVerifiedFile(url: URL, language: String, terms: [String]) async throws -> String {
        try await LocalASROfflineVerification.verify(engine: self, configuration: .init(language: language))
        try Task.checkCancellation()
        return try await transcribeFile(url: url, language: language, terms: terms)
    }

    func makeVerifiedLiveStream(_ configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream {
        guard await readiness(configuration).canTranscribe else { throw LocalASRFailure.notVerified }
        try Task.checkCancellation()
        return try await makeLiveStream(configuration)
    }
}

enum LocalLiveAvailability: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        case featureOff, remoteBackend, engineNotInstalled, notVerified, unsupported, noMicrophone
    }
    case available
    case unavailable(Reason)

    static func resolve(featureEnabled: Bool, backendIsLocal: Bool,
                        readiness: LocalASRReadiness, microphoneAuthorized: Bool) -> Self {
        guard featureEnabled else { return .unavailable(.featureOff) }
        guard backendIsLocal else { return .unavailable(.remoteBackend) }
        switch readiness.state {
        case .needsDownload: return .unavailable(.engineNotInstalled)
        case .notVerified: return .unavailable(.notVerified)
        case .unavailable: return .unavailable(.unsupported)
        case .ready: return microphoneAuthorized ? .available : .unavailable(.noMicrophone)
        }
    }
}
