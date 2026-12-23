import Foundation

/// Feedback written in the app: what the person said, plus the parts they left ticked. The app never sends it;
/// `Core.FeedbackBundle` packs it into one zip, which the person passes on.
public struct Feedback: Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case problem, idea, other
        public var title: String {
            switch self {
            case .problem: return "Something's wrong"
            case .idea: return "An idea"
            case .other: return "Something else"
            }
        }
        /// How the report is headed.
        public var label: String {
            switch self { case .problem: return "Problem"; case .idea: return "Idea"; case .other: return "Feedback" }
        }
    }

    /// Text the app gathers, each part shown in full and left out if unticked.
    public struct Part: Hashable, Sendable, Identifiable {
        public enum ID: String, CaseIterable, Sendable { case system, session, runs, trace, crash }
        public var id: ID
        public var text: String
        public init(_ id: ID, _ text: String) { self.id = id; self.text = text }

        public var title: String {
            switch id {
            case .system: return "This Mac and your setup"
            case .session: return "What happened this session"
            case .runs: return "Failed commands"
            case .trace: return "Stack trace"
            case .crash: return "Crash report"
            }
        }
        public var fileName: String {
            switch id {
            case .system: return "setup.txt"
            case .session: return "session.txt"
            case .runs: return "failed-commands.md"
            case .trace: return "stack-trace.txt"
            case .crash: return "crash.ips"
            }
        }
    }

    public var kind: Kind
    public var message: String
    public var parts: [Part]
    /// Files as they'll be named in the report's `attachments` folder.
    public var attachments: [String]
    public var createdAt: Date

    public init(kind: Kind = .problem, message: String, parts: [Part] = [], attachments: [String] = [], createdAt: Date = Date()) {
        self.kind = kind; self.message = message; self.parts = parts; self.attachments = attachments; self.createdAt = createdAt
    }

    /// The first line of what they wrote, short enough for an email subject.
    public var subject: String {
        let first = message.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let short = first.count > 70 ? first.prefix(69).trimmingCharacters(in: .whitespaces) + "…" : first
        return "\(AppInfo.displayName) \(kind.label.lowercased())" + (short.isEmpty ? "" : ": \(short)")
    }

    /// "SonicFlow feedback 2026-12-23 at 10.15.00", the folder and zip's name. It sorts by time and has no colons.
    public var folderName: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "\(AppInfo.displayName) feedback \(f.string(from: createdAt))"
    }

    /// report.md: what they said first, then what else is in the folder, then the start of any crash.
    public var markdown: String {
        let said = message.trimmingCharacters(in: .whitespacesAndNewlines)
        var out = ["# \(kind.label)", "", said.isEmpty ? "(Nothing written. See the attachments.)" : said, "",
                   "\(AppInfo.displayName) \(AppInfo.version) · \(ISO8601DateFormatter().string(from: createdAt))"]
        if !attachments.isEmpty { out += ["", "## Attachments", ""] + attachments.map { "- attachments/\($0)" } }
        if !parts.isEmpty { out += ["", "## Also in this folder", ""] + parts.map { "- \($0.fileName): \($0.title)" } }
        if let crash = parts.first(where: { $0.id == .crash }), let summary = CrashReport.summary(ofIPS: crash.text) {
            out += ["", "## The crash", "", "```", summary, "```"]
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// A new issue on the project's page, already filled in. Issues are public, so it holds only what they wrote and
    /// the version; the person adds the zip there if they want to.
    public func issueURL(project: String, macOS: String) -> URL? {
        guard var c = URLComponents(string: project), c.scheme == "https", c.host != nil else { return nil }
        c.path = (c.path.hasSuffix("/") ? String(c.path.dropLast()) : c.path) + "/issues/new"
        // Browsers and GitHub refuse very long addresses.
        let said = message.count > 3000 ? message.prefix(3000) + "…" : message[...]
        c.queryItems = [URLQueryItem(name: "title", value: String(subject.dropFirst(AppInfo.displayName.count + 1)).capitalizedFirst),
                        URLQueryItem(name: "body", value: "\(said)\n\n\(AppInfo.displayName) \(AppInfo.version) · macOS \(macOS)")]
        // URLComponents leaves + alone, and servers read it as a space.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    /// Takes the person's home folder and account name out of text the app gathered, and the IDs macOS puts in crash
    /// reports that could tell one Mac from another. What they write and the files they add are left as they are.
    public static func redact(_ text: String, home: String = NSHomeDirectory()) -> String {
        var t = text
        // Crash reports escape slashes: \/Users\/dana\/.
        if home.count > 1 {
            for h in [home, home.replacingOccurrences(of: "/", with: "\\/")] {
                t = t.replacingOccurrences(of: NSRegularExpression.escapedPattern(for: h) + #"(?![\w.-])"#, with: "~", options: .regularExpression)
            }
        }
        t = t.replacingOccurrences(of: #"(\\?/Users\\?/)(?!Shared\b)[^/\\\s"',:)]+"#, with: "$1USER", options: .regularExpression)
        t = t.replacingOccurrences(of: #""(crashReporterKey|incident|incident_id|sleepWakeUUID|bootSessionUUID|deviceIdentifierForVendor)"\s*:\s*"[^"]*""#,
                                   with: #""$1":"removed""#, options: .regularExpression)
        return t
    }

    /// A name not already taken: "take.wav", then "take 2.wav".
    public static func freeName(_ name: String, taken: Set<String>) -> String {
        // Compared without case, as Mac disks usually do.
        let used = Set(taken.map { $0.lowercased() })
        guard used.contains(name.lowercased()) else { return name }
        let ns = name as NSString
        let ext = ns.pathExtension.isEmpty ? "" : "." + ns.pathExtension
        var n = 2
        while used.contains("\(ns.deletingPathExtension) \(n)\(ext)".lowercased()) { n += 1 }
        return "\(ns.deletingPathExtension) \(n)\(ext)"
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
