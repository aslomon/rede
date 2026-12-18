import Foundation
import Observation

struct WritingPreferences: Codable {
    var keyboard = KeyboardOptions()
    var dictionary = DictationDictionary()
    var name = ""
    var instructions: [String: String] = [:]
    // Build 1 and 2 stored these outside the keyboard preferences.
    private var legacyMode: WritingMode?
    private var legacyVariants: Bool?
    enum CodingKeys: String, CodingKey {
        case keyboard, dictionary, name, instructions, online, model, effort, rememberHistory, useStyle, style
        case readinessMinutes, inputVersion, learnStyle, preferredTone
        case legacyMode = "mode"
        case legacyVariants = "variants"
    }

    var mode: WritingMode {
        get { keyboard.mode }
        set { keyboard.mode = newValue }
    }
    var variants: Bool {
        get { keyboard.variants }
        set { keyboard.variants = newValue }
    }

    mutating func upgradeInput() {
        if inputVersion == nil {
            if readinessMinutes == 5 { readinessMinutes = 15 }
            if keyboard.size == .compact { keyboard.size = .regular }
        }
        if let legacyMode { mode = legacyMode }
        if let legacyVariants { variants = legacyVariants }
        inputVersion = 3
    }

    // Keep a Build 2 downgrade from discarding all preferences when it sees an unknown mode.
    var compatibleSnapshot: Self {
        var copy = self
        copy.legacyMode = mode == .automatic || mode == .english ? .dictation : mode
        copy.legacyVariants = variants
        return copy
    }

    var online = false
    var model = RewriteModelRegistry.recommendedModelID
    var effort: RewriteReasoningEffort?
    var rememberHistory = false
    var learnStyle: Bool?
    var preferredTone: RhythmGuide.Tone?
    var useStyle = false
    var style = ""
    var readinessMinutes = 15
    var inputVersion: Int? = 3

    func instruction(for mode: WritingMode) -> String {
        ModeInstructions(instructions).instruction(for: mode)
    }

    var authorStyle: String {
        let identity = name.isEmpty ? "" : "Author's name: \(name)"
        let hints = useStyle && !style.isEmpty ? "\nWriting preferences: \(style)" : ""
        return identity + hints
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
    var generated: Bool?
}

@MainActor @Observable
final class WritingLibrary {
    var preferences = WritingPreferences() {
        didSet {
            if KeyboardAdjustments(preferences.keyboard) != KeyboardAdjustments(oldValue.keyboard) {
                preferences.keyboard.basis = UUID()
            }
            persist(preferences.compatibleSnapshot, key: "preferences")
            if preferences.keyboard != oldValue.keyboard { publish() }
            if preferences.learnStyle != oldValue.learnStyle || preferences.preferredTone != oldValue.preferredTone {
                publishRhythm()
            }
            if preferences.instructions != oldValue.instructions { publishInstructions() }
            if preferences.online, preferences.model != oldValue.model || preferences.effort != oldValue.effort {
                updateCloudModel()
            }
        }
    }
    private(set) var history: [Entry] = []
    var problem: String?
    var onKeyboardChange: (KeyboardOptions) -> Void = { _ in }
    private let folder = URL.applicationSupportDirectory.appending(path: "Writing", directoryHint: .isDirectory)

    init() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var saved: WritingPreferences = try load("preferences") ?? WritingPreferences()
            let migrating = (saved.inputVersion ?? 1) < 3
            if migrating { saved.upgradeInput() }
            let adjusted = saved.keyboard.adoptAdjustments()
            if adjusted { saved.keyboard.basis = UUID() }
            saved.online = false // A legacy text-only toggle does not authorize audio.
            preferences = saved
            if migrating || adjusted { persist(saved.compatibleSnapshot, key: "preferences") }
            history = try load("history") ?? []
            expireEntries()
        } catch { problem = "gespeicherte daten konnten nicht geladen werden." }
        refreshProvider()
        publish()
        publishInstructions()
        publishRhythm()
    }

    private(set) var learningCount = 0

    private func publishRhythm() {
        var guide = RhythmGuide()
        learningCount = 0
        if preferences.learnStyle == true {
            let recent = history.filter { $0.generated != true && $0.created.timeIntervalSinceNow > -30 * 86400 }
            let profile = WritingRhythm.measure(recent.map(\.text))
            learningCount = profile.count
            guide.pattern = profile.guidance
            guide.tone = preferences.preferredTone ?? .natural
            if let oldest = recent.map(\.created).min() {
                guide.expires = oldest.addingTimeInterval(30 * 86400)
            }
        }
        do {
            try VoiceLink.write(guide, to: .rhythm)
        } catch { problem = "schreibstil konnte nicht mit der tastatur abgeglichen werden." }
    }

    private func publishInstructions() {
        do {
            try VoiceLink.write(ModeInstructions(preferences.instructions), to: .instructions)
        } catch { problem = "modusanweisungen konnten nicht mit der tastatur geteilt werden." }
    }

    private(set) var cloudID: UUID?
    var onProviderChange: (UUID?) -> Void = { _ in }

    func refreshProvider() {
        let permit = try? CloudPermit.resolve(CloudPermit.currentID)
        cloudID = permit?.id
        if preferences.online != (cloudID != nil) { preferences.online = cloudID != nil }
        onProviderChange(cloudID)
    }

    private func updateCloudModel() {
        guard let cloudID, CloudPermit.currentID == cloudID else { return refreshProvider() }
        do {
            try VoiceLink.write(CloudPermit.Reference(id: cloudID, model: preferences.model,
                                                      effort: preferences.effort), to: .provider)
        } catch { problem = "modellauswahl konnte nicht gespeichert werden." }
    }

    func activateOpenAI() {
        guard let key = KeychainService.load(key: .openAIAPIKey) else {
            problem = "sichere zuerst deinen OpenAI-schlüssel."
            return
        }
        do {
            try CloudPermit.enable(key: key, model: preferences.model, effort: preferences.effort)
        } catch { problem = "die gemeinsame freigabe ist fehlgeschlagen. prüfe deinen schlüsselbund." }
        refreshProvider()
    }

    @discardableResult
    func deactivateOpenAI() -> Bool {
        defer { refreshProvider() }
        do {
            try CloudPermit.revoke()
            return true
        } catch {
            problem = "die gemeinsame freigabe konnte nicht vollständig entfernt werden."
            return false
        }
    }

    func refreshKeyboard() {
        refreshProvider()
        var keyboard = preferences.keyboard
        if keyboard.adoptAdjustments() { preferences.keyboard = keyboard }
    }

    func publish() {
        onKeyboardChange(preferences.keyboard)
        do {
            try VoiceLink.write(preferences.keyboard, to: .keyboard)
        } catch { problem = "tastatur lässt sich gerade nicht mit rede verbinden." }
    }

    func save(_ text: String, mode: WritingMode, generated: Bool = false) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if history.first?.text == text { return }
        history.insert(Entry(text: text, mode: mode == .automatic ? .dictation : mode, generated: generated), at: 0)
        expireEntries()
        persist(history, key: "history")
        publishRhythm()
    }

    func forget(_ id: UUID? = nil) {
        history.removeAll { id == nil || $0.id == id }
        persist(history, key: "history")
        publishRhythm()
    }

    func expireEntries() {
        let count = history.count
        history = Array(history.filter { $0.created.timeIntervalSinceNow > -30 * 86400 }.prefix(300))
        if count != history.count {
            persist(history, key: "history")
            publishRhythm()
        }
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
