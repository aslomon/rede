import Foundation

private struct ExistingMailComponent {
    let records: [MailThreadRecord]
    let metadata: [MailThreadMetadata]
    let identifiers: Set<String>
}

actor MailMemoryStore {
    let files: MailMemoryFiles
    let enabled: @Sendable () -> Bool
    let ioAccess: MailMemoryIOAccess
    let limits: MailMemoryLimits
    let now: @Sendable () -> Date
    let isIdle: @Sendable () -> Bool
    let encoder: JSONEncoder
    let decoder = JSONDecoder()
    var loaded = false
    var entries: [String: MailThreadMetadata] = [:]
    var cachedState = StoreState(status: .notLoaded)
    var indexTask: Task<Void, Never>?
    var indexDirty = false
    var quarantineCount = 0
    var diskBytes: Int64 = 0
    var ingestionPaused = false
    var generation = 0
    var vectors: [String: MailCachedVector] = [:]
    var vectorOrder: [String] = []
    var queryCache: [String: [MailThreadMatch]] = [:]
    var queryOrder: [String] = []

    init(rootURL: URL = AppSupportPaths.mailMemoryDirectoryURL,
         isEnabled: @escaping @Sendable () -> Bool = { false },
         limits: MailMemoryLimits = .init(), now: @escaping @Sendable () -> Date = { Date() },
         isIdle: @escaping @Sendable () -> Bool = { false },
         onOperation: @escaping @Sendable (MailMemoryOperation) -> Void = { _ in }) {
        self.enabled = isEnabled
        self.limits = limits
        self.now = now
        self.isIdle = isIdle
        let access = MailMemoryIOAccess(isEnabled: isEnabled)
        ioAccess = access
        files = .init(root: rootURL, enabled: { access.isAllowed }, observe: onOperation,
                      isCommitting: { access.isCommitting })
        encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
    }

    var state: StoreState { enabled() ? cachedState : .init(status: .disabled) }

    func upsert(_ snapshot: MailThreadSnapshot) async -> UpsertResult {
        guard enabled() else { return .init(disposition: .disabled) }
        guard snapshot.persistenceEligible else { return .init(disposition: .notEligible) }
        do {
            try Task.checkCancellation()
            try validate(snapshot)
            try loadIfNeeded()
            let incoming = snapshot.messages.map(MailThreadGraph.normalized)
            var keys: [String] = [], changed = false
            for component in MailThreadGraph.components(incoming) {
                let result = try persist(component: component, incoming: incoming, capturedAt: snapshot.capturedAt)
                if result.disposition == .capReached { return result }
                keys += result.threadKeys
                changed = changed || result.disposition == .stored
            }
            return .init(disposition: changed ? .stored : .unchanged, threadKeys: Set(keys).sorted())
        } catch {
            recordFailure(error)
            return .init(disposition: enabled() ? .failed : .disabled,
                         failure: error is CancellationError ? .cancelled : (error as? MailMemoryFailure ?? .ioFailure))
        }
    }

    private func validate(_ snapshot: MailThreadSnapshot) throws {
        guard snapshot.messages.count <= 200,
              snapshot.messages.reduce(0, { $0 + $1.text.unicodeScalars.count }) <= 2_000_000,
              snapshot.messages.allSatisfy({ $0.text.unicodeScalars.count <= 200_000 && $0.messageID.utf8.count <= 4096
                && $0.references.count <= 200 && $0.references.allSatisfy { $0.utf8.count <= 4096 } }) else {
            throw MailMemoryFailure.invalidRecord
        }
    }

    private func persist(component: Set<String>, incoming: [MailMessageRecord],
                         capturedAt: Date) throws -> UpsertResult {
        let existing = try existingComponent(component)
        let previous = existing.records, affected = existing.metadata
        let identifiers = existing.identifiers
        let relevant = incoming.filter { !MailThreadGraph.identifiers($0).isDisjoint(with: identifiers) }
        let merged = MailThreadGraph.merged(previous, incoming: relevant, at: capturedAt)
        if previous.count == 1, MailThreadGraph.unchanged(previous[0], merged) {
            return .init(disposition: .unchanged, threadKeys: [merged.threadKey])
        }
        let records = MailThreadGraph.split(merged)
        let keys = Set(records.map(\.threadKey))
        guard keys.allSatisfy({ key in entries[key] == nil || affected.contains { $0.threadKey == key } }) else {
            throw MailMemoryFailure.invalidRecord
        }
        let data = try records.map(encoder.encode)
        var projected = diskBytes + data.reduce(0) { $0 + Int64($1.count) }
        for old in affected where keys.contains(old.threadKey) {
            let backup = "backup/" + MailMemoryFiles.fileName(key: old.threadKey) + ".bak"
            projected -= (try? files.attributes(backup).bytes) ?? 0
        }
        guard !ingestionPaused, projected <= limits.bytes,
              entries.count - affected.count + records.count <= limits.threads else {
            ingestionPaused = true
            cachedState.status = .capReached
            return .init(disposition: .capReached)
        }
        try writeRecords(records, data: data, replacing: affected)
        return .init(disposition: .stored, threadKeys: keys.sorted())
    }

    private func existingComponent(_ component: Set<String>) throws -> ExistingMailComponent {
        var ids = component, previous: [MailThreadRecord] = [], affected: [MailThreadMetadata] = []
        var remaining = Array(entries.values), changed = true
        while changed {
            changed = false
            for index in remaining.indices.reversed() where !Set(remaining[index].identifiers).isDisjoint(with: ids) {
                let entry = remaining.remove(at: index)
                let record = try readRecord(entry)
                let actual = record.messages.reduce(into: Set<String>()) {
                    $0.formUnion(MailThreadGraph.identifiers($1))
                }
                guard !actual.isDisjoint(with: ids) else {
                    entries[entry.threadKey] = try metadata(record, data: files.read(entry.file))
                    markIndexDirty()
                    continue
                }
                previous.append(record); affected.append(entry); ids.formUnion(actual); changed = true
            }
        }
        return .init(records: previous, metadata: affected, identifiers: ids)
    }

    private func writeRecords(_ records: [MailThreadRecord], data: [Data], replacing: [MailThreadMetadata]) throws {
        let keys = Set(records.map(\.threadKey))
        let originals = try replacing.map { try files.read($0.file) }
        let result = try transaction { transaction in
            for (old, bytes) in zip(replacing, originals) {
                let name = MailMemoryFiles.fileName(key: old.threadKey)
                if keys.contains(old.threadKey) {
                    try transaction.write("backup/" + name + ".bak", data: bytes)
                } else { try transaction.move(old.file, to: "backup/" + UUID().uuidString + "-" + name) }
            }
            for (record, bytes) in zip(records, data) {
                try transaction.write("threads/" + MailMemoryFiles.fileName(key: record.threadKey), data: bytes)
            }
            return try records.enumerated().map { try metadata($0.element, data: data[$0.offset]) }
        }
        for old in replacing { entries[old.threadKey] = nil }
        for entry in result { entries[entry.threadKey] = entry }
        ioAccess.withCommit { diskBytes = (try? files.storageBytes()) ?? diskBytes }
        invalidateQueries()
        refreshStatus()
        markIndexDirty()
    }

    func thread(key: String) -> MailThreadRecord? {
        guard enabled() else { return nil }
        do { try loadIfNeeded(); return try entries[key].map(readRecord) } catch {
            recordFailure(error)
            return nil
        }
    }

    func messages(ids: [String]) -> [MailMessageRecord] {
        guard enabled() else { return [] }
        do {
            try loadIfNeeded()
            let wanted = Set(ids.prefix(200).compactMap(MailIdentity.normalizedMessageID))
            return try entries.values.filter { !Set($0.identifiers).isDisjoint(with: wanted) }
                .flatMap { try readRecord($0).messages.filter { wanted.contains($0.messageID) } }
        } catch { recordFailure(error); return [] }
    }

}
