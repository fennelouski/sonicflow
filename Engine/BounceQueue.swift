import Foundation

/// The bounce queue's plan: which sessions, which files each one prints, and the words that describe it.
/// Nothing here talks to the app (Actions/BounceQueueRunner.swift does for Pro Tools, LogicBounceRunner.swift for Logic).
public struct BounceQueue: Equatable, Sendable {
    /// The app that prints, and what it calls things.
    public enum App: String, Sendable {
        case proTools, logic

        public var name: String { self == .logic ? "Logic" : "Pro Tools" }
        /// What a session file ends in.
        public var ending: String { self == .logic ? ".logicx" : ".ptx" }
        public var session: String { self == .logic ? "project" : "session" }
        /// The folder next to the session that its bounces go in.
        public var bounces: String { self == .logic ? "Bounces" : "Bounced Files" }
        var backups: String { self == .logic ? "Project File Backups" : "Session File Backups" }
        /// What a bounce can end in. Logic's Bounce window chooses the format, and can make one file a side.
        public var soundFiles: [String] {
            guard self == .logic else { return ["wav", "aif", "aiff"] }
            let one = ["aif", "aiff", "wav", "caf", "mp3", "m4a"]
            return one + ["L", "R"].flatMap { side in one.map { side + "." + $0 } }
        }
    }

    public struct Item: Equatable, Sendable {
        /// The session file's path.
        public var session: String
        /// Output or Bus, as Pro Tools' scripting interface names them.
        public var sourceType: String
        public var source: String
        /// The new file, without its extension.
        public var fileName: String

        public init(session: String, sourceType: String, source: String, fileName: String) {
            self.session = session; self.sourceType = sourceType; self.source = source; self.fileName = fileName
        }
        public var sessionName: String { BounceQueue.name(ofSession: session) }
        public var folder: String { BounceQueue.bouncedFiles(forSession: session) }
    }

    public var items: [Item]
    public var fileType: String
    public var app: App

    public init(items: [Item], fileType: String, app: App = .proTools) { self.items = items; self.fileType = fileType; self.app = app }

    public var sessions: [String] {
        var seen = Set<String>()
        return items.map(\.session).filter { seen.insert($0).inserted }
    }

