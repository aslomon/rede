import CryptoKit
import Foundation

extension MailMemoryFiles {
    func validateTrash(_ url: URL) throws {
        guard enabled() else { throw MailMemoryFailure.disabled }
        if !isCommitting() { try Task.checkCancellation() }
        let directory = try FileManager.default.url(for: .trashDirectory, in: .userDomainMask,
                                                    appropriateFor: root.deletingLastPathComponent(), create: false)
        guard url.isFileURL, !url.pathComponents.contains(".."),
              url.path.hasPrefix(directory.path + "/") else { throw MailMemoryFailure.invalidPath }
        try Self.rejectSymlinks(url)
    }

    func trash(_ relative: String) throws -> URL {
        let source = relative.isEmpty ? root : root.appendingPathComponent(relative)
        try validate(source, allowRoot: true)
        observe(.trash)
        var destination: NSURL?
        try FileManager.default.trashItem(at: source, resultingItemURL: &destination)
        guard let destination else { throw MailMemoryFailure.ioFailure }
        return destination as URL
    }

    func moveOwned(_ relative: String, to target: String) throws {
        let source = root.appendingPathComponent(relative), destination = root.appendingPathComponent(target)
        try validate(source)
        try validate(destination)
        _ = try directory(String(target.split(separator: "/").dropLast().joined(separator: "/")))
        observe(.move)
        try FileManager.default.moveItem(at: source, to: destination)
    }

    func restoreFile(from source: URL, relative: String) throws {
        let destination = root.appendingPathComponent(relative)
        try validate(destination)
        try Self.rejectSymlinks(source)
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw MailMemoryFailure.restoreConflict }
        _ = try directory(String(relative.split(separator: "/").dropLast().joined(separator: "/")))
        observe(.move)
        try FileManager.default.moveItem(at: source, to: destination)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }

    static func inventory(_ directory: URL) throws -> [String] {
        try rejectSymlinks(directory)
        guard let iterator = FileManager.default.enumerator(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey]) else {
            throw MailMemoryFailure.ioFailure
        }
        var paths: [String] = []
        for case let url as URL in iterator {
            try rejectSymlinks(url)
            if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                paths.append(String(url.path.dropFirst(directory.path.count + 1)))
            }
        }
        return paths.sorted()
    }

    static func digest(_ directory: URL) throws -> String {
        var digest = SHA256()
        for relative in try inventory(directory) {
            let handle = try FileHandle(forReadingFrom: directory.appendingPathComponent(relative))
            defer { try? handle.close() }
            var file = SHA256()
            while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty { file.update(data: data) }
            digest.update(data: Data(relative.utf8))
            digest.update(data: Data([0]))
            digest.update(data: Data(file.finalize()))
        }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func backupFiles() throws -> [String] {
        try list("backup")
    }

    func restoreDirectory(from source: URL) throws {
        try validate(root, allowRoot: true)
        try Self.rejectSymlinks(source)
        observe(.move)
        try FileManager.default.moveItem(at: source, to: root)
        _ = try directory()
        let iterator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey])
        while let url = iterator?.nextObject() as? URL {
            try validate(url)
            let isDirectory = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
            try FileManager.default.setAttributes([.posixPermissions: isDirectory ? 0o700 : 0o600],
                                                  ofItemAtPath: url.path)
        }
    }
}
