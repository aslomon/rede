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
    @ObservationIgnored private var generations: [String: UUID] = [:]

    init(service: any LocalASRServicing = LocalASRService.shared) { self.service = service }

    func state(for selection: LocalASRSelection?) -> LocalASRReadiness {
        guard let selection else { return .init(state: .unavailable) }
        return readiness[selection.engineID] ?? .init(state: .unavailable)
    }

    func refresh(language: String = "de") async {
        for model in LocalASRCatalog.models {
            readiness[model.id] = await service.readiness(model.selection, language: language)
        }
    }

    func prepare(_ selection: LocalASRSelection, language: String = "de") {
        guard tasks[selection.engineID] == nil else { return }
        let generation = UUID()
        generations[selection.engineID] = generation
        lastError = nil
        progress[selection.engineID] = .init(fraction: 0, receivedBytes: 0,
            totalBytes: LocalASRCatalog.model(for: selection)?.downloadBytes ?? 0)
        tasks[selection.engineID] = Task { [weak self, service] in
            do {
                try await service.prepare(selection, language: language) { [weak self] value in
                    Task { @MainActor in
                        guard let self, self.generations[selection.engineID] == generation else { return }
                        self.progress[selection.engineID] = value
                    }
                }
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
            await refresh(language: language)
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
