import Foundation

/// Finder's label colors, by the numbers macOS keeps them under. Only macOS can read them.
public enum FinderLabel {
    public static let names = ["None", "Gray", "Green", "Purple", "Blue", "Yellow", "Red", "Orange"]

    /// The label a step names, or nil for None or nothing.
    public static func number(_ v: JSONValue?) throws -> Int? {
        guard let v, v != .null, v.stringValue != "" else { return nil }
        let name = v.stringValue ?? ""
        guard let n = names.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw AutomationError.invalidStep("Choose a Finder label: \(names.joined(separator: ", ")).")
        }
        return n == 0 ? nil : n
    }

    /// Whether a folder has the label. With several tags on it, macOS gives the color of one.
    public static func has(_ label: Int, _ url: URL) throws -> Bool {
        #if os(macOS)
        return try url.resourceValues(forKeys: [.labelNumberKey]).labelNumber == label
        #else
        throw AutomationError.unsupportedOnThisPlatform("Finder labels")
        #endif
    }
}

/// Looks through a folder for Pro Tools sessions or Logic projects without following links, so nothing outside the folder is opened.
public enum SessionFolders {
    public struct File: Equatable, Sendable {
        public var path: String
        public var modified: Date
        /// The outermost folder that `skip` took out, when the file is in one.
        public var skippedFolder: String?

        public init(path: String, modified: Date, skippedFolder: String? = nil) {
            self.path = path; self.modified = modified; self.skippedFolder = skippedFolder
        }
    }

    /// Stops a search of the whole disk, or of a link to somewhere else.
    public static func check(_ path: String) throws {
        let url = URL(fileURLWithPath: path)
        let real = url.resolvingSymlinksInPath().path
        guard !["/", "/Volumes", "/System/Volumes/Data"].contains(real) else {
            throw AutomationError.invalidStep("Choose a folder on the disk, not the whole disk.")
        }
        if try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
            throw AutomationError.invalidStep("\(url.lastPathComponent) is a link. Choose the folder or session it points to.")
        }
    }

    /// Every .ptx file, or Logic project, in a folder and its subfolders. Links and anything hidden are left out. `skip` is asked about each
    /// subfolder, not about the folder itself: that one was chosen. A Logic project is a folder that Finder shows as a file,
    /// so it isn't searched.
    public static func sessions(in folder: String, for app: BounceQueue.App = .proTools, skip: (URL) throws -> Bool = { _ in false }) throws -> [File] {
        guard let all = FileManager.default.enumerator(atPath: folder) else { return [] }
        var out: [File] = [], skipped: [String] = []
        while let name = all.nextObject() as? String {
            let type = all.fileAttributes?[.type] as? FileAttributeType
            let path = (folder as NSString).appendingPathComponent(name)
            if (name as NSString).lastPathComponent.hasPrefix(".") {
                if type == .typeDirectory { all.skipDescendants() }
                continue
            }
            let inside = skipped.first { path.hasPrefix($0 + "/") }
            if app == .logic, type == .typeDirectory, name.lowercased().hasSuffix(app.ending) {
                all.skipDescendants()
                let labelled = try inside == nil && skip(URL(fileURLWithPath: path))
                out.append(File(path: path, modified: LogicProject.saved(path), skippedFolder: labelled ? path : inside))
            } else if type == .typeDirectory {
                if inside == nil, try skip(URL(fileURLWithPath: path)) { skipped.append(path) }
            } else if app == .proTools, type == .typeRegular, name.lowercased().hasSuffix(".ptx") {
                out.append(File(path: path, modified: all.fileAttributes?[.modificationDate] as? Date ?? .distantPast, skippedFolder: inside))
            }
        }
        return out
    }
}
