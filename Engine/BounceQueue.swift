import Foundation

/// The bounce queue's plan: which sessions, which files each one prints, and the words that describe it.
/// Nothing here talks to Pro Tools (Actions/BounceQueueRunner.swift does).
public struct BounceQueue: Equatable, Sendable {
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

    public init(items: [Item], fileType: String) { self.items = items; self.fileType = fileType }

    public var sessions: [String] {
        var seen = Set<String>()
        return items.map(\.session).filter { seen.insert($0).inserted }
    }

    public static func name(ofSession path: String) -> String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }

    public static func bouncedFiles(forSession path: String) -> String {
        ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent("Bounced Files")
    }

    public static func extensions(_ fileType: String) -> [String] { fileType == "AIFF" ? ["aif", "aiff"] : ["wav"] }

    /// Session files to print, in name order: no backups, no hidden files. With `newestPerFolder`, a folder with
    /// Song v1, v2 and v3 gives only the one saved last.
    public static func sessions(_ files: [(path: String, modified: Date)], newestPerFolder: Bool) -> [String] {
        let usable = files.filter { f in
            let parts = f.path.split(separator: "/").map(String.init)
            guard let file = parts.last, file.lowercased().hasSuffix(".ptx"), !file.hasPrefix(".") else { return false }
            return !parts.contains("Session File Backups") && file.range(of: #"\.bak(\.\d+)?\.ptx$"#, options: [.regularExpression, .caseInsensitive]) == nil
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
        var taken = Set<String>(), items: [Item] = []
        for session in sessions {
            for (type, source) in sources {
                let words = sources.count == 1 && type == "Output" ? "Mix" : source
                let base = (name(ofSession: session) + " " + words).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
                let folder = bouncedFiles(forSession: session) as NSString
                func free(_ n: String) -> Bool {
                    !taken.contains(folder.appendingPathComponent(n).lowercased())
                        && !["wav", "aif", "aiff"].contains { exists(folder.appendingPathComponent(n + "." + $0)) }
                }
                var fileName = base, n = 2
                while !free(fileName) { fileName = "\(base) \(n)"; n += 1 }
                taken.insert(folder.appendingPathComponent(fileName).lowercased())
                items.append(Item(session: session, sourceType: type, source: source, fileName: fileName))
            }
        }
        return BounceQueue(items: items, fileType: fileType)
    }

    static func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// What the plan will do, to read before saying yes.
    public func summary(openSession: String?, skipped: Int, labelled: Int = 0, label: String = "") -> String {
        var lines = ["\(Self.count(sessions.count, "session")), \(Self.count(items.count, "bounce"))"]
        lines += items.prefix(12).map { "• \($0.fileName).\(Self.extensions(fileType)[0])" }
        if items.count > 12 { lines.append("and \(items.count - 12) more") }
        if skipped > 0 { lines.append("\(Self.count(skipped, "older session file")) left out.") }
        if labelled > 0 { lines.append("\(Self.count(labelled, "folder")) with a \(label.lowercased()) label skipped.") }
        lines.append("Each file goes in Bounced Files, next to its session.")
        if let openSession { lines.append("\(openSession) is open. It's saved and closed first.") }
        lines.append("Leave Pro Tools alone until it's done: each session is closed without saving.")
        return lines.joined(separator: "\n")
    }

    // MARK: As a step's value

    public var json: JSONValue {
        .object(["fileType": .string(fileType), "bounces": .array(items.map {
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
        self.init(items: items, fileType: v?["fileType"]?.stringValue ?? "WAV")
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
