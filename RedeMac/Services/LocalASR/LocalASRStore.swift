import Foundation

struct LocalASRStore: Sendable {
    struct Verification: Codable, Equatable, Sendable {
        let selection: LocalASRSelection
        let build: String
        let testedAt: Date
        let artifact: String
        let finalTextTrusted: Bool
    }

    let root: URL
    private let sha256: @Sendable (URL) throws -> String

    init(root: URL, sha256: @escaping @Sendable (URL) throws -> String = {
        try LlamaCppDownloadService.sha256Hex(for: $0)
    }) {
        self.root = root
        self.sha256 = sha256
    }

    static var `default`: Self {
        .init(root: AppSupportPaths.localModelsDirectoryURL.appendingPathComponent("asr", isDirectory: true))
    }

    func modelDirectory(for model: LocalASRModelDescriptor) throws -> URL {
        let selection = model.selection
        guard [selection.engineID, selection.modelID, selection.version].allSatisfy(Self.safeComponent),
              model.files.allSatisfy({ Self.safeComponent($0.name) }) else { throw LocalASRFailure.integrity }
        let directory = root.appendingPathComponent(selection.engineID, isDirectory: true)
            .appendingPathComponent("\(selection.modelID)@\(selection.version)", isDirectory: true)
        try requireOwned(directory)
        return directory
    }

    func makePartialDirectory(for model: LocalASRModelDescriptor) throws -> URL {
        let final = try modelDirectory(for: model)
        let partial = final.deletingLastPathComponent().appendingPathComponent("partial-\(UUID().uuidString)")
        try requireOwned(partial)
        try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: true)
        return partial
    }

    func isInstalled(_ model: LocalASRModelDescriptor) throws -> Bool {
        let directory = try modelDirectory(for: model)
        guard FileManager.default.fileExists(atPath: directory.path) else { return false }
        do { try verifyFiles(model, in: directory); return true } catch { return false }
    }

    func promote(_ partial: URL, for model: LocalASRModelDescriptor) throws {
        try requireOwned(partial)
        try verifyFiles(model, in: partial)
        let final = try modelDirectory(for: model)
        guard !FileManager.default.fileExists(atPath: final.path) else { throw LocalASRFailure.integrity }
        try FileManager.default.moveItem(at: partial, to: final)
    }

    func verification(for model: LocalASRModelDescriptor, build: String) throws -> Verification? {
        do {
            return try validatedInstallation(for: model, build: build).verification
        } catch LocalASRFailure.assetsMissing {
            return nil
        }
    }

    func validatedInstallation(for model: LocalASRModelDescriptor, build: String) throws
        -> (directory: URL, verification: Verification?) {
        let directory = try modelDirectory(for: model)
        guard FileManager.default.fileExists(atPath: directory.path) else { throw LocalASRFailure.assetsMissing }
        do {
            try verifyFiles(model, in: directory)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LocalASRFailure.assetsMissing
        }
        return (directory, readVerification(for: model, build: build, in: directory))
    }

    func verifiedModelDirectory(for model: LocalASRModelDescriptor, build: String) throws -> URL {
        let installation = try validatedInstallation(for: model, build: build)
        guard installation.verification != nil else { throw LocalASRFailure.notVerified }
        return installation.directory
    }

    private func readVerification(for model: LocalASRModelDescriptor, build: String, in directory: URL)
        -> Verification? {
        let url = directory.appendingPathComponent("verification.json")
        guard (try? requireOwned(url)) != nil,
              (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
              let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(Verification.self, from: data),
              record.selection == model.selection, record.build == build,
              record.artifact == artifactIdentity(model) else { return nil }
        return record
    }

    func markVerified(_ model: LocalASRModelDescriptor, build: String, finalTextTrusted: Bool) throws {
        try Task.checkCancellation()
        let directory = try modelDirectory(for: model)
        if model.kind == .osManaged {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try verifyFiles(model, in: directory)
        let record = Verification(selection: model.selection, build: build, testedAt: Date(),
                                  artifact: artifactIdentity(model), finalTextTrusted: finalTextTrusted)
        let data = try JSONEncoder().encode(record)
        let url = directory.appendingPathComponent("verification.json")
        try requireOwned(url)
        try SecureFileWriter.write(data, to: url)
    }

    func discardPartial(_ directory: URL) throws {
        try requireOwned(directory)
        guard directory.lastPathComponent.hasPrefix("partial-") else { throw LocalASRFailure.integrity }
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.trashItem(at: directory, resultingItemURL: nil)
        }
    }

    func remove(_ model: LocalASRModelDescriptor) throws {
        let directory = try modelDirectory(for: model)
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.trashItem(at: directory, resultingItemURL: nil)
        }
    }

    private func verifyFiles(_ model: LocalASRModelDescriptor, in directory: URL) throws {
        for file in model.files {
            try Task.checkCancellation()
            let url = directory.appendingPathComponent(file.name)
            try requireOwned(url)
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .fileSizeKey, .isRegularFileKey])
            guard values.isSymbolicLink != true, values.isRegularFile == true,
                  values.fileSize == Int(file.bytes),
                  try sha256(url) == file.sha256 else {
                throw LocalASRFailure.integrity
            }
        }
        try Task.checkCancellation()
    }

    private func artifactIdentity(_ model: LocalASRModelDescriptor) -> String {
        model.kind == .osManaged ? ProcessInfo.processInfo.operatingSystemVersionString
            : model.files.map { "\($0.name):\($0.sha256)" }.joined(separator: ";")
    }

    private func requireOwned(_ url: URL) throws {
        let boundary = root.standardizedFileURL.path
        var ancestor = url.standardizedFileURL
        guard ancestor.path.hasPrefix(boundary + "/") else { throw LocalASRFailure.integrity }
        // Foundation may leave a symlink unresolved when a later path component is absent.
        // Inspect every owned ancestor before trusting a not-yet-created destination.
        while ancestor.path != boundary {
            if (try? ancestor.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                throw LocalASRFailure.integrity
            }
            ancestor.deleteLastPathComponent()
        }
        let base = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard url.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(base) else {
            throw LocalASRFailure.integrity
        }
    }

    private static func safeComponent(_ value: String) -> Bool {
        !value.isEmpty && value != "." && value != ".." && !value.contains("/") && !value.contains("\\")
    }
}
