import Foundation

// MARK: App and window events

public struct AppEventInput: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case launched, quit, activated, windowOpened, windowClosed

        public var display: String {
            switch self {
            case .launched: return "opens"
            case .quit: return "quits"
            case .activated: return "comes forward"
            case .windowOpened: return "opens a window"
            case .windowClosed: return "closes a window"
            }
        }

        public var isWindow: Bool { self == .windowOpened || self == .windowClosed }
    }

    public var kind: Kind
    public var bundleID: String
    /// Window title pattern for window events. `*` matches anything; nil matches every window.
    public var titlePattern: String?

    public init(kind: Kind, bundleID: String, titlePattern: String? = nil) {
        self.kind = kind; self.bundleID = bundleID; self.titlePattern = titlePattern
    }

    public var display: String {
        var s = "\(AppNames.display(bundleID)) \(kind.display)"
        if kind.isWindow, let t = titlePattern, !t.isEmpty, t != "*" { s += " \"\(t)\"" }
        return s
    }

    public func matches(kind k: Kind, bundleID b: String, windowTitle: String?) -> Bool {
        guard k == kind, b == bundleID else { return false }
        guard kind.isWindow, let pattern = titlePattern, !pattern.isEmpty, pattern != "*" else { return true }
        guard let t = windowTitle else { return false }
        return Wildcard.matches(pattern, t)
    }
}

// MARK: This Mac and its devices

/// This Mac waking, or a Stream Deck, MIDI device or paired phone connecting or going away.
public struct SystemEventInput: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case wake, deviceConnected, deviceDisconnected

        public var display: String {
            switch self {
            case .wake: return "This Mac wakes"
            case .deviceConnected: return "A device connects"
            case .deviceDisconnected: return "A device disconnects"
            }
        }
        public var isDevice: Bool { self != .wake }
    }

    public enum Device: String, Codable, CaseIterable, Sendable {
        case any, streamDeck, midi, phone, keypad
        public var display: String {
            switch self {
            case .any: return "Any device"; case .streamDeck: return "Stream Deck"; case .midi: return "MIDI"; case .phone: return "Phone or tablet"
            case .keypad: return "X-keys"
            }
        }
    }

    public var kind: Kind
    public var device: Device
    /// Device name pattern, such as "Stream Deck XL*", or a serial number. `*` matches anything; nil matches every device.
    public var namePattern: String?

    public init(kind: Kind, device: Device = .any, namePattern: String? = nil) {
        self.kind = kind; self.device = device; self.namePattern = namePattern
    }

    public var display: String {
        guard kind.isDevice else { return kind.display }
        let what = namePattern.flatMap { $0.isEmpty || $0 == "*" ? nil : "\"\($0)\"" } ?? (device == .any ? "A device" : device.display)
        let typed = namePattern != nil && device != .any ? "\(device.display) \(what)" : what
        return "\(typed) \(kind == .deviceConnected ? "connects" : "disconnects")"
    }

    public func matches(kind k: Kind, device d: Device?, name: String?, serial: String? = nil) -> Bool {
        guard k == kind else { return false }
        guard kind.isDevice else { return true }
        if device != .any, device != d { return false }
        guard let pattern = namePattern, !pattern.isEmpty, pattern != "*" else { return true }
        return [name, serial].contains { $0.map { Wildcard.matches(pattern, $0) } ?? false }
    }
}

// MARK: Files

/// A file arriving in a folder. It counts once its size stops changing, so a bounce that is still
/// being written doesn't fire early.
public struct FileArrivalInput: Codable, Hashable, Sendable {
    /// Folder path. A leading ~ means the home folder.
    public var folder: String
    /// File name pattern, such as "*.wav". `*` matches anything.
    public var pattern: String

    public init(folder: String, pattern: String = "*") { self.folder = folder; self.pattern = pattern }

    public var folderURL: URL {
        let expanded = folder.hasPrefix("~") ? NSString(string: folder).expandingTildeInPath : folder
        return URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL
    }

    public var display: String {
        let name = folderURL.lastPathComponent
        return pattern == "*" || pattern.isEmpty ? "New file in \(name)" : "New \(pattern) in \(name)"
    }

