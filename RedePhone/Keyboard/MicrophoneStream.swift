import AVFoundation
import Speech
import SwiftUI
import WebKit

/// One signed local document per session. Preparing it does not request any media.
@MainActor
final class MicrophoneStream: NSObject, SpeechStream, WKUIDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private let file: URL
    private let history = AudioLookback()
    private var waitingForLiveAudio = false
    private var bufferedSince: Date?
    var committedWindow: UUID?
    private var request: SpeechSink?
    private var active = false
    private var loaded = false
    private var started = false
    private var lastLevel = Date.distantPast
    private(set) var level: Float = 0
    var onLevel: (CGFloat) -> Void = { _ in }
    private(set) var lastBuffer: Date?
    private var format: AVAudioFormat?
    var onReady: () -> Void = {}
    var onFailure: () -> Void = {}
    let meter: WKWebView

    static var authorized: Bool {
        AVAudioApplication.shared.recordPermission == .granted &&
            (CloudPermit.currentID != nil || SFSpeechRecognizer.authorizationStatus() == .authorized)
    }

    init?(bundle: Bundle) {
        guard Self.authorized,
              let file = bundle.url(forResource: "Microphone", withExtension: "html") else { return nil }
        self.file = file
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = []
        meter = WKWebView(frame: .zero, configuration: config)
        super.init()
        meter.isOpaque = false
        meter.isUserInteractionEnabled = false
        meter.scrollView.isScrollEnabled = false
        meter.uiDelegate = self
        meter.navigationDelegate = self
        meter.loadFileURL(file, allowingReadAccessTo: file)
    }

    func buffer(_ window: UUID) {
        guard !active else { return }
        history.arm(window)
        bufferedSince = Date()
        activate()
    }

    func beginForwarding(to request: SpeechSink) {
        if let lead = history.take(committedWindow) { request.append(lead) }
        committedWindow = nil
        if let start = bufferedSince { bufferedSince = max(start, Date().addingTimeInterval(-AudioLookback.seconds)) }
        self.request = request
        waitingForLiveAudio = true
        activate()
    }

    private func activate() {
        guard !active else { return }
        active = true
        meter.configuration.userContentController.add(MeterReceiver(self), name: "microphone")
        startIfReady()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === meter, webView.url == file else { return }
        loaded = true
        startIfReady()
    }

    private func startIfReady() {
        guard loaded, active, !started else { return }
        started = true
        meter.evaluateJavaScript("beginCapture()") { [weak self] _, error in
            guard let self, active, error != nil else { return }
            onFailure()
        }
    }

    func switchForwarding(to next: SpeechSink) {
        request?.endAudio()
        request = next
    }

    func finishForwarding() {
        request?.endAudio()
        stopForwarding()
    }

    func stopForwarding() {
        request = nil
        history.arm(nil)
        bufferedSince = nil
        committedWindow = nil
        guard active else { return }
        active = false
        meter.configuration.userContentController.removeScriptMessageHandler(forName: "microphone")
        meter.stopLoading()
        meter.setMicrophoneCaptureState(.none, completionHandler: nil)
        meter.evaluateJavaScript("endMeter()", completionHandler: nil)
        meter.uiDelegate = nil
        meter.navigationDelegate = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        let local = action.request.url == file && action.targetFrame?.isMainFrame == true
        return webView === meter && !loaded && local ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                 initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        guard active, webView === meter, frame.isMainFrame, frame.request.url == file,
              origin.protocol == "file", type == .microphone, Self.authorized else { return .deny }
        return .grant
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if active { onFailure() } else {
            loaded = false
            if !started { meter.loadFileURL(file, allowingReadAccessTo: file) }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard active, message.webView === meter, message.frameInfo.isMainFrame,
              message.frameInfo.request.url == file else { return }
        guard let values = message.body as? [String: Any], let rate = values["rate"] as? Double,
              (8000...192000).contains(rate), let encoded = values["pcm"] as? String,
              encoded.utf8.count <= 11000, let bytes = Data(base64Encoded: encoded),
              bytes.count == 2048 * MemoryLayout<Float>.size else { return onFailure() }
        if format == nil { format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) }
        guard let format, rate == format.sampleRate,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048),
              let samples = buffer.floatChannelData?[0] else { return onFailure() }
        buffer.frameLength = 2048
        bytes.copyBytes(to: UnsafeMutableRawBufferPointer(start: samples, count: bytes.count))
        guard let captured = values["captured"] as? Double, captured.isFinite else { return onFailure() }
        let date = Date(timeIntervalSince1970: captured / 1000)
        if let bufferedSince, date < bufferedSince { return }
        if request == nil && abs(date.timeIntervalSinceNow) > 0.5 { return }
        lastBuffer = date
        guard let request else {
            let duration = Double(buffer.frameLength) / rate
            history.append(buffer, startingAt: AudioLookback.now + min(0, date.timeIntervalSinceNow) - duration)
            return
        }
        request.append(buffer)
        if waitingForLiveAudio { waitingForLiveAudio = false; onReady() }
        if let peak = values["peak"] as? Double, peak.isFinite, -lastLevel.timeIntervalSinceNow > 0.075 {
            lastLevel = Date()
            // Scale quietly spoken words and louder peaks into the same range as the host.
            level = Float(min(1, max(0, (20 * log10(max(peak, 0.0001)) + 48) / 46)))
            onLevel(CGFloat(level))
        }
    }
}

/// The web view retains message handlers. Never let a discarded preload retain its microphone.
@MainActor private final class MeterReceiver: NSObject, WKScriptMessageHandler {
    weak var owner: MicrophoneStream?
    init(_ owner: MicrophoneStream) { self.owner = owner }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.userContentController(controller, didReceive: message)
    }
}

struct MicrophoneMeter: UIViewRepresentable {
    let stream: MicrophoneStream

    func makeUIView(context: Context) -> WKWebView { stream.meter }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
