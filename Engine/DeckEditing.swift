import Foundation

/// Copy, paste, duplicate and undo for keys in the deck designer.
public enum DeckEditing {
    /// The pasteboard type for a copied key, as JSON. Plain text gets the same JSON, so a key can be pasted
    /// into a message and back.
    public static let pasteboardType = "app.sonicflow.deck-key"

    public static func encode(_ button: DeckButton) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        return (try? enc.encode(button)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// A key from copied text, or nil when the text isn't one.
    public static func decode(_ text: String) -> DeckButton? {
        try? JSONDecoder().decode(DeckButton.self, from: Data(text.utf8))
    }

    /// The deck with `button` put on `position`, replacing what was there, as a new key with its own ID.
    public static func paste(_ button: DeckButton, at position: Int, into deck: Deck) -> Deck {
        guard position >= 0, position < deck.capacity else { return deck }
        var d = deck
        var b = button
        b.id = IDGenerator.make()
        b.position = position
        d.buttons.removeAll { $0.position == position }
        d.buttons.append(b)
        d.buttons.sort { $0.position < $1.position }
        return d
    }

    /// The first free key after `position`, going round to the start, leaving out the Back key a sub-deck keeps.
    /// Nil when every key is used.
    public static func nextFree(after position: Int, in deck: Deck) -> Int? {
        let n = deck.capacity
        guard n > 0 else { return nil }
        for step in 1..<max(n, 1) + 1 {
            let p = (position + step) % n
            if p == position { break }
            if deck.button(at: p) == nil && p != deck.backPosition { return p }
        }
        return nil
    }

    /// The deck with a copy of the key at `position` on the next free key, and where it went. Nil when there's no
    /// key there or no free key.
    public static func duplicate(at position: Int, in deck: Deck) -> (deck: Deck, position: Int)? {
        guard let b = deck.button(at: position), let to = nextFree(after: position, in: deck) else { return nil }
        return (paste(b, at: to, into: deck), to)
    }
}

/// Undo and redo for one deck being edited. Changes to the same key less than a second apart, such as typing its
/// label, are one step.
public struct DeckHistory: Sendable {
    private var undos: [(deck: Deck, key: Int?, at: Date)] = []
    private var redos: [Deck] = []
    public let limit: Int
    public static let mergeWindow: TimeInterval = 1

    public init(limit: Int = 100) { self.limit = limit }

    public var canUndo: Bool { !undos.isEmpty }
    public var canRedo: Bool { !redos.isEmpty }

    /// Notes the deck as it was before a change to `key` (a position, or nil for the deck itself).
    public mutating func record(_ before: Deck, key: Int?, at time: Date = Date()) {
        redos.removeAll()
        if let last = undos.last, key != nil, last.key == key, time.timeIntervalSince(last.at) < Self.mergeWindow {
            undos[undos.count - 1].at = time
            return
        }
        undos.append((before, key, time))
        if undos.count > limit { undos.removeFirst(undos.count - limit) }
    }

    /// The deck before the last change, given the deck now, which Redo brings back.
    public mutating func undo(current: Deck) -> Deck? {
        guard let last = undos.popLast() else { return nil }
        redos.append(current)
        return last.deck
    }

    public mutating func redo(current: Deck) -> Deck? {
        guard let next = redos.popLast() else { return nil }
        undos.append((current, nil, .distantPast))
        return next
    }

    public mutating func reset() { undos.removeAll(); redos.removeAll() }
}
