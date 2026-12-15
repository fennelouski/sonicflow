import Foundation
import Engine
import Actions

/// Pack files: a zip of pack.json, commands/, decks/ and optional surfaces/, themes/ and assets.
/// Importing never runs anything. Commands that use shell, AppleScript or the network ask for review before their first run.
public enum PackIO {
    public static let fileExtension = "sonicflowpack"

    public struct Preview: Sendable {
        public var manifest: PackManifest
        public var commands: [Command]
        public var decks: [Deck]
        /// Phone and tablet layouts from surfaces/.
        public var surfaces: [Surface] = []
        /// Permissions the pack's commands actually use, whatever the manifest says.
        public var permissions: Set<String>
        /// Commands that would replace ones already installed from this pack.
        public var updates: [String]
        /// Plain warnings, such as a manifest that leaves out a permission.
        public var warnings: [String]
        /// Renamed labels the pack ships in fixes.json.
        public var fixes: [LabelFix] = []
        /// The unzipped folder. Pass to `install`.
        public var folder: URL
        /// What changes against the copy already installed, if there is one.
        public var diff: PackDiff?
    }

    public enum PackError: Error, Equatable, CustomStringConvertible {
        case notAPack(String)
        case unsafePath(String)
        public var description: String {
            switch self {
            case .notAPack(let why): return "This isn't a pack file: \(why)"
            case .unsafePath(let p): return "The pack has a file outside its folder (\(p)), so it wasn't opened."
            }
        }
    }

    // MARK: Export

