import Foundation

struct MailChunk: Codable, Sendable, Equatable {
    let id: String
    let messageID: String
    /// Unicode scalar offsets into the message body.
    let range: Range<Int>
    var vector: Data?
    var embeddingModel: String?
    var dim: Int?
}

struct MailThreadRecord: Codable, Sendable, Equatable {
    var schema = 1
    var threadKey: String
    var subjectNormalized: String
    var messages: [MailMessageRecord]
    var chunks: [MailChunk]
    var firstCapturedAt: Date
    var lastCapturedAt: Date
}

enum MailMemoryFailure: String, Error, Codable, Equatable, Sendable {
    case disabled, invalidPath, invalidRecord, ioFailure, corrupt, cancelled, restoreConflict, confirmationRequired
}

struct UpsertResult: Equatable, Sendable {
    enum Disposition: Equatable, Sendable { case disabled, notEligible, unchanged, stored, capReached, failed }
    var disposition: Disposition
    var threadKeys: [String] = []
    var failure: MailMemoryFailure?
}

struct StoreState: Equatable, Sendable {
    enum Status: Equatable, Sendable { case disabled, notLoaded, ready, capReached, unavailable }
    var status: Status
    var threadCount = 0
    var totalBytes: Int64 = 0
    var quarantinedFiles = 0
    var failure: MailMemoryFailure?
}

struct MailQuery: Sendable {
    enum Scope: Sendable { case email, other }
    var scope: Scope = .other
    var text = ""
    var referencedIDs: [String] = []
    var participants: [String] = []
    var dateRange: DateInterval?
    /// Live messages replace stored versions with the same ID; they are never persisted by search.
    var currentMessages: [MailMessageRecord] = []
    var embedding: [Double]?
    var embeddingTag: MailEmbeddingTag?
    var maximumCharacters = 20_000
}

struct MailThreadMatch: Sendable {
    enum Source: Sendable { case exactReference, lexical, embedding }
    let threadKey: String
    let messages: [MailMessageRecord]
    let score: Double
    let source: Source
}

struct MailThreadSummary: Equatable, Sendable {
    let threadKey: String
    let subject: String
    let participants: [String]
    let lastDate: Date
    let messageCount: Int
    let bytes: Int64
}

struct MailEmbeddingTag: Codable, Hashable, Sendable {
    let model: String
    let version: String
    let dimensions: Int
}

/// Supplied only for an already ready local client. The store never starts a model or downloads it.
struct MailReadyEmbeddingClient: Sendable {
    let tag: MailEmbeddingTag
    let embed: @Sendable (String) async throws -> [Double]
}

struct TrashReceipt: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case thread, all }
    let id: UUID
    let kind: Kind
    let threadKey: String?
    let trashedURL: URL
    let contentHash: String
    let createdAt: Date
}

enum MailMemoryOperation: Sendable { case read, write, move, trash }

struct MailMemoryLimits: Sendable {
    var bytes: Int64 = 2_000_000_000
    var threads = 20_000
}
