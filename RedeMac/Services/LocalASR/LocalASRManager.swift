import Foundation
import Observation

@MainActor @Observable
final class LocalASRManager {
    static let shared = LocalASRManager()
    private(set) var readiness: [String: LocalASRReadiness] = [:]
    private(set) var progress: [String: LocalASRDownloadProgress] = [:]
    private(set) var lastError: LocalASRFailure?
    private(set) var lastFallback: LocalASRFailure?
    @ObservationIgnored private let service: any LocalASRServicing
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var currentLanguage = "de"
    @ObservationIgnored private var refreshGeneration = UUID()
    @ObservationIgnored private var generations: [String: UUID] = [:]

    init(service: any LocalASRServicing = LocalASRService.shared) { self.service = service }

    func state(for selection: LocalASRSelection?) -> LocalASRReadiness {
        guard let selection else { return .init(state: .unavailable) }
        return readiness[selection.engineID] ?? .init(state: .unavailable)
    }

    func refresh(language: String = "de") async {
        currentLanguage = language
        let generation = UUID()
        refreshGeneration = generation
        readiness = [:]
        for model in LocalASRCatalog.models {
            let state = await service.readiness(model.selection, language: language)
            guard refreshGeneration == generation, !Task.isCancelled else { return }
            readiness[model.id] = state
        }
    }

    func prepare(_ selection: LocalASRSelection, language: String = "de") {
        beginPreparation(selection, language: language, downloadsAllowed: true)
    }

    func verifyInstalled(_ selection: LocalASRSelection, language: String = "de") {
        beginPreparation(selection, language: language, downloadsAllowed: false)
    }

    private func beginPreparation(_ selection: LocalASRSelection, language: String, downloadsAllowed: Bool) {
        guard tasks[selection.engineID] == nil else { return }
        let generation = UUID()
        generations[selection.engineID] = generation
        lastError = nil
        progress[selection.engineID] = .init(fraction: downloadsAllowed ? 0 : 1, receivedBytes: 0,
            totalBytes: downloadsAllowed ? LocalASRCatalog.model(for: selection)?.downloadBytes ?? 0 : 0)
        tasks[selection.engineID] = Task { [weak self, service] in
            do {
                if downloadsAllowed {
                    try await service.prepare(selection, language: language) { [weak self] value in
                        Task { @MainActor in
                            guard let self, self.generations[selection.engineID] == generation else { return }
                            self.progress[selection.engineID] = value
                        }
                    }
                } else { try await service.verifyInstalled(selection, language: language) }
            } catch {
                guard let self else { return }
                if !(error is CancellationError), !Task.isCancelled {
                    lastError = error as? LocalASRFailure ?? .engineFailed
                }
            }
            guard let self else { return }
            generations[selection.engineID] = nil
            tasks[selection.engineID] = nil
            progress[selection.engineID] = nil
            await refresh(language: currentLanguage)
        }
    }

    func cancelPreparation(_ selection: LocalASRSelection) {
        generations[selection.engineID] = nil
        progress[selection.engineID] = nil
        tasks[selection.engineID]?.cancel()
    }

    func remove(_ selection: LocalASRSelection) async {
        guard tasks[selection.engineID] == nil else { return }
        do { try await service.remove(selection); lastError = nil } catch {
            lastError = error as? LocalASRFailure ?? .engineFailed
        }
        await refresh()
    }

    func recordFallback(_ failure: LocalASRFailure?) { lastFallback = failure }
}
