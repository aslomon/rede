import Foundation

/// A protected, expiring summary. It contains only preset directions and structural
/// hints. Never publish saved phrases, the user's name or free-form notes here.
struct RhythmGuide: Codable, Equatable {
    enum Tone: String, Codable, CaseIterable {
        case natural = "wie gewohnt"
        case polite = "höflich"
        case concise = "direkt"
        case informal = "locker"

        var direction: String {
            switch self {
            case .natural: ""
            case .polite: "Schreibe höflich und zugewandt, ohne Floskeln. Behalte Du oder Sie bei."
            case .concise: "Schreibe knapp und direkt, ohne Informationen wegzulassen."
            case .informal: "Formuliere locker und persönlich, ohne eine Anrede zu erfinden."
            }
        }
    }

    var pattern = ""
    var expires = Date.distantPast
    var tone = Tone.natural

    var instruction: String {
        let learned = expires > Date() ? pattern : ""
        let preference = tone.direction.isEmpty ? "" :
            "Bei der Tonwahl gilt vor dem erlernten Stil: \(tone.direction) Aktuelle Wünsche haben Vorrang."
        return [learned, preference].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static var current: String {
        let value: Self? = VoiceLink.read(.rhythm)
        return value?.instruction ?? ""
    }
}
