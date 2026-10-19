import Foundation

extension AppState {
    func localLiveAvailability(backend: TranscriptionBackend) -> LocalLiveAvailability {
        guard appSettings.secureLocalModeEnabled, backend == .local else {
            return .unavailable(.remoteBackend)
        }
        return LocalLiveAvailability.resolve(
            featureEnabled: appSettings.localLiveEnabled,
            backendIsLocal: backend == .local,
            readiness: localASRManager.state(for: appSettings.selectedLocalASR),
            microphoneAuthorized: MicrophonePermissionService.currentStatus.isGranted)
    }

    /// Local audio inference has no credential or remote-policy dependency. Asset preparation is
    /// an explicit model-management action and is never initiated by starting a recording.
    func localWorkflowLiveSupport(backend: TranscriptionBackend) -> WorkflowLiveSupport? {
        guard localLiveAvailability(backend: backend) == .available,
              let selection = appSettings.selectedLocalASR else { return nil }
        let readiness = localASRManager.state(for: selection)
        let gate = remoteGate
        return WorkflowLiveSupport(finalTextTrusted: readiness.finalTextTrusted) {
            LocalLiveSession { configuration in
                guard gate.isSecureLocal else { throw LocalASRFailure.unsupported }
                return try await LocalASRService.shared.makeLiveStream(
                    selection: selection, configuration: configuration)
            }
        }
    }

    func configureLocalASR(_ context: inout WorkflowRemoteContext, backend: TranscriptionBackend) {
        guard appSettings.secureLocalModeEnabled, backend == .local else { return }
        localASRManager.recordFallback(nil)
        context.selectedLocalASR = appSettings.selectedLocalASR
        let manager = localASRManager
        context.localASRFallback = { failure in
            Task { @MainActor in manager.recordFallback(failure) }
        }
        context.live = localWorkflowLiveSupport(backend: backend)
    }
}
