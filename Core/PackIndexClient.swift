import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Engine

/// Reads a community pack index, downloads packs from it and checks them, and writes an index for a folder of packs.
public enum PackIndexClient {
    public enum IndexError: Error, Equatable, CustomStringConvertible {
        case notAllowed(String)
        case unreachable(String)
        case unreadable(String)
        case mismatch(pack: String)

        public var description: String {
            switch self {
            case .notAllowed(let u): return "\(u) isn't a pack index SonicFlow will read. Use an https:// address or a file on this Mac."
            case .unreachable(let why): return "Couldn't reach the pack index: \(why)"
            case .unreadable(let why): return "The pack index can't be read: \(why)"
            case .mismatch(let p): return "The download of \(p) doesn't match the index, so it wasn't opened. The file may have changed or been tampered with."
            }
        }
    }

    static func data(from url: URL) async throws -> Data {
        guard PackIndex.isAllowed(url) else { throw IndexError.notAllowed(url.absoluteString) }
        if url.isFileURL {
            do { return try Data(contentsOf: url) } catch { throw IndexError.unreachable(error.localizedDescription) }
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("SonicFlow", forHTTPHeaderField: "User-Agent")
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await URLSession.shared.data(for: request) } catch { throw IndexError.unreachable(error.localizedDescription) }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw IndexError.unreachable("the server answered \(http.statusCode).")
        }
        return data
    }

    public static func fetch(_ indexURL: URL) async throws -> PackIndex {
        let data = try await data(from: indexURL)
        do { return try JSONDecoder().decode(PackIndex.self, from: data) } catch { throw IndexError.unreadable("it isn't a SonicFlow pack index.") }
    }

    /// Downloads a pack to a temporary file and checks it against the index. Open the file with `PackIO.preview`.
    public static func download(_ entry: PackIndex.Entry, indexURL: URL) async throws -> URL {
        guard let url = PackIndex.resolve(entry, indexURL: indexURL) else { throw IndexError.unreadable("\(entry.name) has no usable url.") }
        let data = try await data(from: url)
        guard SHA256.hex(data) == entry.sha256.lowercased() else { throw IndexError.mismatch(pack: entry.name) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pack-download-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(entry.id).\(PackIO.fileExtension)")
        try data.write(to: file)
        return file
    }

    /// Zips each pack folder (or takes a pack file as it is) into `outDir`, and returns an index of them with relative urls.
    public static func build(packs: [URL], outDir: URL, name: String?, library: Library) async throws -> PackIndex {
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        var entries: [PackIndex.Entry] = []
        for src in packs {
            let preview = try await PackIO.preview(src, library: library)
            let m = preview.manifest
            let fileName = "\(m.id)-\(m.version).\(PackIO.fileExtension)"
            let dest = outDir.appendingPathComponent(fileName)
            try? FileManager.default.removeItem(at: dest)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: src.path, isDirectory: &isDir), isDir.boolValue {
                try await PackIO.zip(folder: preview.folder, to: dest)
            } else {
                try FileManager.default.copyItem(at: src, to: dest)
            }
            let data = try Data(contentsOf: dest)
            entries.append(PackIndex.Entry(id: m.id, name: m.name, app: m.app, version: m.version, author: m.author, description: m.description,
                                           url: fileName, sha256: SHA256.hex(data), permissions: preview.permissions.sorted(),
                                           commands: preview.commands.count, decks: preview.decks.count, tags: m.tags,
                                           whatsNew: m.changes?.first { $0.version == m.version }))
        }
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: TimeZone(identifier: "UTC")!, formatOptions: [.withFullDate])
        return PackIndex(name: name, updated: day, packs: entries.sorted { $0.id < $1.id })
    }
}
