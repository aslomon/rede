import Foundation
import Observation

@MainActor @Observable
final class LocalLiveSession: LiveSessionControlling {
    typealias Factory = @Sendable (LocalASRConfiguration) async throws -> any LocalASRLiveStream
    private(set) var phase = LiveTranscriptionController.Phase.idle
    private(set) var snapshot = LiveTranscriptSnapshot()
    @ObservationIgnored private let source: any LiveAudioSource
    @ObservationIgnored private let makeStream: Factory
    @ObservationIgnored private var stream: (any LocalASRLiveStream)?
    @ObservationIgnored private var captureTask: Task<Void, Never>?
    @ObservationIgnored private var eventsTask: Task<Void, Never>?
    @ObservationIgnored private var finalizerTask: Task<Void, Never>?
    @ObservationIgnored private var deadlineTask: Task<Void, Never>?
    @ObservationIgnored private var startupTask: Task<Void, Never>?
    @ObservationIgnored private var finishingTask: Task<LiveOutcome, Never>?
    @ObservationIgnored private var continuation: CheckedContinuation<LiveOutcome, Never>?
    @ObservationIgnored private var outcome: LiveOutcome?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var capturing = false
    @ObservationIgnored private var configuration = LiveConfiguration()
    @ObservationIgnored private var began = Date()
    @ObservationIgnored private var stats = LiveStats()

    init(audioSource: (any LiveAudioSource)? = nil, makeStream: @escaping Factory) {
        source = audioSource ?? EngineLiveAudioSource(sampleRate: 16_000, maximumBufferedSeconds: 5)
        self.makeStream = makeStream
    }

    func begin(_ configuration: LiveConfiguration) {
        if outcome == nil, phase != .idle { cancel() }
        generation += 1
        let run = generation
        self.configuration = configuration
        outcome = nil
        finishingTask = nil
        snapshot = .init()
        stats = .init()
        began = Date()
        phase = .connecting
        do {
            let audio = try source.start()
            capturing = true
            captureTask = Task { await consume(audio, run: run) }
            startupTask = Task {
                do { try await Task.sleep(for: configuration.connectionTimeout) } catch { return }
                guard run == generation, phase == .connecting else { return }
                complete(.unusable(.timeout))
            }
        } catch { complete(.unusable(.captureFailed)) }
    }

    func finish() async -> LiveOutcome {
        if Task.isCancelled { cancel(); return .cancelled }
        if let outcome { return outcome }
        if let finishingTask { return await waitForFinish(finishingTask) }
        stopCapture()
        phase = .finishing
        startupTask?.cancel()
        let run = generation
        let task = Task { await finalize(run: run) }
        finishingTask = task
        return await waitForFinish(task)
    }

    private func waitForFinish(_ task: Task<LiveOutcome, Never>) async -> LiveOutcome {
        await withTaskCancellationHandler { await task.value } onCancel: {
            Task { @MainActor [weak self] in self?.cancel() }
        }
    }

    func cancel() {
        guard outcome == nil else { return }
        complete(.cancelled)
    }

    private func consume(_ audio: AsyncThrowingStream<LiveAudioChunk, Error>, run: Int) async {
        do {
            let opened = try await makeStream(.init(language: configuration.language, terms: configuration.keywords))
            guard run == generation, outcome == nil else { await opened.cancel(); return }
            stream = opened
            startupTask?.cancel()
            if phase != .finishing { phase = .streaming }
            eventsTask = Task { await observe(opened, run: run) }
            for try await chunk in audio {
                try Task.checkCancellation()
                guard run == generation, outcome == nil else { return }
                guard chunk.sampleRate == 16_000 else { throw LocalASRFailure.invalidAudio }
                try await opened.feed(LocalASRAudioFile.chunk(chunk.pcm16, sampleRate: 16_000))
                stats.sentAudioSeconds += chunk.duration
            }
        } catch {
            guard run == generation, outcome == nil else { return }
            if error is CancellationError || Task.isCancelled { complete(.cancelled) } else {
                complete(.unusable(.captureFailed))
            }
        }
    }

    private func observe(_ stream: any LocalASRLiveStream, run: Int) async {
        do {
            for try await event in stream.events {
                guard run == generation, outcome == nil else { return }
                switch event {
                case .partial(let text):
                    snapshot.provisionalText = text
                    if !text.isEmpty, stats.firstDeltaLatency == nil {
                        stats.firstDeltaLatency = Date().timeIntervalSince(began)
                    }
                case .final(let text):
                    snapshot.stableText = [snapshot.stableText, text].filter { !$0.isEmpty }.joined(separator: " ")
                    snapshot.provisionalText = ""
                    stats.completedItemCount += 1
                }
                snapshot.revision += 1
            }
        } catch {
            guard run == generation, outcome == nil else { return }
            complete(error is CancellationError ? .cancelled : .unusable(.modelUnavailable))
        }
    }

    private func finalize(run: Int) async -> LiveOutcome {
        if let outcome { return outcome }
        return await withCheckedContinuation { waiter in
            continuation = waiter
            deadlineTask = Task {
                do { try await Task.sleep(for: configuration.finalizationTimeout) } catch { return }
                guard run == generation, outcome == nil else { return }
                complete(.unusable(.timeout))
            }
            let capture = captureTask
            finalizerTask = Task {
                await capture?.value
                guard run == generation, outcome == nil else { return }
                guard let stream else { complete(.unusable(.modelUnavailable)); return }
                do {
                    let text = try await stream.finish().trimmingCharacters(in: .whitespacesAndNewlines)
                    guard run == generation, outcome == nil else { return }
                    guard !text.isEmpty else { complete(.unusable(.modelUnavailable)); return }
                    snapshot = .init(stableText: text, provisionalText: "", revision: snapshot.revision + 1)
                    complete(.transcript(text, stats))
                } catch {
                    guard run == generation, outcome == nil else { return }
                    complete(error is CancellationError ? .cancelled : .unusable(.modelUnavailable))
                }
            }
        }
    }

    private func complete(_ result: LiveOutcome) {
        guard outcome == nil else { return }
        outcome = result
        generation += 1
        stopCapture()
        captureTask?.cancel()
        eventsTask?.cancel()
        deadlineTask?.cancel()
        startupTask?.cancel()
        finalizerTask?.cancel()
        if let stream { Task { await stream.cancel() } }
        stream = nil
        switch result {
        case .transcript: phase = .finished
        case .unusable(let failure): phase = .failed(failure)
        case .cancelled: phase = .cancelled
        }
        continuation?.resume(returning: result)
        continuation = nil
    }

    private func stopCapture() {
        guard capturing else { return }
        capturing = false
        source.stop()
    }
}
