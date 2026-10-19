import Foundation

struct MailCachedVector: Sendable {
    let tag: MailEmbeddingTag
    let values: [Double]
}

extension MailMemoryStore {
    func search(_ query: MailQuery) async -> [MailThreadMatch] {
        guard enabled(), query.scope == .email, query.maximumCharacters > 0 else { return [] }
        do {
            try Task.checkCancellation()
            try loadIfNeeded()
            let key = try queryKey(query)
            if let cached = queryCache[key] { cacheQuery(key, matches: cached); return enabled() ? cached : [] }
            let wanted = Set(query.referencedIDs.prefix(200).compactMap(MailIdentity.normalizedMessageID))
            let candidates = entries.values.filter { MailMemoryRanking.matches($0, query: query) }
                .sorted { $0.date > $1.date }
            let exact = candidates.filter { !Set($0.identifiers).isDisjoint(with: wanted) }
            var results = try rank(exact.isEmpty ? Array(candidates.prefix(32)) : Array(exact.prefix(32)),
                                   query: query, exact: !exact.isEmpty)
            results.sort { $0.score > $1.score }
            let bounded = Array(results.prefix(1))
            cacheQuery(key, matches: bounded)
            return enabled() ? bounded : []
        } catch { recordFailure(error); return [] }
    }

    private func rank(_ candidates: [MailThreadMetadata], query: MailQuery,
                      exact: Bool) throws -> [MailThreadMatch] {
        try candidates.compactMap { entry in
            let record = try readRecord(entry)
            if exact {
                let wanted = Set(query.referencedIDs.compactMap(MailIdentity.normalizedMessageID))
                let actual = record.messages.reduce(into: Set<String>()) {
                    $0.formUnion(MailThreadGraph.identifiers($1))
                }
                guard !actual.isDisjoint(with: wanted) else { return nil }
            }
            var source: MailThreadMatch.Source = exact ? .exactReference : .lexical
            var score = exact ? 1 : MailMemoryRanking.lexical(record, text: query.text)
            if !exact, let semantic = semanticScore(record, query: query), semantic > score {
                score = semantic
                source = .embedding
            }
            guard score >= 0.72 else { return nil }
            return MailThreadMatch(threadKey: record.threadKey,
                messages: MailMemoryRanking.bounded(record.messages, query: query), score: score, source: source)
        }
    }

    private func semanticScore(_ record: MailThreadRecord, query: MailQuery) -> Double? {
        guard let tag = query.embeddingTag, let vector = query.embedding,
              vector.count == tag.dimensions, vector.count <= 8192, vector.allSatisfy(\.isFinite) else { return nil }
        return record.chunks.compactMap { chunk -> Double? in
            guard let stored = vectors[chunk.id], stored.tag == tag else { return nil }
            return MailMemoryRanking.cosine(vector, stored.values)
        }.max()
    }

