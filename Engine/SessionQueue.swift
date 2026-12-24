import Foundation

/// Finds the session to work on after the open one, for sessions kept one to a folder, side by side.
/// It only reads folders: nothing is opened, closed or saved.
public enum SessionQueue {
    public struct Candidate: Equatable, Sendable {
        public let folder: URL
        public let file: URL
    }

    /// The next folder's session in name order, starting again at the top after the last. A folder with no session, or
    /// with more than one, is passed over rather than guessed at, and so is one that `skip` takes out.
    public static func next(after path: String, skip: (URL) throws -> Bool = { _ in false }) throws -> Candidate? {
        // Older versions of macOS wrote paths with colons, which would be read here as a file in the current folder.
        guard path.hasPrefix("/"), !path.contains("\0") else { throw AutomationError.invalidStep("The session's path has to start with /.") }
        let current = URL(fileURLWithPath: path).standardizedFileURL
        guard current.pathExtension.lowercased() == "ptx", (try? isFile(current)) == true else {
            throw AutomationError.invalidStep("There's no Pro Tools session (.ptx) at \(path).")
        }
        let folder = current.deletingLastPathComponent(), parent = folder.deletingLastPathComponent()
        try SessionFolders.check(parent.path)
        let folders = try contents(parent).filter { try isFolder($0) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard let here = folders.firstIndex(where: { $0.lastPathComponent == folder.lastPathComponent }) else {
            throw AutomationError.actionFailed("\(folder.lastPathComponent) isn't in \(parent.path) any more.")
        }
        for offset in 1..<max(1, folders.count) {
            let item = folders[(here + offset) % folders.count]
            if try skip(item) { continue }
            let files = try contents(item).filter { $0.pathExtension.lowercased() == "ptx" }
            guard files.count == 1, try isFile(files[0]) else { continue }
            return Candidate(folder: item, file: files[0])
        }
        return nil
    }

    static func contents(_ folder: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    }

    /// A link counts as neither a file nor a folder.
    static func isFolder(_ url: URL) throws -> Bool {
        let v = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return v.isDirectory == true && v.isSymbolicLink != true
    }

    static func isFile(_ url: URL) throws -> Bool {
        let v = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        return v.isRegularFile == true && v.isSymbolicLink != true
    }
}
