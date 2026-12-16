import Foundation

/// A knob on a Stream Deck +: a label for the touch strip above it and a command for each way it moves.
/// Commands are IDs or `commandID#preset`. Turns pass {{dialSteps}} (how many detents, at least 1) and
/// {{dialDelta}} (signed: negative is left), so one command can move a fader by the right amount.
public struct DeckDial: Codable, Identifiable, Hashable, Sendable {
    public var index: Int
    public var label: String
    public var left: String?
    public var right: String?
    public var press: String?
    /// Runs when the touch strip above this dial is tapped. Falls back to `press`.
    public var touch: String?
    /// Runs when the dial is pressed and held, or the strip above it is held. With a hold command, Press runs
    /// when the dial comes back up after a short press instead of on the way down.
    public var hold: String?
    public var color: String?

    public var id: Int { index }

    public init(index: Int, label: String = "", left: String? = nil, right: String? = nil, press: String? = nil,
                touch: String? = nil, hold: String? = nil, color: String? = nil) {
        self.index = index; self.label = label; self.left = left; self.right = right; self.press = press; self.touch = touch
        self.hold = hold; self.color = color
    }

    public var isEmpty: Bool { label.isEmpty && left == nil && right == nil && press == nil && touch == nil && hold == nil }

    /// How many of its five ways to use it have a command.
    public var setCount: Int { [left, right, press, touch, hold].compactMap { $0 }.count }
}

/// What a dial does with one piece of input: which command to run and the variables to pass it.
public enum DialEvent: Hashable, Sendable {
    case turn(dial: Int, delta: Int)
    /// The dial went down.
    case press(dial: Int)
    /// The dial came back up after this long.
    case release(dial: Int, heldFor: TimeInterval)
    /// A tap on the touch strip, x in pixels across the strip.
    case touch(x: Int)
    /// A finger held on the strip.
    case longTouch(x: Int)
    /// A finger dragged along the strip. It turns the dial page; it runs nothing itself.
    case swipe(fromX: Int, toX: Int)
}

public struct DialAction: Hashable, Sendable {
    public var commandRef: String
    public var inputs: [String: JSONValue]
    public var description: String
}

extension Deck {
    /// A press at least this long counts as a hold.
    public static let dialHoldSeconds: TimeInterval = 0.5
    /// A drag shorter than this, in strip pixels, is taken as a tap that wobbled.
    public static let swipeMinimum = 60

    /// How many pages of dials the deck has for a device with this many dials: dial 5 on a four-dial
    /// Stream Deck + is the first dial of page 2.
    public func dialPageCount(dialCount: Int) -> Int {
        guard dialCount > 0, let top = dials?.map(\.index).max() else { return 1 }
        return top / dialCount + 1
    }

    /// The page a swipe goes to: right to left is the next page, left to right the one before, wrapping
    /// round. Nil when there's one page or the finger hardly moved.
    public func dialPage(afterSwipeFrom fromX: Int, to toX: Int, page: Int, dialCount: Int) -> Int? {
        let pages = dialPageCount(dialCount: dialCount)
        guard pages > 1, abs(toX - fromX) >= Self.swipeMinimum else { return nil }
        let step = toX < fromX ? 1 : -1
        return ((page + step) % pages + pages) % pages
    }

    /// The command a dial event runs on this deck, if any. `page` is the dial page shown, so the device's
    /// dial 1 on page 2 is the deck's dial `dialCount + 1`.
    public func action(for event: DialEvent, dialCount: Int, stripWidth: Int = 800, page: Int = 0) -> DialAction? {
        let offset = max(0, page) * max(0, dialCount)
        func name(_ i: Int) -> String { page > 0 ? "Dial \(i + 1) on page \(page + 1)" : "Dial \(i + 1)" }
        func stripDial(_ x: Int) -> Int? {
            guard dialCount > 0, stripWidth > 0 else { return nil }
            return min(dialCount - 1, max(0, x * dialCount / stripWidth))
        }
        switch event {
        case .turn(let i, let delta) where delta != 0:
            guard let d = dial(i + offset), let ref = delta < 0 ? d.left : d.right else { return nil }
            return DialAction(commandRef: ref, inputs: ["dialSteps": .number(Double(abs(delta))), "dialDelta": .number(Double(delta))],
                              description: "\(name(i)) \(delta < 0 ? "left" : "right")")
        case .press(let i):
            // With a hold command, wait for the release to know which it was.
            guard let d = dial(i + offset), d.hold == nil, let ref = d.press else { return nil }
            return DialAction(commandRef: ref, inputs: [:], description: "\(name(i)) press")
        case .release(let i, let held):
            guard let d = dial(i + offset), let hold = d.hold else { return nil }
            if held >= Self.dialHoldSeconds { return DialAction(commandRef: hold, inputs: [:], description: "\(name(i)) hold") }
            guard let ref = d.press else { return nil }
            return DialAction(commandRef: ref, inputs: [:], description: "\(name(i)) press")
        case .touch(let x):
            guard let i = stripDial(x), let ref = dial(i + offset).flatMap({ $0.touch ?? $0.press }) else { return nil }
            return DialAction(commandRef: ref, inputs: [:], description: "Touch strip \(i + 1)")
        case .longTouch(let x):
            guard let i = stripDial(x), let ref = dial(i + offset).flatMap({ $0.hold ?? $0.touch ?? $0.press }) else { return nil }
            return DialAction(commandRef: ref, inputs: [:], description: "Touch strip \(i + 1) hold")
        default:
            return nil
        }
    }
}
