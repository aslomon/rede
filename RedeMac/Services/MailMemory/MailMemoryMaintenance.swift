import Foundation

extension MailMemoryStore {
    func trash(threadKey: String, forManagement: Bool = false) throws -> TrashReceipt {
        try ioAccess.withManagement(forManagement) {
            try loadIfNeeded()
            guard let entry = entries[threadKey] else { throw MailMemoryFailure.invalidRecord }
            try flush()
            let record = try readRecord(entry)
            let paths = try removalPaths(entry, record: record)
            let receipts = try savedReceipts(), bundle = "maintenance/" + UUID().uuidString
            let receipt = try transaction { transaction in
                _ = try files.directory(bundle)
                for path in paths { try transaction.move(path, to: bundle + "/" + path) }
                let digest = try MailMemoryFiles.digest(files.root.appendingPathComponent(bundle))
                let destination = try transaction.trash(bundle)
                let receipt = TrashReceipt(id: UUID(), kind: .thread, threadKey: threadKey,
                                           trashedURL: destination, contentHash: digest, createdAt: now())
                try transaction.write("trash-receipts.json", data: encoder.encode(receipts + [receipt]))
                return receipt
            }
            entries[threadKey] = nil
            let chunks = Set(record.chunks.map(\.id))
            for id in chunks { vectors[id] = nil }
            vectorOrder.removeAll { chunks.contains($0) }
            finishMaintenance()
            markIndexDirty()
            return receipt
        }
    }

    func trashAll(confirmed: Bool, forManagement: Bool = false) throws -> TrashReceipt {
        try ioAccess.withManagement(forManagement) {
            guard ioAccess.isAllowed else { throw MailMemoryFailure.disabled }
            guard confirmed else { throw MailMemoryFailure.confirmationRequired }
            try loadIfNeeded()
            try flush()
            let receipts = try savedReceipts(), digest = try MailMemoryFiles.digest(files.root)
            let receipt = try transaction { transaction in
                let destination = try transaction.trash("")
                try transaction.createRoot()
                let receipt = TrashReceipt(id: UUID(), kind: .all, threadKey: nil, trashedURL: destination,
                                           contentHash: digest, createdAt: now())
                try transaction.write("trash-receipts.json", data: encoder.encode(receipts + [receipt]))
                return receipt
            }
            indexTask?.cancel(); indexTask = nil
            entries = [:]; vectors = [:]; vectorOrder = []; indexDirty = false
            finishMaintenance()
            return receipt
        }
    }

    func restore(_ receipt: TrashReceipt, forManagement: Bool = false) throws {
        try ioAccess.withManagement(forManagement) {
            try loadIfNeeded()
            let receipts = try savedReceipts()
            guard receipts.contains(receipt) else { throw MailMemoryFailure.invalidRecord }
            try files.validateTrash(receipt.trashedURL)
            guard try MailMemoryFiles.digest(receipt.trashedURL) == receipt.contentHash else {
                throw MailMemoryFailure.invalidRecord
            }
            try transaction { transaction in
                // The current ledger carries all pending receipts, including later consumption.
                if receipt.kind == .thread { try restoreThread(receipt, transaction: transaction) } else {
                    guard entries.isEmpty else { throw MailMemoryFailure.restoreConflict }
                    _ = try transaction.trash("")
                    try transaction.relocate(from: receipt.trashedURL, to: files.root)
                }
                let unique = Dictionary(receipts.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
                let remaining = unique.values.filter { $0.id != receipt.id }
                    .sorted { $0.id.uuidString < $1.id.uuidString }
                try transaction.write("trash-receipts.json", data: encoder.encode(remaining))
            }
            indexTask?.cancel(); indexTask = nil
            loaded = false
            ingestionPaused = false
            try ioAccess.withCommit { try loadIfNeeded() }
            invalidateQueries()
        }
    }

    private func removalPaths(_ entry: MailThreadMetadata, record: MailThreadRecord) throws -> [String] {
        let messageIDs = Set(record.messages.map(\.messageID))
        var paths = [entry.file]
        for path in try files.backupFiles() + files.list("recovery") {
            if let old = try? decoder.decode(MailThreadRecord.self, from: files.read(path)),
               !Set(old.messages.map(\.messageID)).isDisjoint(with: messageIDs) { paths.append(path) }
        }
        return paths
    }

    private func finishMaintenance() {
        ioAccess.withCommit { diskBytes = (try? files.storageBytes()) ?? diskBytes }
        ingestionPaused = false
        invalidateQueries()
        refreshStatus()
    }

    private func restoreThread(_ receipt: TrashReceipt, transaction: MailMemoryTransaction) throws {
        guard let key = receipt.threadKey, entries[key] == nil else { throw MailMemoryFailure.restoreConflict }
        let paths = try MailMemoryFiles.inventory(receipt.trashedURL)
        for path in paths {
            guard path.hasPrefix("threads/") || path.hasPrefix("backup/") || path.hasPrefix("recovery/"),
                  try !files.exists(path) else { throw MailMemoryFailure.restoreConflict }
        }
        for path in paths {
            try transaction.relocate(from: receipt.trashedURL.appendingPathComponent(path),
                                     to: files.root.appendingPathComponent(path))
        }
    }

    private func savedReceipts() throws -> [TrashReceipt] {
        guard try files.exists("trash-receipts.json") else { return [] }
        return try decoder.decode([TrashReceipt].self, from: files.read("trash-receipts.json"))
    }

    func trashReceipts(forManagement: Bool = false) throws -> [TrashReceipt] {
        try ioAccess.withManagement(forManagement) {
            guard ioAccess.isAllowed else { return [] }
            try loadIfNeeded()
            return try savedReceipts()
        }
    }
}
