/// A second cloud variant is independent. Run it alongside the first one only when
/// requested. Serialize local inference to keep the keyboard's memory use bounded.
struct RewritePair<Value: Sendable>: Sendable {
    let first: Value
    var second: Value?
    var missingAlternate = false

    static func generate(two: Bool, online: Bool,
                         write: @Sendable (Bool) async throws -> Value) async throws -> Self {
        try Task.checkCancellation()
        async let concurrent = two && online ? write(true) : nil
        let first = try await write(false)
        try Task.checkCancellation()
        guard two else { return Self(first: first) }
        do {
            let second: Value?
            if online { second = try await concurrent } else { second = try await write(true) }
            try Task.checkCancellation()
            return Self(first: first, second: second)
        } catch {
            try Task.checkCancellation()
            return Self(first: first, missingAlternate: true)
        }
    }
}
