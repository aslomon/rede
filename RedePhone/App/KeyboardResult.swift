import Foundation

enum KeyboardResult {
    static func make(_ words: String, status: VoiceStatus, settings: WritingPreferences,
                     cloud: CloudPermit?, field: WritingDestination) async throws -> VoiceStatus {
        let writer = KeyboardWriter(instructions: ModeInstructions(settings.instructions),
                                    style: cloud == nil ? settings.authorStyle : "", cloud: cloud, field: field)
        return try await writer.apply(words, mode: status.mode, variants: status.wantsVariants == true)
    }
}