    func cacheEmbeddings(using client: MailReadyEmbeddingClient) async throws -> Int {
        guard enabled() else { throw MailMemoryFailure.disabled }
        guard isIdle(), client.tag.dimensions > 0, client.tag.dimensions <= 8192 else { return 0 }
        try loadIfNeeded()
        let capturedGeneration = generation
        var completed = 0
        for entry in entries.values.sorted(by: { $0.date > $1.date }).prefix(32) {
            let record = try readRecord(entry)
            for chunk in record.chunks where vectors[chunk.id]?.tag != client.tag {
                guard enabled(), isIdle(), generation == capturedGeneration else { return completed }
                try Task.checkCancellation()
                let text = MailMemoryRanking.chunkText(chunk, messages: record.messages)
                let values = try await client.embed(text)
                try Task.checkCancellation()
                guard enabled(), isIdle(), generation == capturedGeneration else { return completed }
                guard values.count == client.tag.dimensions, values.allSatisfy(\.isFinite) else {
                    throw MailMemoryFailure.invalidRecord
                }
                cacheVector(chunk.id, tag: client.tag, values: values)
                completed += 1
                if completed == 8 { return completed }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        return completed
    }

    func invalidateQueries() {
        generation += 1
        queryCache = [:]
        queryOrder = []
    }

    private func cacheVector(_ id: String, tag: MailEmbeddingTag, values: [Double]) {
        vectors[id] = .init(tag: tag, values: values)
        vectorOrder.removeAll { $0 == id }
        vectorOrder.append(id)
        while vectorOrder.count > 1024 { vectors[vectorOrder.removeFirst()] = nil }
        queryCache = [:]; queryOrder = []
    }

    private func cacheQuery(_ key: String, matches: [MailThreadMatch]) {
        queryOrder.removeAll { $0 == key }
        queryOrder.append(key)
        queryCache[key] = matches
        while queryOrder.count > 8 { queryCache[queryOrder.removeFirst()] = nil }
    }

    private func queryKey(_ query: MailQuery) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: [
            "text": query.text, "ids": query.referencedIDs, "participants": query.participants,
            "range": [query.dateRange?.start.timeIntervalSince1970 ?? 0,
                      query.dateRange?.end.timeIntervalSince1970 ?? 0],
            "current": MailMemoryFiles.hash(try encoder.encode(query.currentMessages)),
            "vector": query.embedding.flatMap { $0.allSatisfy(\.isFinite) ? $0 : nil } ?? [],
            "tag": MailMemoryFiles.hash(try encoder.encode(query.embeddingTag)),
            "limit": query.maximumCharacters, "generation": generation
        ], options: [.sortedKeys])
        return MailMemoryFiles.hash(data)
    }
}

enum MailMemoryRanking {
    static func matches(_ entry: MailThreadMetadata, query: MailQuery) -> Bool {
        if let range = query.dateRange, !range.contains(entry.date) { return false }
        let parties = Set(query.participants.map { MailIdentity.normalizedAddress($0) ?? $0.lowercased() })
        return parties.isEmpty || !parties.isDisjoint(with: entry.participants)
    }

    static func lexical(_ record: MailThreadRecord, text: String) -> Double {
        let wanted = tokens(String(text.prefix(4096)))
        guard !wanted.isEmpty else { return 0 }
        var body = record.subjectNormalized
        for message in record.messages.reversed() where body.count < 64_000 {
            body += " " + String(message.text.prefix(64_000 - body.count))
        }
        return Double(wanted.intersection(tokens(body)).count) / Double(wanted.count)
    }

    static func tokens(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
    }

    static func bounded(_ stored: [MailMessageRecord], query: MailQuery) -> [MailMessageRecord] {
        let current = Dictionary(query.currentMessages.map { ($0.messageID, $0) }, uniquingKeysWith: { _, new in new })
        var remaining = min(96_000, query.maximumCharacters)
        var result: [MailMessageRecord] = []
        for original in stored.reversed() where remaining > 0 && result.count < 200 {
            var message = current[original.messageID] ?? original
            if message.text.count > remaining {
                message.text = String(message.text.prefix(remaining))
                message.textTruncated = true
            }
            remaining -= message.text.count
            result.append(message)
        }
        return result.reversed()
    }

    static func chunkText(_ chunk: MailChunk, messages: [MailMessageRecord]) -> String {
        guard let message = messages.first(where: { $0.messageID == chunk.messageID }) else { return "" }
        let scalars = Array(message.text.unicodeScalars)
        guard chunk.range.lowerBound >= 0, chunk.range.upperBound <= scalars.count else { return "" }
        return String(String.UnicodeScalarView(scalars[chunk.range]))
    }

    static func cosine(_ lhs: [Double], _ rhs: [Double]) -> Double {
        guard lhs.count == rhs.count, !lhs.isEmpty else { return 0 }
        let dot = zip(lhs, rhs).reduce(0) { $0 + $1.0 * $1.1 }
        let magnitude = sqrt(lhs.reduce(0) { $0 + $1 * $1 } * rhs.reduce(0) { $0 + $1 * $1 })
        return magnitude > 0 && magnitude.isFinite ? min(1, max(-1, dot / magnitude)) : 0
    }
}
