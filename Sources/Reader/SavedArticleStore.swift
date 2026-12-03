import CryptoKit
import Foundation

struct SavedArticleStore: Sendable {
    let directory: URL
    let ttl: TimeInterval

    init(directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Glosso/saved-articles", isDirectory: true),
         ttl: TimeInterval = 7 * 24 * 3600) {
        self.directory = directory
        self.ttl = ttl
    }

    func load(_ url: URL) -> ReaderCache.Entry? {
        let file = fileURL(for: url)
        guard let entry = decode(file) else { return nil }
        guard isLive(entry) else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        return entry
    }

    func isLive(pinned: Bool?, savedAt: Date) -> Bool {
        pinned == true || Date.now.timeIntervalSince(savedAt) <= ttl
    }

    private func isLive(_ entry: ReaderCache.Entry) -> Bool { isLive(pinned: entry.pinned, savedAt: entry.savedAt) }

    @discardableResult
    func save(_ entry: ReaderCache.Entry) throws -> ReaderCache.Entry {
        var entry = entry
        entry.savedAt = .now
        if entry.pinned == nil { entry.pinned = decode(fileURL(for: entry.url))?.pinned }
        try write(entry)
        return entry
    }

    func setPinned(_ on: Bool, for url: URL) throws {
        guard var entry = decode(fileURL(for: url)) else { return }
        entry.pinned = on
        if !on, !isLive(entry) { entry.savedAt = .now }
        try write(entry)
    }

    func metadata() -> [SavedArticleMetadata] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file in
            guard let data = try? Data(contentsOf: file) else { return nil }
            return try? JSONDecoder().decode(SavedArticleMetadata.self, from: data)
        }
    }

    func remove(_ url: URL) throws {
        let file = fileURL(for: url)
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    private func write(_ entry: ReaderCache.Entry) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(entry)
        try data.write(to: fileURL(for: entry.url), options: .atomic)
    }

    private func decode(_ file: URL) -> ReaderCache.Entry? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(ReaderCache.Entry.self, from: data)
    }

    private func fileURL(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(hash + ".json")
    }
}
