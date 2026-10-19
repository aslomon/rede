import Foundation

struct LocalASRRouter: Sendable {
    typealias Selected = @Sendable (LocalASRSelection, URL, String, [String]) async throws -> String
    typealias Legacy = @Sendable (URL, String, String, [String]) async throws -> String
    typealias Verified = @Sendable (String) -> Bool
    private let selected: Selected
    private let legacy: Legacy
    private let verifiedLegacy: Verified

    init(selected: @escaping Selected, legacy: @escaping Legacy, verifiedLegacy: @escaping Verified) {
        self.selected = selected
        self.legacy = legacy
        self.verifiedLegacy = verifiedLegacy
    }

    func transcribe(selection: LocalASRSelection?, url: URL, language: String, terms: [String],
                    legacyModelName: String,
                    onFallback: @Sendable (LocalASRFailure) -> Void = { _ in }) async throws -> String {
        try Task.checkCancellation()
        guard let selection else { return try await legacy(url, language, legacyModelName, terms) }
        do {
            let text = try await selected(selection, url, language, terms)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw LocalASRFailure.noSpeech }
            return text
        } catch {
            if error is CancellationError || (error as? LocalASRFailure) == .cancelled
                || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                throw CancellationError()
            }
            guard verifiedLegacy(legacyModelName) else { throw error }
            onFallback(error as? LocalASRFailure ?? .engineFailed)
            try Task.checkCancellation()
            return try await legacy(url, language, legacyModelName, terms)
        }
    }
}
