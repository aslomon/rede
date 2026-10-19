import Foundation
#if canImport(Speech)
import Speech

@available(macOS 26, *)
actor AppleSpeechEngine: LocalASREngine {
    private let store: LocalASRStore
    private let model = LocalASRCatalog.appleSpeech
    init(store: LocalASRStore = .default) { self.store = store }

    func readiness(_ configuration: LocalASRConfiguration) async -> LocalASRReadiness {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(
                equivalentTo: Locale(identifier: configuration.language)) else {
            return .init(state: .unavailable)
        }
        let module = Self.module(locale)
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            return .init(state: .needsDownload)
        }
        guard let record = try? store.verification(for: model, build: LocalASRBuild.current) else {
            return .init(state: .notVerified)
        }
        return .init(state: .ready, finalTextTrusted: record.finalTextTrusted)
    }

    func prepare(_ configuration: LocalASRConfiguration) async throws {
        let stream = try await makeLiveStream(configuration)
        await stream.cancel()
        try store.markVerified(model, build: LocalASRBuild.current,
                               finalTextTrusted: LocalASRQuality.appleFinalTextTrusted)
    }

    func makeLiveStream(_ configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream {
        try Task.checkCancellation()
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(
                equivalentTo: Locale(identifier: configuration.language)) else {
            throw LocalASRFailure.unsupported
        }
        let module = Self.module(locale)
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            throw LocalASRFailure.assetsMissing
        }
        return try await AppleSpeechStream(module: module, terms: configuration.terms)
    }

    func transcribeFile(url: URL, language: String, terms: [String]) async throws -> String {
        let stream = try await makeLiveStream(.init(language: language, terms: terms))
        return try await LocalASRAudioFile.replay(url, into: stream)
    }

    static func module(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [],
                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
    }
}
#endif
