import Foundation

enum SpeechVersion: String, Codable, CaseIterable {
    case first, second, original

    var title: String {
        switch self {
        case .first: "1"
        case .second: "2"
        case .original: "original"
        }
    }
}

/// The host is the only publisher. The keyboard can only send a session-bound control.
struct VoiceStatus: Codable, Equatable {
    enum Phase: String, Codable { case off, ready, listening, finishing, result, returned, failed }
    var session = UUID()
    var request: UUID?
    var buffering: UUID?
    var phase = Phase.off
    var text = ""
    var original: String?
    var alternate: String?
    var wantsVariants: Bool?
    var level: CGFloat?
    var notice: String?

    func value(for version: SpeechVersion?) -> String {
        switch version {
        case .original: original ?? text
        case .second: alternate ?? text
        default: text
        }
    }
    var mode: WritingMode = .dictation
    var expires = Date.distantPast
    var heartbeat = Date.distantPast
    var startedAt: Date?

    var current: Bool {
        let draining = request != nil && [.listening, .finishing, .result].contains(phase)
        return (expires > Date() || draining) && abs(heartbeat.timeIntervalSinceNow) < 4
    }
}

struct VoiceControl: Codable {
    enum Operation: String, Codable { case start, configure, finish, cancel, consume, recover, close }
    let id: UUID
    let session: UUID
    let operation: Operation
    var mode: WritingMode = .dictation
    var variants: Bool?
    var cloudID: UUID?
    var destination: WritingDestination?
    var selected: SpeechVersion?
    var window: UUID?
    var created = Date()
}

enum VoiceLink {
    private static let directory: URL? = {
        guard let name = Bundle.main.object(forInfoDictionaryKey: "RedeSharedContainer") as? String else {
            return nil
        }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name)
    }()

    enum Slot: String {
        case keyboard, control, status, adjustments, instructions, provider, rhythm, addresses
        case lookback, visibleKeyboard
    }
    static func read<Value: Decodable>(_ slot: Slot) -> Value? {
        guard let url = directory?.appending(path: slot.rawValue),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    static func write<Value: Encodable>(_ value: Value, to slot: Slot) throws {
        guard var url = directory?.appending(path: slot.rawValue) else {
            throw CocoaError(.fileNoSuchFile)
        }
        try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtection])
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try url.setResourceValues(attributes)
    }
}
