import Foundation

/// Movement worked out from the clock, for places that draw their own frames, such as Stream Deck keys.
public enum Motion {
    /// A spring's way from 0 to 1, `t` seconds in. `response` is about how long it takes; lower `damping` bounces more.
    public static func spring(_ t: Double, response: Double, damping: Double) -> Double {
        guard t > 0 else { return 0 }
        let w = 2 * Double.pi / response
        guard damping < 1 else { return 1 - (1 + w * t) * exp(-w * t) }
        let d = w * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * w * t) * (cos(d * t) + damping * w / d * sin(d * t))
    }

    /// Slow at both ends: 0 to 1 over `duration`.
    public static func ease(_ t: Double, over duration: Double) -> Double {
        let x = min(max(t / duration, 0), 1)
        return x * x * (3 - 2 * x)
    }
}

/// One picture of a Stream Deck key as it moves: what to do to the key's own picture.
public struct KeyFrame: Equatable, Sendable {
    public enum Mark: Equatable, Sendable { case done, warned, failed, stopped }
    /// The key's size: under 1 while it's held down.
    public var scale = 1.0
    /// Sideways, as a part of the key's width.
    public var shift = 0.0
    /// White laid over the key, 0 to 1.
    public var light = 0.0
    /// How much of the key shows, while a deck comes in.
    public var opacity = 1.0
    /// The light going round the edge while the command runs, 0 to 1, and how far round it is.
    public var ring = 0.0
    public var turn = 0.0
    /// How the command ended: a check, an exclamation mark, a cross or a square, each in its own color.
    public var mark: Mark?
    public var markScale = 1.0
    public var markOpacity = 0.0

    public init() {}
    /// The key as it is when nothing happens.
    public static let still = KeyFrame()
}

/// What happened to a Stream Deck key, and how it looks at any moment because of it. The key dips while it's held and
/// springs back, a light goes round it while its command runs, and a mark says how that ended.
public struct KeyMotion: Sendable {
    /// Set when the Mac is asked to reduce motion: the light and marks stay, and nothing moves.
    public var calm: Bool
    private var down: Date?, up: Date?
    private var started: Date?, ended: Date?
    private var mark: KeyFrame.Mark?
    private var arrived: Date?
    private var nudged: Date?, nudge = 0.0

    static let dip = 0.86, fall = 0.08, markTime = 0.75, failedTime = 1.3, fade = 0.25
    /// A command this quick shows only how it ended.
    static let ringDelay = 0.25

    public init(calm: Bool = false) { self.calm = calm }

    public mutating func press(at t: Date) { down = t; up = nil; if started == nil { mark = nil; ended = nil } }
    public mutating func release(at t: Date) { if down != nil, up == nil { up = t } }
    /// A dial turned a step, to the left (-1) or right (1).
    public mutating func nudge(_ direction: Double, at t: Date) { nudged = t; nudge = direction }
    public mutating func start(at t: Date) { if started == nil { started = t }; mark = nil; ended = nil }
    public mutating func end(_ how: KeyFrame.Mark, at t: Date) {
        started = nil; mark = how
        // After the dip, so a command that's over at once still shows both.
        ended = down.map { max(t, $0.addingTimeInterval(0.18)) } ?? t
    }
    /// A new picture comes in, `delay` seconds from now. What the old one was doing is over.
    public mutating func arrive(at t: Date, delay: Double) {
        let held = up == nil ? down : nil
        self = KeyMotion(calm: calm)
        arrived = t.addingTimeInterval(delay)
        if held != nil { down = held; up = t }
    }

    /// Nothing moves any more, now or later, until something happens.
    public func isOver(at now: Date) -> Bool {
        if started != nil || (down != nil && up == nil && now.timeIntervalSince(down!) < Self.fall) { return false }
        func past(_ d: Date?, _ seconds: Double) -> Bool { d.map { now.timeIntervalSince($0) >= seconds } ?? true }
        return past(rise, 0.7) && past(ended, hold + Self.fade) && past(arrived, 0.6) && past(nudged, 0.6)
    }

    /// When the key starts coming back up: not before the dip has been seen.
    private var rise: Date? {
        guard let down, let up else { return nil }
        return max(up, down.addingTimeInterval(Self.fall))
    }
    private var hold: Double { mark == .failed ? Self.failedTime : Self.markTime }

    public func frame(at now: Date) -> KeyFrame {
        var f = KeyFrame()
        func since(_ d: Date?) -> Double? { d.map { now.timeIntervalSince($0) } }

        if let t = since(down) {
            if let r = since(rise), r >= 0 {
                f.scale = Self.dip + (1 - Self.dip) * Motion.spring(r, response: 0.3, damping: 0.45)
                f.light = 0.3 * (1 - Motion.ease(r, over: 0.35))
            } else {
                f.scale = 1 - (1 - Self.dip) * Motion.ease(t, over: Self.fall)
                f.light = 0.3
            }
        }
        if let t = since(nudged), t >= 0 {
            f.shift += nudge * 0.06 * exp(-7 * t) * cos(16 * t)
            f.light = max(f.light, 0.2 * (1 - Motion.ease(t, over: 0.3)))
        }
        if let t = since(arrived) {
            f.scale *= 0.7 + 0.3 * Motion.spring(t, response: 0.34, damping: 0.62)
            f.opacity = Motion.ease(t, over: 0.14)
        }
        if let t = since(started), t > Self.ringDelay {
            f.ring = Motion.ease(t - Self.ringDelay, over: 0.2)
            f.turn = (t / 1.2).truncatingRemainder(dividingBy: 1)
        }
        if let mark, let t = since(ended), t >= 0, t < hold + Self.fade {
            f.mark = mark
            f.markOpacity = Motion.ease(t, over: 0.1) * (1 - Motion.ease(t - hold, over: Self.fade))
            f.markScale = 0.4 + 0.6 * Motion.spring(t, response: 0.32, damping: 0.5)
            if mark == .failed { f.shift += 0.07 * exp(-6 * t) * sin(34 * t) }
        }
        if calm { f.scale = 1; f.shift = 0; f.turn = 0; f.markScale = 1 }
        return f
    }

    /// How long after the pressed key each key of a new deck comes in, so the deck spreads from the finger.
    public static func delay(for key: Int, from pressed: Int?, columns: Int) -> Double {
        guard columns > 0 else { return 0 }
        guard let pressed else { return Double(key / columns + key % columns) * 0.025 }
        let dy = Double(key / columns - pressed / columns), dx = Double(key % columns - pressed % columns)
        return (dx * dx + dy * dy).squareRoot() * 0.035
    }
}
