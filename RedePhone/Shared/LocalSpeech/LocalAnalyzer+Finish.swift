import AVFoundation
import Speech

@available(iOS 26.0, *)
extension LocalAnalyzer {
    /// Flushes the resampler, closes the input, waits (bounded) for finalisation and
    /// returns the assembled transcript.
    func finalize(analyzer: SpeechAnalyzer,
                  continuation: AsyncStream<AnalyzerInput>.Continuation) async throws -> String {
        let resultsTask = self.resultsTask
        do {
            for converted in try resampler?.flush() ?? [] { continuation.yield(AnalyzerInput(buffer: converted)) }
        } catch {
            fail(Self.mapped(error))
            throw failure ?? Self.mapped(error)
        }
        continuation.finish()
        guard receivedAudio else { return conclude(with: "") }
        let watchdog = startWatchdog(analyzer)
        defer { watchdog.cancel() }
        do {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch where !finalizeTimedOut && phase != .cancelled {
            fail(.recognitionFailed(error.localizedDescription))
        } catch {}
        await resultsTask?.value
        return try outcome()
    }

    /// Cancels the analyzer if finalisation hangs, so `finish()` can never block forever.
    private func startWatchdog(_ analyzer: SpeechAnalyzer) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.finalizeTimeoutSeconds))
            guard !Task.isCancelled, let self, self.phase == .finishing else { return }
            self.finalizeTimedOut = true
            await analyzer.cancelAndFinishNow()
        }
    }

    private func outcome() throws -> String {
        if phase == .cancelled { throw LocalAnalyzerError.cancelled }
        let text = assembler.fullText
        if let failure { throw failure }
        if finalizeTimedOut {
            phase = .finished
            releaseResources()
            throw LocalAnalyzerError.finishTimedOut(partial: text)
        }
        return conclude(with: text)
    }

    private func conclude(with text: String) -> String {
        phase = .finished
        releaseResources()
        return text
    }
}
