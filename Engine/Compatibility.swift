import Foundation

/// The compatibility table in Help and on the website, made from the packs themselves so it can't go stale.
public enum Compatibility {
    public struct PackInfo: Sendable {
        public var manifest: PackManifest
        public var commandCount: Int
        public var fixes: [LabelFix]
        public init(manifest: PackManifest, commandCount: Int, fixes: [LabelFix] = []) {
            self.manifest = manifest; self.commandCount = commandCount; self.fixes = fixes
        }
    }

    /// Reads every pack folder (one with a pack.json) directly inside `dir`.
    public static func load(packsIn dir: URL) -> [PackInfo] {
        let fm = FileManager.default
        let folders = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("pack.json")),
                  let manifest = try? JSONDecoder().decode(PackManifest.self, from: data) else { return nil }
            let commands = ((try? fm.contentsOfDirectory(atPath: folder.appendingPathComponent("commands").path)) ?? [])
                .filter { $0.hasSuffix(".json") || $0.hasSuffix(".js") }
            let fixes = (try? Data(contentsOf: folder.appendingPathComponent("fixes.json"))).flatMap { try? JSONDecoder().decode([LabelFix].self, from: $0) } ?? []
            return PackInfo(manifest: manifest, commandCount: commands.count, fixes: fixes)
        }
    }

    public static func markdown(_ packs: [PackInfo]) -> String {
        var lines = [
            "# Compatibility",
            "",
            "Which apps each starter pack drives, and the renamed menu items and controls it knows about. This page is made from the packs themselves.",
            "",
            "**No pack has been tried in SonicFlow on a real Mac yet.** Commands were written from each app's menus and documentation. Run **Troubleshooting > Run update check** to see what works with your version: it looks for every menu item and control without clicking anything.",
            "",
            "| Pack | App | Pack version | Commands | Renamed labels it knows | Tried on a real Mac |",
            "| --- | --- | --- | --- | --- | --- |",
        ]
        let sorted = packs.sorted { ($0.manifest.app == nil ? 1 : 0, $0.manifest.name) < ($1.manifest.app == nil ? 1 : 0, $1.manifest.name) }
        for p in sorted {
            let app = p.manifest.app.map(AppNames.display) ?? "Finder and the system"
            lines.append("| \(p.manifest.name) | \(app) | \(p.manifest.version) | \(p.commandCount) | \(p.fixes.count) | Not yet |")
        }
        let withFixes = sorted.filter { !$0.fixes.isEmpty }
        if !withFixes.isEmpty {
            lines += ["", "## Renamed labels", "", "When an app renames a menu item or control, a pack's `fixes.json` maps the old name to the new one for the versions that use it. See [Making packs](packs.md#renamed-labels).", ""]
            for p in withFixes {
                lines.append("**\(p.manifest.name)**")
                lines.append("")
                for f in p.fixes {
                    let range = (f.versions?.isEmpty == false) ? "\(AppNames.display(f.app)) \(f.versions!)" : "every version of \(AppNames.display(f.app))"
                    lines.append("- \(range): \u{201C}\(f.from)\u{201D} is \u{201C}\(f.to)\u{201D}" + (f.note.map { ". " + ($0.hasSuffix(".") ? $0 : $0 + ".") } ?? "."))
                }
                lines.append("")
            }
            if lines.last == "" { lines.removeLast() }
        }
        lines += ["", "Something not working with your version? Pick **Report > Send feedback about this run** on it in Troubleshooting."]
        return lines.joined(separator: "\n") + "\n"
    }
}
