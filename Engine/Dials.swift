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
    public var color: String?

    public var id: Int { index }

    public init(index: Int, label: String = "", left: String? = nil, right: String? = nil, press: String? = nil,
                touch: String? = nil, color: String? = nil) {
        self.index = index; self.label = label; self.left = left; self.right = right; self.press = press; self.touch = touch; self.color = color
    }

    public var isEmpty: Bool { label.isEmpty && left == nil && right == nil && press == nil && touch == nil }
}

/// What a dial does with one piece of input: which command to run and the variables to pass it.
public enum DialEvent: Hashable, Sendable {
    case turn(dial: Int, delta: Int)
    case press(dial: Int)
    /// A tap on the touch strip, x in pixels across the strip.
    case touch(x: Int)
}

public struct DialAction: Hashable, Sendable {
    public var commandRef: String
    public var inputs: [String: JSONValue]
    public var description: String
}

extension Deck {
    /// The command a dial event runs on this deck, if any.
    public func action(for event: DialEvent, dialCount: Int, stripWidth: Int = 800) -> DialAction? {
        switch event {
        case .turn(let i, let delta) where delta != 0:
            guard let d = dial(i), let ref = delta < 0 ? d.left : d.right else { return nil }
            return DialAction(commandRef: ref, inputs: ["dialSteps": .number(Double(abs(delta))), "dialDelta": .number(Double(delta))],
                              description: "Dial \(i + 1) \(delta < 0 ? "left" : "right")")
        case .press(let i):
            guard let ref = dial(i)?.press else { return nil }
            return DialAction(commandRef: ref, inputs: [:], description: "Dial \(i + 1) press")
        case .touch(let x):
            guard dialCount > 0, stripWidth > 0 else { return nil }
            let i = min(dialCount - 1, max(0, x * dialCount / stripWidth))
            guard let ref = dial(i).flatMap({ $0.touch ?? $0.press }) else { return nil }
            return DialAction(commandRef: ref, inputs: [:], description: "Touch strip \(i + 1)")
        default:
            return nil
        }
    }
}
