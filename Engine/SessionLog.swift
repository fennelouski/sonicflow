import Foundation

/// What happened since the app opened, one line per event: screens, runs and problems. It's a small text file in
/// the library's logs folder, so it's still there after a crash, and it goes nowhere unless you add it to feedback.
/// The session before this one is kept beside it, since that's the one a crash report is about.
public final class SessionLog: @unchecked Sendable {
    public let directory: URL
    public let limit: Int
    private let lock = NSLock()
    private var lines: [String] = []

    /// One thing that happened. A line of the log is its time, its kind and its text.
    public struct Event: Hashable, Sendable {
        public enum Kind: String, Sendable { case app, screen, started, passed, failed, message }
        public var kind: Kind
        public var date: Date
        public var text: String
        public init(_ kind: Kind, _ text: String, at date: Date) { self.kind = kind; self.text = text; self.date = date }

        init?(line: Substring) {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let date = ISO8601DateFormatter().date(from: String(parts[0])), let kind = Kind(rawValue: String(parts[1])) else { return nil }
            self.init(kind, parts[2].trimmingCharacters(in: .whitespaces), at: date)
        }
    }

    static let quit = "Quit"

    public init(directory: URL, limit: Int = 400) {
        self.directory = directory
        self.limit = limit
    }

    public var currentURL: URL { directory.appendingPathComponent("session.log") }
    public var previousURL: URL { directory.appendingPathComponent("session-previous.log") }

    /// Starts a new session, keeping the last one as the previous.
    public func start(_ detail: String, at date: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if fm.fileExists(atPath: currentURL.path) {
            try? fm.removeItem(at: previousURL)
            try? fm.moveItem(at: currentURL, to: previousURL)
        }
        lines = []
        add(Event(.app, "Opened \(detail)", at: date))
    }

    public func record(_ kind: Event.Kind, _ text: String, at date: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        add(Event(kind, text, at: date))
    }

    /// Marks this session as ended on purpose.
    public func end(at date: Date = Date()) { record(.app, Self.quit, at: date) }

    public var text: String { lock.lock(); defer { lock.unlock() }; return lines.joined(separator: "\n") }

    public var events: [Event] { Self.events(in: text) }
    public var previousEvents: [Event] { Self.events(in: previousText ?? "") }
    static func events(in text: String) -> [Event] { text.split(separator: "\n").compactMap(Event.init(line:)) }

    public var previousText: String? { try? String(contentsOf: previousURL, encoding: .utf8) }

    /// When the previous session opened, if it never got as far as quitting: a crash, a force quit or a power cut.
    public var previousEndedEarly: Date? {
        let all = previousEvents
        guard let first = all.first, let last = all.last, !(last.kind == .app && last.text == Self.quit) else { return nil }
        return first.date
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        lines = []
        try? FileManager.default.removeItem(at: currentURL)
        try? FileManager.default.removeItem(at: previousURL)
    }

    private func add(_ e: Event) {
        let line = "\(ISO8601DateFormatter().string(from: e.date))  \(e.kind.rawValue)  \(e.text.replacingOccurrences(of: "\n", with: " "))"
        lines.append(line)
        if lines.count > limit {
            // Rewritten rather than appended to, with room to spare so it isn't rewritten on every event.
            // The first line says when the session opened, so it stays.
            lines = [lines[0]] + lines.suffix(limit * 3 / 4)
            try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: currentURL)
        } else if let h = try? FileHandle(forWritingTo: currentURL) {
            h.seekToEndOfFile(); h.write(Data((line + "\n").utf8)); try? h.close()
        } else {
            try? Data((line + "\n").utf8).write(to: currentURL)
        }
    }
}
