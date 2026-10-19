import Foundation

enum MailThreadGraph {
    static func identifiers(_ message: MailMessageRecord) -> Set<String> {
        Set(([message.messageID] + message.references + [message.inReplyTo].compactMap { $0 })
            .compactMap(MailIdentity.normalizedMessageID))
    }

    static func components(_ messages: [MailMessageRecord]) -> [Set<String>] {
        var groups: [Set<String>] = []
        for message in messages {
            var group = identifiers(message)
            for index in groups.indices.reversed() where !groups[index].isDisjoint(with: group) {
                group.formUnion(groups.remove(at: index))
            }
            groups.append(group)
        }
        return groups.sorted { ($0.min() ?? "") < ($1.min() ?? "") }
    }

    static func normalized(_ message: MailMessageRecord) -> MailMessageRecord {
        let id = MailIdentity.normalizedMessageID(message.messageID)
            ?? MailIdentity.syntheticMessageID(sender: message.sender, dateSent: message.dateSent, text: message.text)
        return .init(messageID: id, references: message.references.compactMap(MailIdentity.normalizedMessageID),
                     inReplyTo: message.inReplyTo.flatMap(MailIdentity.normalizedMessageID),
                     subject: message.subject, sender: message.sender, recipients: message.recipients,
                     dateSent: message.dateSent, dateReceived: message.dateReceived, mailboxName: message.mailboxName,
                     text: message.text, textTruncated: message.textTruncated,
                     contentHash: MailMessageRecord.contentHash(subject: message.subject, sender: message.sender,
                                                              text: message.text),
                     capturedAt: message.capturedAt, provenance: message.provenance)
    }

    static func stable(_ message: MailMessageRecord) -> MailMessageRecord {
        var value = message
        value.capturedAt = Date(timeIntervalSince1970: 0)
        value.provenance = .viewerVisible
        return value
    }

    static func merged(_ previous: [MailThreadRecord], incoming: [MailMessageRecord],
                       at date: Date) -> MailThreadRecord {
        var messages: [String: MailMessageRecord] = [:]
        for record in previous { for message in record.messages { messages[message.messageID] = message } }
        for message in incoming where messages[message.messageID].map(stable) != stable(message) {
            messages[message.messageID] = message
        }
        let ordered = messages.values.sorted {
            let lhs = $0.dateSent ?? $0.dateReceived ?? $0.capturedAt
            let rhs = $1.dateSent ?? $1.dateReceived ?? $1.capturedAt
            return lhs == rhs ? $0.messageID < $1.messageID : lhs < rhs
        }
        let ids = ordered.reduce(into: Set<String>()) { $0.formUnion(identifiers($1)) }
        return .init(threadKey: ids.min() ?? "",
                     subjectNormalized: MailIdentity.normalizedSubject(ordered.last?.subject ?? ""),
                     messages: ordered, chunks: ordered.flatMap(chunks),
                     firstCapturedAt: previous.map(\.firstCapturedAt).min() ?? date, lastCapturedAt: date)
    }

    static func split(_ record: MailThreadRecord) -> [MailThreadRecord] {
        components(record.messages).map { identifiers in
            var component = record
            component.threadKey = identifiers.min() ?? ""
            component.messages = record.messages.filter { !self.identifiers($0).isDisjoint(with: identifiers) }
            let ids = Set(component.messages.map(\.messageID))
            component.chunks = record.chunks.filter { ids.contains($0.messageID) }
            component.subjectNormalized = MailIdentity.normalizedSubject(component.messages.last?.subject ?? "")
            return component
        }
    }

    static func unchanged(_ lhs: MailThreadRecord, _ rhs: MailThreadRecord) -> Bool {
        lhs.threadKey == rhs.threadKey && lhs.messages.map(stable) == rhs.messages.map(stable)
    }

    static func chunks(_ message: MailMessageRecord) -> [MailChunk] {
        let count = message.text.unicodeScalars.count
        return stride(from: 0, to: count, by: 2000).map { start in
            let key = "\(message.messageID):\(message.contentHash):\(start)"
            return MailChunk(id: MailMemoryFiles.hash(Data(key.utf8)), messageID: message.messageID,
                             range: start..<min(start + 2000, count))
        }
    }
}
