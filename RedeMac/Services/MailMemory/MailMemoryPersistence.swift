import Foundation

struct MailThreadMetadata: Codable, Sendable {
    var threadKey: String
    var file: String
    var contentHash: String
    var subject: String
    var participants: [String]
    var identifiers: [String]
    var date: Date
    var count: Int
    var bytes: Int64
    var modified: Date
}

struct MailMemoryManifest: Codable, Sendable {
    var schema = 1
    var threads: [MailThreadMetadata]
}

extension MailMemoryStore {
    func loadIfNeeded() throws {
        guard ioAccess.isAllowed else { throw MailMemoryFailure.disabled }
        guard !loaded else { return }
        _ = try files.directory()
        _ = try files.directory("threads")
        let paths = try files.threadFiles()
        if let manifest = try loadManifest(), Set(manifest.threads.map(\.file)) == Set(paths),
           try manifest.threads.allSatisfy({ try metadataIsCurrent($0) }) {
            entries = Dictionary(uniqueKeysWithValues: manifest.threads.map { ($0.threadKey, $0) })
        } else {
            entries = [:]
            for path in paths {
                do {
                    let data = try files.read(path)
                    let record = try decodeRecord(data, path: path)
                    entries[record.threadKey] = try metadata(record, data: data)
                } catch is CancellationError { throw CancellationError()
                } catch let failure as MailMemoryFailure where failure == .disabled || failure == .invalidPath {
                    throw failure
                } catch { try files.move(path, into: "corrupt"); quarantineCount += 1 }
            }
            markIndexDirty()
        }
        diskBytes = try files.storageBytes()
        quarantineCount = try files.list("corrupt").count
        loaded = true
        refreshStatus()
    }

    private func loadManifest() throws -> MailMemoryManifest? {
        guard try files.exists("index.json") else { return nil }
        do {
            let value = try decoder.decode(MailMemoryManifest.self, from: files.read("index.json"))
            guard value.schema == 1, Set(value.threads.map(\.threadKey)).count == value.threads.count else {
                throw MailMemoryFailure.corrupt
            }
            return value
        } catch is CancellationError { throw CancellationError()
        } catch let failure as MailMemoryFailure where failure == .disabled || failure == .invalidPath {
            throw failure
        } catch { try files.move("index.json", into: "corrupt"); quarantineCount += 1; return nil }
    }

    private func metadataIsCurrent(_ value: MailThreadMetadata) throws -> Bool {
        guard value.file == "threads/" + MailMemoryFiles.fileName(key: value.threadKey) else { return false }
        let actual = try files.attributes(value.file)
        return actual.bytes == value.bytes && actual.modified == value.modified
    }

    func metadata(_ record: MailThreadRecord, data: Data) throws -> MailThreadMetadata {
        let path = "threads/" + MailMemoryFiles.fileName(key: record.threadKey)
        let attributes = try files.attributes(path)
        let participants = record.messages.flatMap { [$0.sender] + $0.recipients }
            .map { MailIdentity.normalizedAddress($0) ?? $0.lowercased() }
        return .init(threadKey: record.threadKey, file: path, contentHash: MailMemoryFiles.hash(data),
                     subject: record.subjectNormalized, participants: Array(Set(participants)).sorted(),
                     identifiers: record.messages.reduce(into: Set<String>()) {
                        $0.formUnion(MailThreadGraph.identifiers($1))
                     }.sorted(), date: record.messages.compactMap { $0.dateSent ?? $0.dateReceived }.max()
                        ?? record.lastCapturedAt,
                     count: record.messages.count, bytes: attributes.bytes, modified: attributes.modified)
    }

    func decodeRecord(_ data: Data, path: String) throws -> MailThreadRecord {
        let record = try decoder.decode(MailThreadRecord.self, from: data)
        let identifiers = record.messages.reduce(into: Set<String>()) { $0.formUnion(MailThreadGraph.identifiers($1)) }
        guard record.schema == 1, !record.messages.isEmpty, record.threadKey == identifiers.min(),
              MailThreadGraph.components(record.messages).count == 1,
              path == "threads/" + MailMemoryFiles.fileName(key: record.threadKey),
              Set(record.messages.map(\.messageID)).count == record.messages.count,
              record.messages.allSatisfy({ MailThreadGraph.normalized($0) == $0 }) else {
            throw MailMemoryFailure.corrupt
        }
        return record
    }

    func readRecord(_ entry: MailThreadMetadata) throws -> MailThreadRecord {
        let data = try files.read(entry.file)
        guard MailMemoryFiles.hash(data) == entry.contentHash else { throw MailMemoryFailure.corrupt }
        return try decodeRecord(data, path: entry.file)
    }

    func markIndexDirty() {
        indexDirty = true
        guard indexTask == nil else { return }
        indexTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            await self?.flushScheduled()
        }
    }

    private func flushScheduled() {
        indexTask = nil
        do { try flush() } catch { recordFailure(error) }
    }

    func flush() throws {
        guard ioAccess.isAllowed else { throw MailMemoryFailure.disabled }
        guard indexDirty else { return }
        let manifest = MailMemoryManifest(threads: entries.values.sorted { $0.threadKey < $1.threadKey })
        diskBytes += try files.write("index.json", data: encoder.encode(manifest))
        indexDirty = false
        refreshStatus()
    }

    func refreshStatus() {
        ingestionPaused = ingestionPaused || entries.count >= limits.threads || diskBytes >= limits.bytes
        cachedState = .init(status: ingestionPaused ? .capReached : .ready,
                            threadCount: entries.count, totalBytes: diskBytes, quarantinedFiles: quarantineCount)
    }

    func recordFailure(_ error: Error) {
        if error is CancellationError || error as? MailMemoryFailure == .cancelled
            || error as? MailMemoryFailure == .disabled { return }
        cachedState.status = .unavailable
        cachedState.failure = error as? MailMemoryFailure ?? .ioFailure
    }
}
