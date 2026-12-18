import Foundation

/// The host is the only publisher. The keyboard can only send a session-bound control.
struct VoiceStatus: Codable, Equatable {
    enum Phase: String, Codable { case off, ready, listening, finishing, result, returned, failed }
    var session = UUID()
    var request: UUID?
    var phase = Phase.off
    var text = ""
    var original: String?
    var mode: WritingMode = .dictation
    var expires = Date.distantPast
    var heartbeat = Date.distantPast

    var current: Bool {
        let draining = phase == .finishing || (request != nil && expires.timeIntervalSinceNow > -1)
        return (expires > Date() || draining) && abs(heartbeat.timeIntervalSinceNow) < 4
    }
}

struct VoiceControl: Codable {
    enum Operation: String, Codable { case start, finish, cancel, consume, recover, close }
    let id: UUID
    let session: UUID
    let operation: Operation
    var mode: WritingMode = .dictation
    var created = Date()
}

enum VoiceLink {
    private static let directory: URL? = {
        guard let name = Bundle.main.object(forInfoDictionaryKey: "RedeSharedContainer") as? String else {
            return nil
        }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name)
    }()

    enum Slot: String { case keyboard, control, status }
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
