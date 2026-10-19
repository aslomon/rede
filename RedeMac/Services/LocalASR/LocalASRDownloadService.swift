import Foundation

struct LocalASRDownloadProgress: Equatable, Sendable {
    let fraction: Double
    let receivedBytes: Int64
    let totalBytes: Int64
}

struct LocalASRDownloadService: Sendable {
    typealias Progress = @Sendable (LocalASRDownloadProgress) -> Void
    typealias Transport = @Sendable (
        LocalASRModelDescriptor.File, @escaping @Sendable (Int64) -> Void) async throws -> URL
    let store: LocalASRStore
    private let transport: Transport

    init(store: LocalASRStore = .default,
         transport: @escaping Transport = { try await Self.fetch($0, onProgress: $1) }) {
        self.store = store
        self.transport = transport
    }

    func download(_ model: LocalASRModelDescriptor, onProgress: @escaping Progress) async throws {
        try Task.checkCancellation()
        guard model.kind == .downloaded else { throw LocalASRFailure.unsupported }
        if try store.isInstalled(model) { return }
        let partial = try store.makePartialDirectory(for: model)
        defer { try? store.discardPartial(partial) }
        var completed: Int64 = 0
        for file in model.files {
            try Task.checkCancellation()
            let previous = completed
            let temporary = try await transport(file) { bytes in
                let received = previous + min(bytes, file.bytes)
                onProgress(.init(fraction: Double(received) / Double(max(1, model.downloadBytes)),
                                 receivedBytes: received, totalBytes: model.downloadBytes))
            }
            try FileManager.default.moveItem(at: temporary, to: partial.appendingPathComponent(file.name))
            try Task.checkCancellation()
            completed += file.bytes
        }
        try Task.checkCancellation()
        try store.promote(partial, for: model)
        onProgress(.init(fraction: 1, receivedBytes: completed, totalBytes: model.downloadBytes))
    }

    private static func fetch(_ file: LocalASRModelDescriptor.File,
                              onProgress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        guard file.url.scheme == "https", file.url.host == "download.moonshine.ai" else {
            throw LocalASRFailure.integrity
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 600
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: file.url)
        request.setValue("rede-local-asr/1.0", forHTTPHeaderField: "User-Agent")
        let delegate = LocalASRDownloadProgressDelegate(expected: file.bytes, progress: onProgress)
        let (url, response) = try await session.download(for: request, delegate: delegate)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
            throw LocalASRFailure.downloadStatus((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return url
    }
}

private final class LocalASRDownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let expected: Int64
    private let progress: @Sendable (Int64) -> Void

    init(expected: Int64, progress: @escaping @Sendable (Int64) -> Void) {
        self.expected = expected
        self.progress = progress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesWritten <= expected else { downloadTask.cancel(); return }
        progress(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        let allowed = request.url?.scheme == "https" && request.url?.host == "download.moonshine.ai"
        completionHandler(allowed ? request : nil)
    }
}
