import Foundation

protocol LocalASRServicing: Sendable {
    func readiness(_ selection: LocalASRSelection?, language: String) async -> LocalASRReadiness
    func prepare(_ selection: LocalASRSelection, language: String,
                 onProgress: @escaping LocalASRDownloadService.Progress) async throws
    func verifyInstalled(_ selection: LocalASRSelection, language: String) async throws
    func remove(_ selection: LocalASRSelection) async throws
}

extension LocalASRServicing {
    func verifyInstalled(_ selection: LocalASRSelection, language: String) async throws {
        throw LocalASRFailure.notVerified
    }
}

actor LocalASRService: LocalASRServicing {
    static let shared = LocalASRService()
    private let store: LocalASRStore
    private var engines: [LocalASRSelection: any LocalASREngine] = [:]

    init(store: LocalASRStore = .default) { self.store = store }

    func readiness(_ selection: LocalASRSelection?, language: String = "de") async -> LocalASRReadiness {
        guard let selection, let engine = try? engine(for: selection) else { return .init(state: .unavailable) }
        return await engine.readiness(.init(language: language))
    }

    func prepare(_ selection: LocalASRSelection, language: String = "de",
                 onProgress: @escaping LocalASRDownloadService.Progress = { _ in }) async throws {
        try Task.checkCancellation()
        guard let model = LocalASRCatalog.model(for: selection) else { throw LocalASRFailure.unsupported }
        if model.kind == .downloaded {
            try await LocalASRDownloadService(store: store).download(model, onProgress: onProgress)
        } else {
            #if canImport(Speech)
            if #available(macOS 26, *) { try await AppleSpeechAssetService.prepare(language: language) } else {
                throw LocalASRFailure.unsupported
            }
            #else
            throw LocalASRFailure.unsupported
            #endif
        }
        try Task.checkCancellation()
        try await engine(for: selection).prepare(.init(language: language))
        try Task.checkCancellation()
    }

    func verifyInstalled(_ selection: LocalASRSelection, language: String = "de") async throws {
        try Task.checkCancellation()
        let engine = try engine(for: selection)
        try await LocalASROfflineVerification.verify(engine: engine, configuration: .init(language: language))
    }

    func transcribeFile(selection: LocalASRSelection, url: URL, language: String,
                        terms: [String]) async throws -> String {
        let state = await readiness(selection, language: language)
        if state.state == .notVerified { try await verifyInstalled(selection, language: language) }
        if state.state == .needsDownload { throw LocalASRFailure.assetsMissing }
        if state.state == .unavailable { throw LocalASRFailure.unsupported }
        guard await readiness(selection, language: language).canTranscribe else { throw LocalASRFailure.notVerified }
        try Task.checkCancellation()
        return try await engine(for: selection).transcribeFile(url: url, language: language, terms: terms)
    }

    func makeLiveStream(selection: LocalASRSelection,
                        configuration: LocalASRConfiguration) async throws -> any LocalASRLiveStream {
        guard await readiness(selection, language: configuration.language).canTranscribe else {
            throw LocalASRFailure.notVerified
        }
        try Task.checkCancellation()
        return try await engine(for: selection).makeLiveStream(configuration)
    }

    func remove(_ selection: LocalASRSelection) throws {
        guard let model = LocalASRCatalog.model(for: selection), model.kind == .downloaded else {
            throw LocalASRFailure.unsupported
        }
        try store.remove(model)
        engines[selection] = nil
    }

    private func engine(for selection: LocalASRSelection) throws -> any LocalASREngine {
        if let engine = engines[selection] { return engine }
        guard LocalASRCatalog.model(for: selection) != nil else { throw LocalASRFailure.unsupported }
        let engine: any LocalASREngine
        if selection == .moonshineGermanSmall { engine = MoonshineEngine(store: store) } else {
            #if canImport(Speech)
            if #available(macOS 26, *) { engine = AppleSpeechEngine(store: store) } else {
                throw LocalASRFailure.unsupported
            }
            #else
            throw LocalASRFailure.unsupported
            #endif
        }
        engines[selection] = engine
        return engine
    }
}
