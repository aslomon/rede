import Foundation
import Speech

@MainActor
final class VoiceRecognition {
    // Keep the recognizer alive until its request and result have both been handled.
    private let recognizer: SFSpeechRecognizer
    let isLive: Bool
    var task: SFSpeechRecognitionTask?
    var isFinishing = false
    var transcript = SpeechTranscript()
    var lastPartial: String { transcript.text }
    private(set) var outcome: Result<String, Error>?
    private var waiter: CheckedContinuation<String, Error>?
    private var deadline: Task<Void, Never>?

    init(recognizer: SFSpeechRecognizer, isLive: Bool) {
        self.recognizer = recognizer
        self.isLive = isLive
    }

    func wait(upTo timeout: Duration) async throws -> String {
        if Task.isCancelled {
            cancel()
            throw CancellationError()
        }
        if let outcome { return try outcome.get() }
        let text = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiter = continuation
                deadline = Task { [weak self] in
                    do {
                        try await Task.sleep(for: timeout)
                    } catch {
                        return
                    }
                    self?.complete(with: .failure(VoiceEngineError.timedOut), cancelTask: true)
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.cancel() }
        }
        try Task.checkCancellation()
        return text
    }

    func cancel() {
        complete(with: .failure(CancellationError()), cancelTask: true)
    }

    func complete(with result: Result<String, Error>, cancelTask: Bool = false) {
        guard outcome == nil else { return }
        outcome = result
        deadline?.cancel()
        deadline = nil
        if cancelTask { task?.cancel() }
        task = nil
        let continuation = waiter
        waiter = nil
        continuation?.resume(with: result)
    }
}

nonisolated struct VoiceSpeechUpdate: Sendable {
    let text: String?
    let stamps: [SpeechTranscript.Stamp]
    let isFinal: Bool
    let failure: VoiceEngineError?

    init(result: SFSpeechRecognitionResult?, error: Error?) {
        let best = result?.bestTranscription
        let formatted = best?.formattedString ?? ""
        let leading = formatted.prefix(while: \.isWhitespace).utf16.count
        text = formatted.trimmingCharacters(in: .whitespacesAndNewlines)
        stamps = best?.segments.compactMap { part in
            guard part.timestamp.isFinite, part.duration.isFinite, part.duration > 0,
                  part.substringRange.location != NSNotFound else { return nil }
            return SpeechTranscript.Stamp(start: part.timestamp, end: part.timestamp + part.duration,
                                          utf16Offset: max(0, part.substringRange.location - leading))
        } ?? []
        isFinal = result?.isFinal == true
        failure = error.map(VoiceEngineError.recognitionFailure)
    }
}

@MainActor
enum VoiceSpeech {
    static func recognizer(language: String) throws -> SFSpeechRecognizer {
        let locale = Locale(identifier: language)
        let identifier = locale.identifier(.bcp47)
        // The initializer can fall back to the keyboard language. Require the requested locale.
        guard SFSpeechRecognizer.supportedLocales().contains(where: { $0.identifier(.bcp47) == identifier }),
              let recognizer = SFSpeechRecognizer(locale: locale),
              recognizer.locale.identifier(.bcp47) == identifier else {
            throw VoiceEngineError.unsupportedLanguage
        }
        try checkAvailability(recognizer)
        return recognizer
    }

    static func checkAvailability(_ recognizer: SFSpeechRecognizer) throws {
        guard recognizer.supportsOnDeviceRecognition else {
            #if targetEnvironment(simulator)
            throw VoiceEngineError.simulator
            #else
            throw VoiceEngineError.unsupportedLanguage
            #endif
        }
        guard recognizer.isAvailable else { throw VoiceEngineError.recognizerUnavailable }
    }

    static func configure(_ request: SFSpeechRecognitionRequest, words: [String], partials: Bool) {
        request.requiresOnDeviceRecognition = true
        request.taskHint = .dictation
        request.shouldReportPartialResults = partials
        request.addsPunctuation = true
        var seen = Set<String>()
        var phrases: [String] = []
        for word in words {
            let phrase = word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !phrase.isEmpty, seen.insert(phrase).inserted else { continue }
            phrases.append(phrase)
            if phrases.count == 100 { break }
        }
        request.contextualStrings = phrases
    }

    static func checkFile(_ file: URL) throws {
        let host = file.host()?.lowercased() ?? ""
        guard file.isFileURL, host.isEmpty || host == "localhost" else {
            throw VoiceEngineError.invalidFile
        }
        let values = try? file.resourceValues(forKeys: [
            .isRegularFileKey, .isReadableKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey
        ])
        guard let values, values.isRegularFile == true, values.isReadable == true,
              values.isUbiquitousItem != true || values.ubiquitousItemDownloadingStatus == .current
                || values.ubiquitousItemDownloadingStatus == .downloaded else {
            throw VoiceEngineError.invalidFile
        }
    }
}
