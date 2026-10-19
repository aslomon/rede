import Foundation
#if canImport(Speech)
import Speech

/// Explicit model preparation only. Recognition never calls this service or fetches assets.
@available(macOS 26, *)
enum AppleSpeechAssetService {
    static func prepare(language: String) async throws {
        try Task.checkCancellation()
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)) else {
            throw LocalASRFailure.unsupported
        }
        let module = AppleSpeechEngine.module(locale)
        if await AssetInventory.status(forModules: [module]) != .installed,
           let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }
        try Task.checkCancellation()
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            throw LocalASRFailure.assetsMissing
        }
    }
}
#endif
