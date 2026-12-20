import AVFoundation
import Accelerate
import Foundation
import os
import Speech

@MainActor
final class VoiceAudioCapture: SpeechStream {
    let id: UUID
    var isRunning: Bool { engine.isRunning }

    private let session = AVAudioSession.sharedInstance()
    private let engine = AVAudioEngine()
    private let gate = VoiceAudioGate()
    var committedWindow: UUID?
    func buffer(_ window: UUID?) { gate.arm(window) }
    var level: Float { gate.level }
    private let onFailure: (VoiceEngineError) -> Void
    private var input: AVAudioInputNode?
    private var observers: [any NSObjectProtocol] = []
    private var isSessionActive = false

    init(id: UUID, onFailure: @escaping (VoiceEngineError) -> Void) throws {
        self.id = id
        self.onFailure = onFailure
        do {
            try open()
        } catch {
            stop()
            throw error
        }
    }

    private func open() throws {
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [
                .mixWithOthers, .allowBluetoothHFP, .defaultToSpeaker
            ])
            do {
                try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            } catch {
                Logger(subsystem: Bundle.main.bundleIdentifier ?? "VoiceEngine", category: "Audio")
                    .notice("Haptics during capture unavailable")
            }
            try session.setActive(true)
        } catch {
            throw VoiceEngineError.audioSession
        }
        isSessionActive = true
        guard session.isInputAvailable, !session.currentRoute.inputs.isEmpty else {
            throw VoiceEngineError.noMicrophone
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate.isFinite, format.sampleRate > 0 else {
            throw VoiceEngineError.noMicrophone
        }

        observeAudioChanges()
        let bufferSize = AVAudioFrameCount((format.sampleRate / 10).rounded(.up))
        input.installTap(onBus: 0, bufferSize: bufferSize, format: nil) { @Sendable [gate] buffer, time in
            gate.append(buffer, at: time)
        }
        self.input = input
        engine.prepare()
        do {
            try engine.start()
        } catch {
            throw VoiceEngineError.audioSession
        }
    }

    func beginForwarding(to request: SpeechSink) {
        gate.begin(request, window: committedWindow)
        committedWindow = nil
    }

    func switchForwarding(to request: SpeechSink) {
        gate.swap(to: request)?.endAudio()
    }

    func finishForwarding() {
        gate.takeRequest()?.endAudio()
    }

    func stopForwarding() {
        _ = gate.takeRequest()
    }

    func stop() {
        stopForwarding()
        gate.arm(nil)
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        if let input {
            engine.stop()
            input.removeTap(onBus: 0)
            self.input = nil
        }
        guard isSessionActive else { return }
        isSessionActive = false
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            let code = (error as NSError).code
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "VoiceEngine", category: "Audio")
                .error("Audio session deactivation failed (code \(code, privacy: .public))")
        }
    }

    private func observeAudioChanges() {
        observe(AVAudioSession.interruptionNotification, object: session, failure: .interrupted) { note in
            note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
        }
        observe(AVAudioSession.routeChangeNotification, object: session, failure: .routeChanged) { note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            return reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
                || reason == AVAudioSession.RouteChangeReason.noSuitableRouteForCategory.rawValue
        }
        observe(AVAudioSession.mediaServicesWereLostNotification, object: session, failure: .interrupted)
        observe(AVAudioSession.mediaServicesWereResetNotification, object: session, failure: .interrupted)
        observe(.AVAudioEngineConfigurationChange, object: engine, failure: .routeChanged)
    }

    private func observe(
        _ name: Notification.Name, object: AnyObject, failure: VoiceEngineError,
        matches: @escaping @Sendable (Notification) -> Bool = { _ in true }
    ) {
        let observer = NotificationCenter.default.addObserver(
            forName: name, object: object, queue: nil
        ) { [weak self] notification in
            guard matches(notification) else { return }
            // Return from the notification before touching the engine. AVAudioEngine can
            // post from an internal queue and deadlock on synchronous teardown.
            DispatchQueue.main.async { [weak self] in self?.onFailure(failure) }
        }
        observers.append(observer)
    }
}

/// All tap access to the request is under the lock. After takeRequest() returns,
/// append() is quiescent for that request and the caller can end or cancel it.
nonisolated private final class VoiceAudioGate: @unchecked Sendable {
    private let lock = NSLock()
    private let history = AudioLookback()
    private var request: SpeechSink?
    private var startHostTime: UInt64 = 0
    private var peak: Float = 0
    var level: Float {
        lock.withLock {
            defer { peak = 0 }
            return peak
        }
    }

    func arm(_ window: UUID?) {
        lock.withLock {
            if request == nil { history.arm(window) }
        }
    }

    func begin(_ request: SpeechSink, window: UUID?) {
        lock.withLock {
            let now = mach_absolute_time()
            if let audio = history.take(window, at: AVAudioTime.seconds(forHostTime: now)) {
                // The next tap may straddle release. It follows the last buffered block.
                startHostTime = 0
                request.append(audio)
            } else {
                startHostTime = now
            }
            self.request = request
        }
    }

    func append(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime) {
        guard time.isHostTimeValid, buffer.frameLength > 0 else { return }
        lock.withLock {
            guard let request else {
                if history.id != nil {
                    history.append(buffer, startingAt: AVAudioTime.seconds(forHostTime: time.hostTime))
                }
                return
            }
            guard time.hostTime >= startHostTime else { return }
            if let samples = buffer.floatChannelData?[0] {
                var rms: Float = 0
                vDSP_rmsqv(samples, vDSP_Stride(buffer.stride), &rms, vDSP_Length(buffer.frameLength))
                peak = max(peak, min(1, (20 * log10f(max(rms, 0.0001)) + 55) / 48))
            }
            request.append(buffer)
        }
    }

    // Keep the original start time so an in-flight buffer cannot fall between segments.
    func swap(to next: SpeechSink) -> SpeechSink? {
        lock.withLock {
            let previous = request
            if previous != nil { request = next }
            return previous
        }
    }

    func takeRequest() -> SpeechSink? {
        lock.withLock {
            let current = request
            request = nil
            peak = 0
            return current
        }
    }
}