    public static func name(ofSession path: String) -> String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }

    public static func bouncedFiles(forSession path: String) -> String {
        ((path as NSString).deletingLastPathComponent as NSString)
            .appendingPathComponent((path.lowercased().hasSuffix(App.logic.ending) ? App.logic : .proTools).bounces)
    }

    public static func extensions(_ fileType: String) -> [String] { fileType == "AIFF" ? ["aif", "aiff"] : ["wav"] }

    /// Session files to print, in name order: no backups, no hidden files. With `newestPerFolder`, a folder with
    /// Song v1, v2 and v3 gives only the one saved last.
    public static func sessions(_ files: [(path: String, modified: Date)], newestPerFolder: Bool, app: App = .proTools) -> [String] {
        let usable = files.filter { f in
            let parts = f.path.split(separator: "/").map(String.init)
            guard let file = parts.last, file.lowercased().hasSuffix(app.ending), !file.hasPrefix(".") else { return false }
            return !parts.contains(app.backups) && file.range(of: #"\.bak(\.\d+)?\.ptx$"#, options: [.regularExpression, .caseInsensitive]) == nil
        }
        var kept = usable
        if newestPerFolder {
            kept = Dictionary(grouping: usable) { ($0.path as NSString).deletingLastPathComponent }.values
                .compactMap { $0.max { ($0.modified, $0.path) < ($1.modified, $1.path) } }
        }
        return kept.map(\.path).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// One bounce for each session and source. A name already in Bounced Files gets a number, so nothing is replaced.
    public static func plan(sessions: [String], outputs: [String], buses: [String], fileType: String, exists: (String) -> Bool) -> BounceQueue {
        let sources = outputs.map { ("Output", $0) } + buses.map { ("Bus", $0) }
        var names = FreeNames(app: .proTools), items: [Item] = []
        for session in sessions {
            for (type, source) in sources {
                let words = sources.count == 1 && type == "Output" ? "Mix" : source
                items.append(Item(session: session, sourceType: type, source: source, fileName: names.next(name(ofSession: session) + " " + words, for: session, exists: exists)))
            }
        }
        return BounceQueue(items: items, fileType: fileType)
    }

    /// One bounce for each Logic project, named after it.
    public static func plan(logicProjects: [String], exists: (String) -> Bool) -> BounceQueue {
        var names = FreeNames(app: .logic)
        return BounceQueue(items: logicProjects.map { Item(session: $0, sourceType: "", source: "", fileName: names.next(name(ofSession: $0), for: $0, exists: exists)) },
                           fileType: "", app: .logic)
    }

    /// Hands out names that no file has and no earlier bounce in the plan took.
    private struct FreeNames {
        let app: App
        var taken = Set<String>()

        mutating func next(_ wanted: String, for session: String, exists: (String) -> Bool) -> String {
            let base = wanted.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            let folder = BounceQueue.bouncedFiles(forSession: session) as NSString
            var name = base, n = 2
            while taken.contains(folder.appendingPathComponent(name).lowercased())
                    || app.soundFiles.contains(where: { exists(folder.appendingPathComponent(name + "." + $0)) }) {
                name = "\(base) \(n)"; n += 1
            }
            taken.insert(folder.appendingPathComponent(name).lowercased())
            return name
        }
    }

    static func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// What the plan will do, to read before saying yes.
    public func summary(openSession: String?, skipped: Int, labelled: Int = 0, label: String = "", autosaved: [String] = []) -> String {
        var lines = ["\(Self.count(sessions.count, app.session)), \(Self.count(items.count, "bounce"))"]
        lines += items.prefix(12).map { "• \($0.fileName)" + (app == .logic ? "" : ".\(Self.extensions(fileType)[0])") }
        if items.count > 12 { lines.append("and \(items.count - 12) more") }
        if skipped > 0 { lines.append("\(Self.count(skipped, "older \(app.session)\(app == .logic ? "" : " file")")) left out.") }
        if labelled > 0 { lines.append("\(Self.count(labelled, "folder")) with a \(label.lowercased()) label skipped.") }
        if !autosaved.isEmpty {
            lines.append("Left out: \(Self.list(autosaved)). Logic has an autosaved version and asks which to open. Open and save \(autosaved.count == 1 ? "it" : "each") first to print \(autosaved.count == 1 ? "it" : "them").")
        }
        if app == .logic {
            lines.append("Each file goes in a Bounces folder next to its project, with the settings Logic's Bounce window has now.")
            if let openSession { lines.append("\(openSession) is open in Logic. Save and close it first: the queue won't start while a project is open.") }
            lines.append("Leave the Mac alone until it's done: SonicFlow uses Logic's windows, and closes each project without saving.")
            return lines.joined(separator: "\n")
        }
        lines.append("Each file goes in Bounced Files, next to its session.")
        if let openSession { lines.append("\(openSession) is open. It's saved and closed first.") }
        lines.append("Leave Pro Tools alone until it's done: each session is closed without saving.")
        return lines.joined(separator: "\n")
    }

    /// Up to five names, then how many more.
    public static func list(_ names: [String]) -> String {
        names.prefix(5).joined(separator: ", ") + (names.count > 5 ? " and \(names.count - 5) more" : "")
    }

    // MARK: As a step's value

    public var json: JSONValue {
        .object(["app": .string(app.rawValue), "fileType": .string(fileType), "bounces": .array(items.map {
            .object(["session": .string($0.session), "sourceType": .string($0.sourceType), "source": .string($0.source), "fileName": .string($0.fileName)])
        })])
    }

    public init?(json: JSONValue?) {
        var v = json
        if case .string(let s)? = v { v = try? JSONValue.decode(s) }
        guard let list = v?["bounces"]?.arrayValue else { return nil }
        let items = list.compactMap { b -> Item? in
            guard let session = b["session"]?.stringValue, let source = b["source"]?.stringValue, let name = b["fileName"]?.stringValue else { return nil }
            return Item(session: session, sourceType: b["sourceType"]?.stringValue ?? "Output", source: source, fileName: name)
        }
        guard items.count == list.count else { return nil }
        self.init(items: items, fileType: v?["fileType"]?.stringValue ?? "WAV", app: App(rawValue: v?["app"]?.stringValue ?? "") ?? .proTools)
    }

    /// ExportMix's body for one file. Enum names are the ones every SDK version takes.
    public func exportBody(_ item: Item, sampleRate: Int, offline: Bool) -> JSONValue {
        .object([
            "file_name": .string(item.fileName),
            "file_type": .string("EM_" + fileType),
            "mix_source_list": .array([.object(["source_type": .string(item.sourceType), "name": .string(item.source)])]),
            "audio_info": .object([
                "compression_type": "CT_PCM", "export_format": "EF_Interleaved", "bit_depth": "Bit24",
                "sample_rate": .string("SR_\(sampleRate)"), "delivery_format": "EM_DF_FilePerMixSource",
            ]),
            "location_info": .object([
                "file_destination": "EM_FD_Directory", "directory": .string(item.folder), "import_after_bounce": "TB_False",
            ]),
            "offline_bounce": .string(offline ? "TB_True" : "TB_False"),
        ])
    }

    // MARK: Results

    public enum Outcome: Equatable, Sendable {
        case printed
        case failed(String)
        case notStarted
    }

    /// "5 of 12", with ", 1 failed" once one has. Counts finished bounces: Pro Tools has reported 0% for a whole task.
    public static func progress(_ outcomes: [Outcome], total: Int) -> String {
        let done = outcomes.filter { $0 != .notStarted }.count
        let failed = outcomes.filter { if case .failed = $0 { return true }; return false }.count
        return "\(done) of \(total)" + (failed > 0 ? ", \(failed) failed" : "")
    }

    /// One line for each bounce, for the run log.
    public func report(_ outcomes: [Outcome]) -> [String] {
        zip(items, outcomes).map { item, o in
            switch o {
            case .printed: return "Printed: \(item.fileName)"
            case .failed(let why): return "Failed: \(item.fileName). \(why)"
            case .notStarted: return "Not started: \(item.fileName)"
            }
        }
    }
}
