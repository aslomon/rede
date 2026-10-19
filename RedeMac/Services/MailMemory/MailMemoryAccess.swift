import Foundation

extension MailMemoryStore {
    /// Warmup stays in the background; management is an explicit user gesture, never automatic capture.
    func open(forManagement: Bool = false) -> StoreState {
        ioAccess.withManagement(forManagement) {
            guard ioAccess.isAllowed else { return state }
            do { try loadIfNeeded() } catch { recordFailure(error) }
            return cachedState
        }
    }

    func threads(offset: Int = 0, limit: Int = 100, forManagement: Bool = false) -> [MailThreadSummary] {
        ioAccess.withManagement(forManagement) {
            guard ioAccess.isAllowed, offset >= 0, limit > 0 else { return [] }
            do {
                try loadIfNeeded()
                return entries.values.sorted {
                    $0.date == $1.date ? $0.threadKey < $1.threadKey : $0.date > $1.date
                }.dropFirst(offset).prefix(min(limit, 200)).map {
                    .init(threadKey: $0.threadKey, subject: $0.subject, participants: $0.participants,
                          lastDate: $0.date, messageCount: $0.count, bytes: $0.bytes)
                }
            } catch { recordFailure(error); return [] }
        }
    }
}

/// A synchronous actor operation cannot suspend or admit automatic ingest while this lease is active.
final class MailMemoryIOAccess: @unchecked Sendable {
    private let lock = NSLock()
    private let isEnabled: @Sendable () -> Bool
    private var managementLeases = 0
    private var commits = 0

    init(isEnabled: @escaping @Sendable () -> Bool) { self.isEnabled = isEnabled }
    var isAllowed: Bool { isEnabled() || lock.withLock { managementLeases > 0 || commits > 0 } }
    var isCommitting: Bool { lock.withLock { commits > 0 } }

    func withCommit<Value>(_ operation: () throws -> Value) rethrows -> Value {
        lock.withLock { commits += 1 }
        defer { lock.withLock { commits -= 1 } }
        return try operation()
    }

    func withManagement<Value>(_ requested: Bool, _ operation: () throws -> Value) rethrows -> Value {
        if requested { lock.withLock { managementLeases += 1 } }
        defer { if requested { lock.withLock { managementLeases -= 1 } } }
        return try operation()
    }
}
