import Foundation
import Observation

struct WritingPreferences: Codable {
    var keyboard = KeyboardOptions()
    var dictionary = DictationDictionary()
    var name = ""
    var instructions: [String: String] = [:]
    var mode = WritingMode.dictation
    var variants = false
    var online = false
    var model = RewriteModelRegistry.recommendedModelID
    var effort: RewriteReasoningEffort?
    var rememberHistory = false
    var useStyle = false
    var style = ""
    var readinessMinutes = 5

    func instruction(for mode: WritingMode) -> String {
        instructions[mode.rawValue] ?? mode.instruction
    }

    func applyDictionary(_ original: String) -> String {
        DictationPostProcessor.process(original, dictionary: dictionary)
    }
}

struct Entry: Identifiable, Codable, Equatable {
    var id = UUID()
    var created = Date()
    var text: String
    var mode: WritingMode
}

@MainActor @Observable
final class WritingLibrary {
    var preferences = WritingPreferences() {
        didSet {
            persist(preferences, key: "preferences")
            if preferences.keyboard != oldValue.keyboard { publish() }
        }
    }
    private(set) var history: [Entry] = []
    var problem: String?
    var onKeyboardChange: (KeyboardOptions) -> Void = { _ in }
    private let folder = URL.applicationSupportDirectory.appending(path: "Writing", directoryHint: .isDirectory)

    init() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            preferences = try load("preferences") ?? WritingPreferences()
            history = try load("history") ?? []
            expireEntries()
        } catch { problem = "gespeicherte daten konnten nicht geladen werden." }
        publish()
    }

    func publish() {
        onKeyboardChange(preferences.keyboard)
        do {
            try VoiceLink.write(preferences.keyboard, to: .keyboard)
        } catch { problem = "tastatur lässt sich gerade nicht mit rede verbinden." }
    }

    func save(_ text: String, mode: WritingMode) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if history.first?.text == text { return }
        history.insert(Entry(text: text, mode: mode), at: 0)
        expireEntries()
        persist(history, key: "history")
    }

    func forget(_ id: UUID? = nil) {
        history.removeAll { id == nil || $0.id == id }
        persist(history, key: "history")
    }

    func expireEntries() {
        let count = history.count
        history = Array(history.filter { $0.created.timeIntervalSinceNow > -30 * 86400 }.prefix(300))
        if count != history.count { persist(history, key: "history") }
    }

    private func load<T: Decodable>(_ key: String) throws -> T? {
        let file = folder.appending(path: key)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: file))
    }

    private func persist<T: Encodable>(_ value: T, key: String) {
        do {
            var file = folder.appending(path: key)
            try JSONEncoder().encode(value).write(to: file, options: [.atomic, .completeFileProtection])
            var resources = URLResourceValues()
            resources.isExcludedFromBackup = true
            try file.setResourceValues(resources)
        } catch { problem = "speichern fehlgeschlagen. deine änderungen sind nur vorübergehend verfügbar." }
    }
}
