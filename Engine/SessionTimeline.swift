import Foundation

/// The last stretch of a session as points along a line, for pointing at the moment something happened.
public struct SessionTimeline: Sendable {
    public struct Mark: Hashable, Sendable {
        public var event: SessionLog.Event
        /// Where it sits, 0 at the start of the line and 1 at the end.
        public var x: Double
    }
    public var marks: [Mark]
    public var start: Date
    public var end: Date

    /// `limit` events at most, from the last `span` seconds. Failures are kept over everything else, then the newest.
    /// Positions are half by the clock and half evenly spaced, so a busy minute still leaves room to click each one.
    public init(_ events: [SessionLog.Event], end: Date, span: TimeInterval = 30 * 60, limit: Int = 9) {
        let recent = events.filter { ![.started, .message].contains($0.kind) && $0.date <= end && $0.date >= end.addingTimeInterval(-span) }
        let failed = Set(recent.indices.filter { recent[$0].kind == .failed }.suffix(limit))
        let others = Set(recent.indices.filter { !failed.contains($0) }.suffix(limit - failed.count))
        let kept = recent.indices.filter { failed.contains($0) || others.contains($0) }.map { recent[$0] }
        // At least a minute, so a session that has just opened isn't stretched across the whole line.
        let start = min(kept.first?.date ?? end, end.addingTimeInterval(-60))
        let length = end.timeIntervalSince(start)
        marks = kept.enumerated().map { i, e in
            let clock = e.date.timeIntervalSince(start) / length, even = (Double(i) + 0.5) / Double(kept.count)
            return Mark(event: e, x: 0.02 + 0.96 * (clock + even) / 2)
        }
        self.start = start
        self.end = end
    }

    /// "Now", "40 sec ago", "2 min ago", "3 h ago".
    public static func ago(_ date: Date, from now: Date) -> String {
        let s = Int(now.timeIntervalSince(date))
        switch s {
        case ..<10: return "Just now"
        case ..<60: return "\(s) sec ago"
        case ..<3600: return "\(s / 60) min ago"
        default: return "\(s / 3600) h ago"
        }
    }
}
