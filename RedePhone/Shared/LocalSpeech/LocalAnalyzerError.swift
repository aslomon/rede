import Foundation

/// Every way `LocalAnalyzer` can fail. Thrown by `finish()` and, for
/// asynchronous failures, also signalled once through `onFailure`.
public enum LocalAnalyzerError: Error, Sendable, Equatable {
    /// The language has no locale supported by SpeechTranscriber on this device.
    case unsupported(language: String)
    /// The locale is supported but its on-device assets are not installed.
    /// `LocalAnalyzer` never downloads assets.
    case assetsNotInstalled(language: String)
    /// The transcriber reports no audio format it can consume.
    case noCompatibleAudioFormat
    /// Setup (context, model preparation, start) threw.
    case setupFailed(String)
    /// Audio arrived faster than setup could finish and the bounded queue filled up.
    case pendingAudioOverflow
    /// AVAudioConverter could not create or run the sample-rate conversion.
    case conversionFailed(String)
    /// The result stream ended with an error.
    case recognitionFailed(String)
    /// Finalisation did not complete in time. `partial` holds the transcript
    /// assembled so far (final plus volatile text) so the caller can still use it.
    case finishTimedOut(partial: String)
    /// `cancel()` was called before `finish()` completed.
    case cancelled
    /// `finish()` was called a second time.
    case alreadyFinished
}
