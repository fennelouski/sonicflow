import Foundation

/// Feedback as it's sent: every fact in a field of its own, so reports can be sorted, filtered and compared. The app
/// fills nearly all of it in. Parts the person left out aren't in it, only that they were left out.
/// `Feedback/functions/report` reads this, so a new field goes there and in `Feedback/schema.sql` too.
public struct FeedbackReport: Encodable, Sendable {
    /// What the app knows at the moment, from which the parts the person can read are also written.
    public struct Facts: Sendable {
        public var macos = "", mac = "", design = ""
        public var daws: [App] = []
        public var health: [Check] = []
        public var events: [SessionLog.Event] = []
        /// The run it's about, or else the latest failures.
        public var runs: [RunRecord] = []
        /// The person came from this run.
        public var about: RunRecord?
        public init() {}
    }

    public enum Kind: String, Encodable, Sendable { case crash, failedCommand = "failed_command", moment, note }
    public struct App: Encodable, Hashable, Sendable {
        public var name: String, version: String
        public init(name: String, version: String) { self.name = name; self.version = version }
    }
    public struct Check: Encodable, Hashable, Sendable {
        public var name: String, status: String
        public init(name: String, status: String) { self.name = name; self.status = status }
    }
    public struct Event: Encodable, Hashable, Sendable { public var at: Date, kind: String, text: String }
    public struct FailedCommand: Encodable, Hashable, Sendable { public var name: String, app: String?, step: String?, failure: String? }
    public struct Step: Encodable, Hashable, Sendable { public var index: String, what: String, status: String, ms: Int, message: String? }
    public struct Run: Encodable, Hashable, Sendable {
        public var command: String, app: String?, at: Date, headline: String, failure: String?, steps: [Step]
    }
    public struct Crash: Encodable, Hashable, Sendable { public var report: String, summary: String? }
    public struct File: Encodable, Hashable, Sendable {
        public enum Kind: String, Encodable, Sendable { case picture, recording, file }
        public var name: String, kind: Kind, mime: String, bytes: Int, seconds: Double?
        public init(name: String, kind: Kind, bytes: Int, seconds: Double? = nil) {
            self.name = name; self.kind = kind; self.mime = FeedbackReport.mime(name); self.bytes = bytes; self.seconds = seconds
        }
    }

    /// Made once for a report, so sending it again after a dropped connection doesn't make a second one.
    public struct Ticket: Hashable, Sendable {
        public let id = UUID()
        /// Shows it's the same app sending the rest of it.
        public let secret = UUID().uuidString + UUID().uuidString
        public init() {}
    }

    public var id: UUID
    public var secret: String
    public var kind: Kind
    public var message: String
    public var moment: Event?
    public var command: FailedCommand?
    public var appVersion = AppInfo.version
    public var macos: String?, mac: String?, design: String?
    public var daws: [App] = []
    public var health: [Check] = []
    public var events: [Event] = []
    public var failedRuns: [Run] = []
    public var crash: Crash?
    public var stackTrace: String?
    public var leftOut: [String]
    public var files: [File]

    /// The service cuts these here too. The part that matters comes first in both.
    private static let longest = 500_000

    public init(_ feedback: Feedback, facts: Facts, leftOut: Set<Feedback.Part.ID> = [], files: [File] = [], ticket: Ticket = Ticket()) {
        func clean(_ s: String) -> String { Feedback.redact(s) }
        func has(_ id: Feedback.Part.ID) -> Bool { feedback.parts.contains { $0.id == id } }
        id = ticket.id; secret = ticket.secret
        message = feedback.message.trimmingCharacters(in: .whitespacesAndNewlines)
        moment = feedback.moment.map { Event(at: $0.date, kind: $0.kind.rawValue, text: clean($0.text)) }
        self.files = files
        self.leftOut = leftOut.map(\.rawValue).sorted()
        if has(.system) {
            macos = facts.macos; mac = facts.mac; design = facts.design
            daws = facts.daws
            health = facts.health.map { Check(name: clean($0.name), status: clean($0.status)) }
        }
        if has(.session) { events = facts.events.map { Event(at: $0.date, kind: $0.kind.rawValue, text: clean($0.text)) } }
        if has(.runs) {
            failedRuns = facts.runs.map { r in
                Run(command: clean(r.commandName), app: r.app.map(AppNames.display), at: r.startedAt, headline: r.headline, failure: r.failure.map { clean($0.message) },
                    steps: r.steps.map { Step(index: $0.index, what: clean($0.summary), status: $0.status.rawValue, ms: $0.durationMs, message: $0.message.map(clean)) })
            }
            if let r = facts.about ?? feedback.moment.flatMap({ m in facts.runs.first { m.isEnd(of: $0) } }) {
                command = FailedCommand(name: clean(r.commandName), app: r.app.map(AppNames.display), step: r.failure?.stepIndex, failure: r.failure.map { clean($0.message) })
            }
        }
        if let text = feedback.parts.first(where: { $0.id == .crash })?.text { crash = Crash(report: String(text.prefix(Self.longest)), summary: CrashReport.summary(ofIPS: text)) }
        stackTrace = feedback.parts.first { $0.id == .trace }.map { String($0.text.prefix(Self.longest)) }
        kind = crash != nil ? .crash : command != nil ? .failedCommand : moment != nil ? .moment : .note
    }

    public func json() throws -> Data {
        let e = JSONEncoder.iso
        e.keyEncodingStrategy = .convertToSnakeCase
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }

    /// Kinds the inbox can show. Anything else is only ever downloaded.
    static func mime(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "heic": return "image/heic"
        case "tif", "tiff": return "image/tiff"
        case "m4a": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "aif", "aiff": return "audio/aiff"
        default: return "application/octet-stream"
        }
    }
}

extension SessionLog.Event {
    /// The line the log got when this run ended. The log keeps whole seconds.
    public func isEnd(of run: RunRecord) -> Bool {
        text.hasPrefix(run.commandName) && abs(date.timeIntervalSince(run.finishedAt ?? run.startedAt)) < 2
    }
}
