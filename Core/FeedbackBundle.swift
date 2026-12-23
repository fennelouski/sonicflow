import Foundation
import Engine
import Actions

/// Packs feedback into one zip, to pass on by hand when it can't be sent: report.md, the gathered parts as text files, and an attachments folder.
public enum FeedbackBundle {
    /// `files` are copied in under the names in `feedback.attachments`, in the same order. Returns the zip, in `folder`.
    public static func pack(_ feedback: Feedback, files: [URL], into folder: URL) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let staging = folder.appendingPathComponent("staging-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        let root = staging.appendingPathComponent(feedback.folderName, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(feedback.markdown.utf8).write(to: root.appendingPathComponent("report.md"))
        for part in feedback.parts { try Data(part.text.utf8).write(to: root.appendingPathComponent(part.fileName)) }
        if !files.isEmpty {
            let attachments = root.appendingPathComponent("attachments", isDirectory: true)
            try fm.createDirectory(at: attachments, withIntermediateDirectories: true)
            for (file, name) in Swift.zip(files, feedback.attachments) {
                try fm.copyItem(at: file, to: attachments.appendingPathComponent(name))
            }
        }
        let out = folder.appendingPathComponent(feedback.folderName + ".zip")
        try? fm.removeItem(at: out)
        try await zip(root, to: out)
        return out
    }

    /// Zips a file or folder, which goes in under its own name.
    public static func zip(_ item: URL, to out: URL) async throws {
        #if os(macOS)
        // Without the Mac's extra attributes, which would add hidden "._" files and can say where a file was downloaded from.
        _ = try await Shell.run("/usr/bin/ditto", ["-c", "-k", "--norsrc", "--noextattr", "--noqtn", "--noacl", "--keepParent", item.path, out.path])
        #else
        // -y keeps links as links, as ditto does, so a dropped folder never pulls in files from outside it.
        _ = try await Shell.run("/usr/bin/env", ["zip", "-qry", out.path, item.lastPathComponent], cwd: item.deletingLastPathComponent().path)
        #endif
    }

    /// A file's size, or everything inside a folder.
    public static func size(of url: URL) -> Int {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        guard let v = try? url.resourceValues(forKeys: keys) else { return 0 }
        guard v.isDirectory == true else { return v.fileSize ?? 0 }
        var total = 0
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys))
        while let f = e?.nextObject() as? URL { total += (try? f.resourceValues(forKeys: keys).fileSize) ?? 0 }
        return total
    }
}
