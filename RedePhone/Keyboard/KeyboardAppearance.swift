import Foundation

/// A keyboard without Full Access can still keep layout choices in its own sandbox.
/// This stores layout, feedback, dictation choices and the app's base revision, never text.
enum KeyboardAppearance {
    private static let file = URL.applicationSupportDirectory.appending(path: "keyboard-appearance")

    static func read() throws -> KeyboardAdjustments.Pending? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(KeyboardAdjustments.Pending.self, from: Data(contentsOf: file))
    }

    static func save(_ choice: KeyboardAdjustments.Pending) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(choice).write(to: file, options: [.atomic, .completeFileProtection])
    }
}
