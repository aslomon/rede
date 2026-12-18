import Foundation
import Security

/// The group file contains only a revocable reference and public model preferences.
/// A surviving Keychain item alone (e.g. after a reinstall) never enables networking.
struct CloudPermit: Sendable {
    struct Reference: Codable, Sendable {
        let id: UUID
        let model: String
        let effort: RewriteReasoningEffort?
    }

    let reference: Reference
    let key: String
    var id: UUID { reference.id }
    var allowed: @Sendable () -> Bool {
        { [id] in Self.currentID == id }
    }

    static var currentID: UUID? {
        let reference: Reference? = VoiceLink.read(.provider)
        return reference?.id
    }

    private static func query() throws -> [String: Any] {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "RedeSharedContainer") as? String,
              group.hasPrefix("group.") else { throw Failure.unavailable }
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "app.rede.phone.dictation",
                kSecAttrAccount as String: "openai",
                kSecAttrAccessGroup as String: group]
    }

    static func resolve(_ id: UUID?) throws -> CloudPermit? {
        guard let id else { return nil }
        guard let reference: Reference = VoiceLink.read(.provider), id == reference.id else {
            throw Failure.unavailable
        }
        var request = try query()
        request[kSecReturnData as String] = true
        request[kSecReturnAttributes as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let record = item as? [String: Any],
              record[kSecAttrGeneric as String] as? Data == Data(id.uuidString.utf8),
              let data = record[kSecValueData as String] as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { throw Failure.unavailable }
        return CloudPermit(reference: reference, key: key)
    }

    static func enable(key: String, model: String, effort: RewriteReasoningEffort?) throws {
        guard SpeechEndpoint.validatedKey(key) != nil else { throw Failure.unavailable }
        try revoke()
        let reference = Reference(id: UUID(), model: model, effort: effort)
        var record = try query()
        record[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        record[kSecValueData as String] = Data(key.utf8)
        record[kSecAttrGeneric as String] = Data(reference.id.uuidString.utf8)
        guard SecItemAdd(record as CFDictionary, nil) == errSecSuccess else { throw Failure.unavailable }
        do {
            try VoiceLink.write(reference, to: .provider)
            _ = try resolve(reference.id)
        } catch {
            try revoke()
            throw error
        }
    }

    static func revoke() throws {
        try VoiceLink.write(Reference?.none, to: .provider)
        let result = SecItemDelete(try query() as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw Failure.unavailable }
    }

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { "OpenAI ist nicht freigegeben. prüfe die einstellungen in rede." }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let config = OpenAIRewriteProvider.sessionConfiguration(for: reference.effort)
        config.urlCredentialStorage = nil
        let session = URLSession(configuration: config, delegate: NoTextRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        try Task.checkCancellation()
        guard allowed() else { throw Failure.unavailable }
        let result = try await session.data(for: request)
        guard allowed() else { throw Failure.unavailable }
        return result
    }

    var writer: OpenAIRewriteProvider {
        OpenAIRewriteProvider(modelID: reference.model, reasoningEffort: reference.effort, apiKey: key,
                              isRemoteAllowed: allowed, transport: { try await self.send($0) })
    }
}

private final class NoTextRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

enum RewriteRequestAuthorization {
    static func check() throws { try Task.checkCancellation() }
}
