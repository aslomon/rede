import CryptoKit
import Foundation

/// All store IO passes a fresh opt-in and an ancestor-by-ancestor symlink guard.
struct MailMemoryFiles: Sendable {
    let root: URL
    let enabled: @Sendable () -> Bool
    let observe: @Sendable (MailMemoryOperation) -> Void
    let isCommitting: @Sendable () -> Bool

    func validate(_ url: URL, allowRoot: Bool = false) throws {
        guard enabled() else { throw MailMemoryFailure.disabled }
        if !isCommitting() { try Task.checkCancellation() }
        let rootPath = root.path
        let path = url.path
        guard root.isFileURL, url.isFileURL, !url.pathComponents.contains(".."),
              root.lastPathComponent == "v1", root.deletingLastPathComponent().lastPathComponent == "mail-memory",
              path.hasPrefix(rootPath + "/") || (allowRoot && path == rootPath) else {
            throw MailMemoryFailure.invalidPath
        }
        try Self.rejectSymlinks(url)
    }

    static func rejectSymlinks(_ url: URL) throws {
        // standardizedFileURL can rewrite physical /private/var to the /var symlink
        // after an item is created. Keep the validated lexical path stable instead.
        var ancestor = url
        while ancestor.path != "/" {
            if (try? ancestor.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                throw MailMemoryFailure.invalidPath
            }
            ancestor.deleteLastPathComponent()
        }
    }

    func directory(_ relative: String = "") throws -> URL {
        let url = relative.isEmpty ? root : root.appendingPathComponent(relative, isDirectory: true)
        try validate(url, allowRoot: true)
        try SecureFileWriter.ensureDirectory(at: url)
        return url
    }

    func read(_ relative: String) throws -> Data {
        let url = root.appendingPathComponent(relative)
        try validate(url)
        observe(.read)
        return try Data(contentsOf: url)
    }

    @discardableResult
    func write(_ relative: String, data: Data) throws -> Int64 {
        let url = root.appendingPathComponent(relative)
        try validate(url)
        _ = try directory(String(relative.split(separator: "/").dropLast().joined(separator: "/")))
        try validate(url)
        let previous = (try? attributes(relative).bytes) ?? 0
        try validate(url)
        observe(.write)
        try SecureFileWriter.write(data, to: url)
        return Int64(data.count) - previous
    }

    func exists(_ relative: String) throws -> Bool {
        let url = root.appendingPathComponent(relative)
        try validate(url)
        return FileManager.default.fileExists(atPath: url.path)
    }

    func threadFiles() throws -> [String] {
        try list("threads")
    }

    func list(_ relative: String) throws -> [String] {
        let url = root.appendingPathComponent(relative)
        try validate(url)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        observe(.read)
        return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            .map { relative + "/" + $0.lastPathComponent }.sorted()
    }

    func attributes(_ relative: String) throws -> (bytes: Int64, modified: Date) {
        let url = root.appendingPathComponent(relative)
        try validate(url)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
        guard values.isRegularFile == true else { throw MailMemoryFailure.invalidPath }
        return (Int64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast)
    }

    func move(_ relative: String, into directory: String) throws {
        let source = root.appendingPathComponent(relative)
        let destination = try self.directory(directory)
            .appendingPathComponent(UUID().uuidString + "-" + source.lastPathComponent)
        try validate(source)
        try validate(destination)
        observe(.move)
        try FileManager.default.moveItem(at: source, to: destination)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func fileName(key: String) -> String { String(hash(Data(key.utf8)).prefix(32)) + ".json" }

    func storageBytes() throws -> Int64 {
        try validate(root, allowRoot: true)
        guard let iterator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let url as URL in iterator {
            try validate(url)
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values.isRegularFile == true { total += Int64(values.fileSize ?? 0) }
        }
        return total
    }
}
