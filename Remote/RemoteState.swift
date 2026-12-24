import Foundation
import SurfaceWire

/// What the app knows from the Mac, and what's on screen. Changed only by events and the person's choices, so it can
/// be tested without a network or a screen.
public struct RemoteState: Sendable {
    public private(set) var snapshot: SurfaceSnapshot?
    /// A deck's ID, or "surface:" and a surface's.
    public private(set) var selected: String?
    public private(set) var searchHits: [SearchHit] = []
    public var searchQuery = ""

    /// For the app to act on after an event.
    public enum Effect: Equatable, Sendable {
        case flash(key: String, failed: Bool)
        case notice(String, failed: Bool)
        case forget(String)
    }

    public init(selected: String? = nil) { self.selected = selected }

    public var deck: SurfaceSnapshot.DeckView? { snapshot?.decks.first { $0.id == selected } }
    public var surface: SurfaceSnapshot.SurfaceView? { snapshot?.surfaces?.first { KeyID.surfacePrefix + $0.id == selected } }

    private func knows(_ id: String) -> Bool {
        guard let snapshot else { return false }
        return snapshot.decks.contains { $0.id == id } || (snapshot.surfaces ?? []).contains { KeyID.surfacePrefix + $0.id == id }
    }

    /// Shows a deck or surface. Ones the Mac hasn't sent are ignored.
    @discardableResult public mutating func select(_ id: String) -> Bool {
        guard knows(id) else { return false }
        selected = id
        return true
    }

    /// `busy` while a finger is on a control or another screen is up: the Mac's front app changing then doesn't
    /// switch decks.
    public mutating func receive(_ event: RemoteEvent, busy: Bool = false) -> [Effect] {
        switch event {
        case .welcome(let s):
            if let s { take(s) }
        case .snapshot(let s):
            take(s)
        case .showDeck(let id, let follow):
            if follow && (busy || selected?.hasPrefix(KeyID.surfacePrefix) == true) { break }
            select(id)
        case .runFinished(let r):
            var out: [Effect] = []
            if let k = r.key { out.append(.flash(key: k, failed: r.failed)) }
            if r.failed { out.append(.notice("\(r.name): \(r.message ?? "stopped")", failed: true)) }
            return out
        case .searchResults(let q, let hits):
            // Answers can arrive after more typing.
            if q == searchQuery { searchHits = hits }
        case .unpaired(let m): return [.forget(m)]
        case .problem(let m): return [.notice(m, failed: true)]
        case .runStarted, .pong, .unknown: break
        }
        return []
    }

    public mutating func clearSearch() { searchQuery = ""; searchHits = [] }

    private mutating func take(_ s: SurfaceSnapshot) {
        snapshot = s
        if let selected, knows(selected) { return }
        selected = s.activeDeckID ?? s.decks.first { $0.parentID == nil }?.id ?? s.surfaces?.first.map { KeyID.surfacePrefix + $0.id }
    }
}

/// How long to wait before connecting again: half a second, doubling to ten.
public struct Backoff: Sendable {
    private var tries = 0
    public init() {}
    public mutating func next() -> Double { defer { tries += 1 }; return min(10, 0.5 * pow(2, Double(min(tries, 10)))) }
    public mutating func reset() { tries = 0 }
}
