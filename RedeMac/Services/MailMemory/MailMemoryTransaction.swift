import Foundation

/// Synchronous compensating transaction. Cancellation is checked before entry, never between its moves.
final class MailMemoryTransaction {
    private let files: MailMemoryFiles
    private var undo: [() throws -> Void] = []

    init(files: MailMemoryFiles) { self.files = files }

    func write(_ relative: String, data: Data) throws {
        let previous = try files.exists(relative) ? files.read(relative) : nil
        undo.append { [files] in
            if let previous {
                try files.write(relative, data: previous)
            } else if try files.exists(relative) { try files.move(relative, into: "recovery") }
        }
        try files.write(relative, data: data)
    }

    func move(_ relative: String, to target: String) throws {
        try relocate(from: files.root.appendingPathComponent(relative), to: files.root.appendingPathComponent(target))
    }

    func relocate(from source: URL, to destination: URL) throws {
        try validate(source)
        try validate(destination)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw MailMemoryFailure.restoreConflict
        }
        if destination.path.hasPrefix(files.root.path + "/") {
            let parent = String(destination.deletingLastPathComponent().path.dropFirst(files.root.path.count + 1))
            _ = try files.directory(parent)
        }
        undo.append { [files] in
            if FileManager.default.fileExists(atPath: destination.path),
               !FileManager.default.fileExists(atPath: source.path) {
                files.observe(.move)
                try FileManager.default.moveItem(at: destination, to: source)
            }
        }
        files.observe(.move)
        try FileManager.default.moveItem(at: source, to: destination)
    }

    func trash(_ relative: String) throws -> URL {
        let source = relative.isEmpty ? files.root : files.root.appendingPathComponent(relative)
        let destination = try files.trash(relative)
        undo.append { [files] in
            guard !FileManager.default.fileExists(atPath: source.path) else {
                throw MailMemoryFailure.restoreConflict
            }
            files.observe(.move)
            try FileManager.default.moveItem(at: destination, to: source)
        }
        return destination
    }

    func createRoot() throws {
        guard !FileManager.default.fileExists(atPath: files.root.path) else {
            throw MailMemoryFailure.restoreConflict
        }
        undo.append { [files] in
            if FileManager.default.fileExists(atPath: files.root.path) { _ = try files.trash("") }
        }
        _ = try files.directory()
    }

    func rollback() throws {
        var failed = false
        for operation in undo.reversed() { do { try operation() } catch { failed = true } }
        if failed { throw MailMemoryFailure.ioFailure }
    }

    private func validate(_ url: URL) throws {
        if url.path == files.root.path || url.path.hasPrefix(files.root.path + "/") {
            try files.validate(url, allowRoot: true)
        } else { try files.validateTrash(url) }
    }
}

extension MailMemoryStore {
    func transaction<Value>(_ operation: (MailMemoryTransaction) throws -> Value) throws -> Value {
        try files.validate(files.root, allowRoot: true)
        return try ioAccess.withCommit {
            let transaction = MailMemoryTransaction(files: files)
            do { return try operation(transaction) } catch {
                let original = error
                try transaction.rollback()
                diskBytes = (try? files.storageBytes()) ?? diskBytes
                cachedState.totalBytes = diskBytes
                throw original
            }
        }
    }
}