    /// Writes a pack with the given commands, decks and surfaces. Commands that decks and surfaces use are included automatically.
    @discardableResult
    public static func export(manifest: PackManifest, commandIDs: [String], deckIDs: [String], surfaceIDs: [String] = [], from library: Library, to url: URL) async throws -> URL {
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("pack-\(UUID().uuidString)/\(manifest.id)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging.deletingLastPathComponent()) }
        let fm = FileManager.default
        try fm.createDirectory(at: staging.appendingPathComponent("commands"), withIntermediateDirectories: true)
        try fm.createDirectory(at: staging.appendingPathComponent("decks"), withIntermediateDirectories: true)

        let decks = deckIDs.compactMap(library.deck)
        var ids = Set(commandIDs)
        for d in decks { for b in d.buttons { if let c = b.commandID { ids.insert(c) } } }
        let surfaces = surfaceIDs.compactMap { library.surfaces[$0]?.value }
        for s in surfaces { for it in s.items { if let c = it.commandID?.split(separator: "#").first { ids.insert(String(c)) } } }
        // Commands called by other commands come along too.
        var queue = Array(ids)
        while let id = queue.popLast() {
            guard let c = library.command(id) else { continue }
            for s in c.allSteps {
                for key in ["command"] where s.action == "flow.runCommand" {
                    if let other = s[key]?.stringValue, !ids.contains(other) { ids.insert(other); queue.append(other) }
                }
            }
            if case .cleanup(let other) = c.onError, !ids.contains(other) { ids.insert(other); queue.append(other) }
        }
        var permissions = Set<String>()
        for id in ids.sorted() {
            guard let c = library.command(id) else { continue }
            permissions.formUnion(c.sensitivePermissions)
            try CommandFile.serialize(c).write(to: staging.appendingPathComponent("commands/\(CommandFile.fileName(for: c))"), atomically: true, encoding: .utf8)
        }
        for d in decks {
            try JSONEncoder.pretty.encode(d).write(to: staging.appendingPathComponent("decks/\(d.id).json"))
        }
        if !surfaces.isEmpty {
            try fm.createDirectory(at: staging.appendingPathComponent("surfaces"), withIntermediateDirectories: true)
            for s in surfaces { try JSONEncoder.pretty.encode(s).write(to: staging.appendingPathComponent("surfaces/\(s.id).json")) }
        }
        let apps = Set(ids.compactMap { library.command($0)?.app })
        let fixes = library.fixes.filter { apps.contains($0.app) }
        if !fixes.isEmpty { try JSONEncoder.pretty.encode(fixes).write(to: staging.appendingPathComponent("fixes.json")) }
        var m = manifest
        m.permissions = permissions.sorted()
        try JSONEncoder.pretty.encode(m).write(to: staging.appendingPathComponent("pack.json"))
        try? fm.removeItem(at: url)
        try await zip(folder: staging, to: url)
        return url
    }

    // MARK: Import

    /// Unzips and reads a pack without installing it, for the review sheet.
    public static func preview(_ url: URL, library: Library) async throws -> Preview {
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("pack-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            try FileManager.default.copyItem(at: url, to: dest.appendingPathComponent(url.lastPathComponent))
        } else {
            try await unzip(url, to: dest)
        }
        try checkPaths(in: dest)
        guard let root = findManifestFolder(dest) else { throw PackError.notAPack("there's no pack.json inside.") }
        let manifest: PackManifest
        do { manifest = try JSONDecoder().decode(PackManifest.self, from: Data(contentsOf: root.appendingPathComponent("pack.json"))) }
        catch { throw PackError.notAPack("pack.json can't be read.") }
        guard !manifest.id.isEmpty, manifest.id.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else {
            throw PackError.notAPack("the pack ID can only use letters, numbers, dots, dashes and underscores.")
        }
        var commands: [Command] = [], decks: [Deck] = [], warnings: [String] = []
        for f in Library.files(in: root.appendingPathComponent("commands"), ext: ["json", "js"]) {
            do { commands.append(try CommandFile.load(f)) } catch { warnings.append("\(f.lastPathComponent) can't be read and will be skipped.") }
        }
        for f in Library.files(in: root.appendingPathComponent("decks"), ext: ["json"]) {
            do { decks.append(try JSONDecoder().decode(Deck.self, from: Data(contentsOf: f))) } catch { warnings.append("\(f.lastPathComponent) can't be read and will be skipped.") }
        }
        var surfaces: [Surface] = []
        for f in Library.files(in: root.appendingPathComponent("surfaces"), ext: ["json"]) {
            do { surfaces.append(try JSONDecoder().decode(Surface.self, from: Data(contentsOf: f))) } catch { warnings.append("\(f.lastPathComponent) can't be read and will be skipped.") }
        }
        let known = Set(commands.map(\.id))
        for s in surfaces {
            let missing = Set(s.items.compactMap { $0.commandID?.split(separator: "#").first.map(String.init) }).filter { !known.contains($0) && library.command($0) == nil }
            if !missing.isEmpty { warnings.append("The \(s.name) surface uses commands that aren't in the pack or your library: \(missing.sorted().joined(separator: ", ")).") }
        }
        var fixes: [LabelFix] = []
        let fixesURL = root.appendingPathComponent("fixes.json")
        if FileManager.default.fileExists(atPath: fixesURL.path) {
            do { fixes = try LabelFix.load(fixesURL) } catch { warnings.append("fixes.json can't be read and will be skipped.") }
        }
        let used = commands.reduce(into: Set<String>()) { $0.formUnion($1.sensitivePermissions) }
        let undeclared = used.subtracting(manifest.permissions)
        if !undeclared.isEmpty { warnings.append("The pack doesn't list all the permissions it uses: \(undeclared.sorted().joined(separator: ", ")).") }
        let installed = library.commands.filter { if case .pack(let p) = $0.value.layer { return p == manifest.id }; return false }
        let updates = commands.map(\.id).filter { installed[$0] != nil }
        var preview = Preview(manifest: manifest, commands: commands, decks: decks, surfaces: surfaces, permissions: used, updates: updates, warnings: warnings, fixes: fixes, folder: root)
        preview.diff = diff(preview, library: library)
        return preview
    }

    /// Compares a previewed pack with the installed copy of the same pack, if any.
    public static func diff(_ preview: Preview, library: Library) -> PackDiff? {
        let id = preview.manifest.id
        guard let have = library.packs[id] else { return nil }
        let inPack: (Layer) -> Bool = { if case .pack(let p) = $0 { return p == id }; return false }
        let fixesURL = have.url.appendingPathComponent("fixes.json")
        // From the installed folder, since a personal copy of a pack command hides the pack's own in the library.
        let old = PackDiff.Side(manifest: have.manifest,
                                commands: Library.files(in: have.url.appendingPathComponent("commands"), ext: ["json", "js"]).compactMap { try? CommandFile.load($0) },
                                decks: Library.files(in: have.url.appendingPathComponent("decks"), ext: ["json"]).compactMap { try? JSONDecoder().decode(Deck.self, from: Data(contentsOf: $0)) },
                                fixes: (try? LabelFix.load(fixesURL)) ?? [])
        let new = PackDiff.Side(manifest: preview.manifest, commands: preview.commands, decks: preview.decks, fixes: preview.fixes)
        let refs = PackDiff.References(triggers: library.triggers,
                                       decks: library.decks.values.filter { !inPack($0.layer) }.map(\.value),
                                       myPresetCommands: Array(library.myPresets.keys))
        return PackDiff.compare(installed: old, update: new, references: refs)
    }

    /// Copies a previewed pack into the library. Replaces an older copy of the same pack.
    public static func install(_ preview: Preview, into library: Library) throws {
        let dest = library.personalURL.appendingPathComponent("packs/\(preview.manifest.id)", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: preview.folder, to: dest)
        library.reload()
    }

    public static func uninstall(_ packID: String, from library: Library) throws {
        guard let pack = library.packs[packID] else { return }
        try FileManager.default.removeItem(at: pack.url)
        library.reload()
    }

    // MARK: Zip

    /// Zips the folder so the same files always give the same bytes: names in sorted order, one fixed
    /// modification time, UTC, and no per-machine extras (owner, extended times, macOS metadata). A pack
    /// index rebuilt from unchanged packs then changes nothing on the site that serves it.
    static func zip(folder source: URL, to url: URL) async throws {
        let folder = source.resolvingSymlinksInPath()
        let fm = FileManager.default
        let parent = folder.deletingLastPathComponent()
        let fixed = Date(timeIntervalSince1970: 1_577_836_800) // 2020-01-01 00:00 UTC
        var names: [String] = []
        let e = fm.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        while let f = e?.nextObject() as? URL {
            try fm.setAttributes([.modificationDate: fixed], ofItemAtPath: f.path)
            if (try? f.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { continue }
            if f.lastPathComponent == ".DS_Store" { continue }
            names.append(folder.lastPathComponent + "/" + String(f.resolvingSymlinksInPath().path.dropFirst(folder.path.count + 1)))
        }
        names.sort()
        _ = try await Shell.run("/usr/bin/env", ["TZ=UTC", "zip", "-qXD", url.path] + names, cwd: parent.path)
    }

    static func unzip(_ url: URL, to dest: URL) async throws {
        #if os(macOS)
        _ = try await Shell.run("/usr/bin/ditto", ["-x", "-k", url.path, dest.path])
        #else
        _ = try await Shell.run("/usr/bin/env", ["unzip", "-qq", url.path, "-d", dest.path])
        #endif
    }

    /// Refuses symlinks that point outside the pack, so a pack can't read or overwrite other files.
    static func checkPaths(in folder: URL) throws {
        let base = folder.resolvingSymlinksInPath().path
        let e = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey])
        while let f = e?.nextObject() as? URL {
            if (try? f.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                let target = f.resolvingSymlinksInPath().path
                if !target.hasPrefix(base + "/") { throw PackError.unsafePath(f.lastPathComponent) }
            }
        }
    }

    static func findManifestFolder(_ dir: URL) -> URL? {
        if FileManager.default.fileExists(atPath: dir.appendingPathComponent("pack.json").path) { return dir }
        let kids = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for k in kids where !k.lastPathComponent.hasPrefix(".") && !k.lastPathComponent.hasPrefix("__MACOSX") {
            if FileManager.default.fileExists(atPath: k.appendingPathComponent("pack.json").path) { return k }
        }
        return nil
    }
}

extension JSONEncoder {
    public static var pretty: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }
}
