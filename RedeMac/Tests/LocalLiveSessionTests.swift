import Foundation
import XCTest
@testable import Rede

@MainActor
final class LocalLiveSessionTests: XCTestCase {
    func testPartialsAndFinalsStayDisplayOnlyUntilCleanFinish() async throws {
        let source = LocalCaptureDouble()
        let stream = LocalStreamDouble()
        let session = LocalLiveSession(audioSource: source) { _ in stream }
        session.begin(.init())
        await pause()
        await stream.emit(.partial("Guten Mor"))
        await pause()
        XCTAssertEqual(session.snapshot.provisionalText, "Guten Mor")
        await stream.emit(.final("Guten Morgen."))
        await pause()
        XCTAssertEqual(session.snapshot.stableText, "Guten Morgen.")
        XCTAssertEqual(session.snapshot.provisionalText, "")
        let first = await session.finish()
        let second = await session.finish()
        XCTAssertEqual(first, second)
        guard case .transcript(let text, _) = first else { return XCTFail("Expected completed local final") }
        XCTAssertEqual(text, "Guten Morgen.")
        XCTAssertEqual(source.stops, 1)
    }

    func testCaptureStartsImmediatelyAndCancellationDuringLoadIsTerminal() async {
        let source = LocalCaptureDouble()
        let stream = LocalStreamDouble()
        let session = LocalLiveSession(audioSource: source) { _ in
            try? await Task.sleep(for: .milliseconds(80))
            return stream
        }
        session.begin(.init())
        XCTAssertEqual(source.starts, 1)
        session.cancel()
        let outcome = await session.finish()
        XCTAssertEqual(outcome, .cancelled)
        await pause(.milliseconds(120))
        XCTAssertEqual(session.phase, .cancelled)
        let cancelled = await stream.wasCancelled()
        XCTAssertTrue(cancelled)
        XCTAssertEqual(source.stops, 1)
    }

    func testFinalizationDeadlineDoesNotJoinUncooperativeEngine() async {
        let source = LocalCaptureDouble()
        let stream = LocalStreamDouble(delay: .milliseconds(400))
        let session = LocalLiveSession(audioSource: source) { _ in stream }
        var configuration = LiveConfiguration()
        configuration.finalizationTimeout = .milliseconds(20)
        session.begin(configuration)
        await pause()
        let began = Date()
        let result = await session.finish()
        XCTAssertEqual(result, .unusable(.timeout))
        XCTAssertLessThan(Date().timeIntervalSince(began), 0.15)
        await pause(.milliseconds(450))
        XCTAssertEqual(session.phase, .failed(.timeout))
    }

    func testSourceFailureCannotReturnPartialAsFinal() async {
        let source = LocalCaptureDouble()
        let stream = LocalStreamDouble()
        let session = LocalLiveSession(audioSource: source) { _ in stream }
        session.begin(.init())
        await pause()
        await stream.emit(.partial("Incomplete"))
        source.continuation?.finish(throwing: LocalASRFailure.overflow)
        await pause()
        let outcome = await session.finish()
        XCTAssertEqual(outcome, .unusable(.captureFailed))
    }

    func testEngineStartupDeadlineStopsCaptureBeforeLateLoadCompletes() async {
        let source = LocalCaptureDouble()
        let stream = LocalStreamDouble()
        let session = LocalLiveSession(audioSource: source) { _ in
            try? await Task.sleep(for: .milliseconds(200))
            return stream
        }
        var configuration = LiveConfiguration()
        configuration.connectionTimeout = .milliseconds(20)
        session.begin(configuration)
        await pause(.milliseconds(50))
        XCTAssertEqual(session.phase, .failed(.timeout))
        XCTAssertEqual(source.stops, 1)
        await pause(.milliseconds(200))
        let cancelled = await stream.wasCancelled()
        XCTAssertTrue(cancelled)
    }

    func testCancellationOfConcurrentFinishWaiterIsTerminal() async {
        let source = LocalCaptureDouble()
        let stream = LocalStreamDouble(delay: .milliseconds(300))
        let session = LocalLiveSession(audioSource: source) { _ in stream }
        session.begin(.init())
        await pause()
        let first = Task { await session.finish() }
        await pause()
        let second = Task { await session.finish() }
        await pause()
        second.cancel()
        await pause(.milliseconds(30))
        XCTAssertEqual(session.phase, .cancelled)
        session.cancel()
        _ = await first.value
        _ = await second.value
    }

    private func pause(_ duration: Duration = .milliseconds(15)) async { try? await Task.sleep(for: duration) }
}

@MainActor
private final class LocalCaptureDouble: LiveAudioSource {
    var starts = 0, stops = 0
    var continuation: AsyncThrowingStream<LiveAudioChunk, Error>.Continuation?
    func start() throws -> AsyncThrowingStream<LiveAudioChunk, Error> {
        starts += 1
        return AsyncThrowingStream { continuation = $0 }
    }
    func stop() { stops += 1; continuation?.finish(); continuation = nil }
}

private actor LocalStreamDouble: LocalASRLiveStream {
    nonisolated let events: AsyncThrowingStream<LocalASREvent, Error>
    let continuation: AsyncThrowingStream<LocalASREvent, Error>.Continuation
    private let delay: Duration
    private var cancelled = false
    init(delay: Duration = .zero) {
        let pair = AsyncThrowingStream<LocalASREvent, Error>.makeStream()
        events = pair.stream; continuation = pair.continuation; self.delay = delay
    }
    func feed(_ chunk: LocalASRAudioChunk) throws {}
    func finish() async throws -> String {
        if delay != .zero { try? await Task.sleep(for: delay) }
        continuation.finish()
        return "Guten Morgen."
    }
    func cancel() { cancelled = true; continuation.finish() }
    func wasCancelled() -> Bool { cancelled }
    func emit(_ event: LocalASREvent) { continuation.yield(event) }
}
