import AVFoundation
import Speech

@available(iOS 26.0, *)
extension LocalAnalyzer {
    /// True when the language has a supported locale whose assets are already installed
    /// on this device. Never triggers a download or a permission prompt.
    public static func available(language: String) async -> Bool {
        guard SpeechTranscriber.isAvailable else { return false }
        return (try? await installedTranscriber(for: language)) != nil
    }

    static func installedTranscriber(for language: String) async throws -> SpeechTranscriber {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)) else {
            throw LocalAnalyzerError.unsupported(language: language)
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                            reportingOptions: [.volatileResults],
                                            attributeOptions: [.audioTimeRange])
        let installed = await SpeechTranscriber.installedLocales
        let isListed = installed.contains { $0.identifier(.bcp47) == locale.identifier(.bcp47) }
        guard isListed, await AssetInventory.status(forModules: [transcriber]) == .installed else {
            throw LocalAnalyzerError.assetsNotInstalled(language: language)
        }
        return transcriber
    }

    // MARK: - Setup

    func runSetup() async {
        do {
            let transcriber = try await Self.installedTranscriber(for: language)
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw LocalAnalyzerError.noCompatibleAudioFormat
            }
            let analyzer = SpeechAnalyzer(modules: [transcriber],
                                          options: .init(priority: .userInitiated, modelRetention: .whileInUse))
            guard phase == .settingUp else { return await analyzer.cancelAndFinishNow() }
            self.analyzer = analyzer
            try await prepare(analyzer, format: format)
            try await startAnalysis(analyzer, transcriber: transcriber, format: format)
        } catch is CancellationError {
            return
        } catch {
            fail(error as? LocalAnalyzerError ?? .setupFailed(error.localizedDescription))
        }
    }

    private func prepare(_ analyzer: SpeechAnalyzer, format: AVAudioFormat) async throws {
        if !vocabulary.contextualStrings.isEmpty {
            // Vocabulary biasing is optional; a module that rejects it must not kill the session.
            let context = AnalysisContext()
            context.contextualStrings[.general] = vocabulary.contextualStrings
            try? await analyzer.setContext(context)
        }
        try await analyzer.prepareToAnalyze(in: format)
    }

    private func startAnalysis(_ analyzer: SpeechAnalyzer, transcriber: SpeechTranscriber,
                               format: AVAudioFormat) async throws {
        guard phase == .settingUp else { return }
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        self.continuation = continuation
        startResultsTask(transcriber)
        try await analyzer.start(inputSequence: stream)
        // No suspension from here on: queued audio is flushed before any new append can run.
        guard phase == .settingUp else { return }
        resampler = AudioResampler(targetFormat: format)
        phase = .running
        let queued = pending
        pending.removeAll()
        pendingSeconds = 0
        queued.forEach(forward)
    }

    // MARK: - Waiting for setup

    /// Suspends until setup has succeeded, failed or been cancelled, or fails the
    /// session with `.setupFailed` after `setupTimeoutSeconds`.
    func waitForSetupEnd() async {
        guard phase == .settingUp else { return }
        let timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.setupTimeoutSeconds))
            guard !Task.isCancelled else { return }
            self?.fail(.setupFailed("Speech model setup timed out"))
        }
        defer { timer.cancel() }
        await withCheckedContinuation { setupWaiters.append($0) }
    }

    func resumeSetupWaiters() {
        let waiters = setupWaiters
        setupWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    // MARK: - Results

    private func startResultsTask(_ transcriber: SpeechTranscriber) {
        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    self?.handle(result)
                }
            } catch is CancellationError {
                return
            } catch {
                self?.resultsFailed(error)
            }
        }
    }

    private func handle(_ result: SpeechTranscriber.Result) {
        guard phase == .running || phase == .finishing else { return }
        assembler.apply(range: result.range, finalizedThrough: result.resultsFinalizationTime,
                        text: String(result.text.characters), isFinal: result.isFinal)
        onPartial(transcriptText)
    }

    private func resultsFailed(_ error: Error) {
        guard !finalizeTimedOut else { return }
        fail(.recognitionFailed(error.localizedDescription))
    }
}
