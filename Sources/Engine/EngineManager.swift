import Foundation
import Darwin

final class EngineProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?

    func set(_ p: Process?) {
        lock.lock(); defer { lock.unlock() }
        if process !== p { process?.terminate() }
        process = p
    }
    func terminate() {
        lock.lock(); defer { lock.unlock() }
        process?.terminate()
        process = nil
    }
}

actor EngineManager: EngineProviding {
    private let session: URLSession
    private let downloader: OllamaEngineDownloader
    private let box: EngineProcessBox
    private var resolved: (base: String, url: URL)?
    private var startTask: Task<URL, Error>?

    private static let reuseBase = "http://localhost:11434"

    init(session: URLSession = .shared,
         downloader: OllamaEngineDownloader = OllamaEngineDownloader(),
         box: EngineProcessBox = EngineProcessBox()) {
        self.session = session
        self.downloader = downloader
        self.box = box
    }

    func activeBaseURL() async throws -> URL {
        if let resolved {
            if await reachable(resolved.base) { return resolved.url }
            self.resolved = nil
        }
        return try await start(download: nil)
    }

    func resolvedBaseURL() -> URL { resolved?.url ?? Self.generate(Self.reuseBase) }

    func ensureEngine(progress: @escaping @Sendable (Double) -> Void) async throws {
        if let resolved, await reachable(resolved.base) { return }
        if let joined = startTask {
            if (try? await joined.value) != nil { return }
            if startTask == joined { startTask = nil }
        }
        _ = try await start(download: progress)
    }

    private func start(download progress: (@Sendable (Double) -> Void)?) async throws -> URL {
        if let startTask { return try await startTask.value }
        let task = Task { try await self.resolve(download: progress) }
        startTask = task
        defer { if startTask == task { startTask = nil } }
        return try await task.value
    }

    func status() async -> EngineStatus {
        if resolved != nil { return .ready }
        if await reachable(Self.reuseBase) { return .ready }
        if OllamaEngineDownloader.installedBinary() != nil { return .installable }
        return .needsDownload
    }

    private func resolve(download progress: (@Sendable (Double) -> Void)?) async throws -> URL {
        if await reachable(Self.reuseBase) {
            resolved = (Self.reuseBase, Self.generate(Self.reuseBase))
            return Self.generate(Self.reuseBase)
        }
        if let progress, OllamaEngineDownloader.installedBinary() == nil {
            try await downloader.download(progress: progress)
        }
        guard let binary = OllamaEngineDownloader.installedBinary() else {
            throw TranslationError.engineUnavailable
        }
        return try await spawnAndRemember(binary: binary)
    }

    private func spawnAndRemember(binary: URL) async throws -> URL {
        let (base, url) = try await spawn(binary: binary)
        resolved = (base, url)
        return url
    }

    private func spawn(binary: URL) async throws -> (base: String, url: URL) {
        let port = Self.freePort()
        let p = Process()
        p.executableURL = binary
        p.arguments = ["serve"]
        var env = ProcessInfo.processInfo.environment
        env["OLLAMA_HOST"] = "127.0.0.1:\(port)"
        env["OLLAMA_KEEP_ALIVE"] = "30m"
        env["OLLAMA_MODELS"] = Self.modelsDir()
        p.environment = env
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { throw TranslationError.engineUnavailable }
        box.set(p)

        let base = "http://127.0.0.1:\(port)"
        guard await waitUntilReady(base) else {
            box.terminate()
            throw TranslationError.engineUnavailable
        }
        return (base, Self.generate(base))
    }

    private func reachable(_ base: String) async -> Bool {
        guard let url = URL(string: base + "/api/version") else { return false }
        var req = URLRequest(url: url)
        req.timeoutInterval = 1.5
        do {
            let (_, response) = try await session.data(for: req)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    private func waitUntilReady(_ base: String) async -> Bool {
        for _ in 0..<60 {
            if await reachable(base) { return true }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        return false
    }

    private static func generate(_ base: String) -> URL { URL(string: base + "/api/generate")! }

    private static func modelsDir() -> String {
        let shared = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ollama/models")
        if FileManager.default.fileExists(atPath: shared.path) { return shared.path }
        let priv = OllamaEngineDownloader.appSupport().appendingPathComponent("models")
        try? FileManager.default.createDirectory(at: priv, withIntermediateDirectories: true)
        return priv.path
    }

    private static func freePort() -> Int {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return 11435 }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        addr.sin_port = 0
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { return 11435 }
        var assigned = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let got = withUnsafeMutablePointer(to: &assigned) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &len)
            }
        }
        guard got == 0 else { return 11435 }
        return Int(UInt16(bigEndian: assigned.sin_port))
    }
}