    public func matches(path: String) -> Bool {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        guard url.deletingLastPathComponent().path == folderURL.path else { return false }
        return pattern.isEmpty || Wildcard.matches(pattern, url.lastPathComponent)
    }
}

// MARK: Schedule

/// A time of day, on chosen weekdays, or once on a date. Times are local to the Mac.
public struct Schedule: Codable, Hashable, Sendable {
    public var hour: Int
    public var minute: Int
    /// 1 is Sunday through 7, Saturday, as Calendar counts them. Empty means every day.
    public var weekdays: [Int]
    /// "2026-12-14" for a one-off run. Weekdays are ignored when this is set.
    public var date: String?

    public init(hour: Int = 2, minute: Int = 0, weekdays: [Int] = [], date: String? = nil) {
        self.hour = hour; self.minute = minute; self.weekdays = weekdays; self.date = date
    }

    public var timeText: String { String(format: "%02d:%02d", hour, minute) }

    static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    public var display: String {
        if let date { return "Once on \(date) at \(timeText)" }
        let days = Set(weekdays.filter { (1...7).contains($0) })
        if days.isEmpty || days.count == 7 { return "Every day at \(timeText)" }
        if days == [2, 3, 4, 5, 6] { return "Weekdays at \(timeText)" }
        if days == [1, 7] { return "Weekends at \(timeText)" }
        return days.sorted().map { Self.dayNames[$0 - 1] }.joined(separator: ", ") + " at \(timeText)"
    }

    /// Parses "02:00", "every day 02:00", "weekdays 9:30", "mon,wed 21:15" or "2026-12-14 02:00".
    public init?(parsing text: String) {
        var words = text.lowercased().replacingOccurrences(of: " at ", with: " ").split(whereSeparator: { $0 == " " }).map(String.init)
        guard let time = words.popLast() else { return nil }
        let hm = time.split(separator: ":").compactMap { Int($0) }
        guard hm.count == 2, (0...23).contains(hm[0]), (0...59).contains(hm[1]) else { return nil }
        var days: [Int] = []
        var date: String?
        let rest = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        switch rest {
        case "", "every day", "daily", "everyday": break
        case "weekdays": days = [2, 3, 4, 5, 6]
        case "weekends": days = [1, 7]
        default:
            if rest.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
                date = rest
            } else {
                for part in rest.split(whereSeparator: { $0 == "," || $0 == " " }) {
                    guard let i = Self.dayNames.firstIndex(where: { part.hasPrefix($0.lowercased()) }) else { return nil }
                    days.append(i + 1)
                }
            }
        }
        self.init(hour: hm[0], minute: hm[1], weekdays: Array(Set(days)).sorted(), date: date)
    }

    public var text: String {
        if let date { return "\(date) \(timeText)" }
        let days = Set(weekdays)
        if days.isEmpty || days.count == 7 { return "every day \(timeText)" }
        if days == [2, 3, 4, 5, 6] { return "weekdays \(timeText)" }
        if days == [1, 7] { return "weekends \(timeText)" }
        return days.sorted().map { Self.dayNames[$0 - 1].lowercased() }.joined(separator: ",") + " \(timeText)"
    }

    /// The first time this schedule comes up strictly after `date`.
    public func nextFire(after start: Date, calendar: Calendar = .current) -> Date? {
        if let date {
            let ymd = date.split(separator: "-").compactMap { Int($0) }
            guard ymd.count == 3 else { return nil }
            var c = DateComponents(); c.year = ymd[0]; c.month = ymd[1]; c.day = ymd[2]; c.hour = hour; c.minute = minute
            guard let d = calendar.date(from: c), d > start else { return nil }
            return d
        }
        var c = DateComponents(); c.hour = hour; c.minute = minute; c.second = 0
        var from = start
        for _ in 0..<8 {
            guard let d = calendar.nextDate(after: from, matching: c, matchingPolicy: .nextTime) else { return nil }
            if weekdays.isEmpty || weekdays.contains(calendar.component(.weekday, from: d)) { return d }
            from = d
        }
        return nil
    }
}
