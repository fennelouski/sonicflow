import Foundation

// MARK: Live app state on keys
//
// A pack can declare state watches: "protools.loop is whether Options > Loop Playback is ticked".
// While that app is in front, the watcher reads each watched menu item about once a second and sets
// the state key, so deck keys, Stream Deck keys and phone keys can light with state rules
// ({"key": "protools.loop", "equals": true, "color": ...}). Nothing is clicked.

public struct StateWatch: Codable, Hashable, Sendable {
    /// The state key to set, such as "protools.loop". Letters, digits, dots, dashes and underscores.
    public var key: String
    /// The app whose menu is read, by bundle ID.
    public var app: String
    /// The menu item whose checkmark is read, such as ["Options", "Loop Playback"].
    public var menu: [String]
    /// What the key means, for the deck designer's state rule menu: "Loop Playback is on".
    public var label: String?
    /// An action that only reads, such as "ptsl.tracks", whose answer the key holds instead of a menu's checkmark.
    /// It's asked only while something on show uses the key, and an app that doesn't answer isn't reported as a problem.
    public var action: String?
    public var params: [String: JSONValue]?

    public init(key: String, app: String, menu: [String] = [], label: String? = nil, action: String? = nil, params: [String: JSONValue]? = nil) {
        self.key = key; self.app = app; self.menu = menu; self.label = label; self.action = action; self.params = params
    }

    public var display: String { label ?? action.map { "What \($0) answers" } ?? "\(menu.joined(separator: " > ")) is ticked" }

    static let keyCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))

    /// Problems lint reports for a pack's watches.
    public static func problems(_ watches: [StateWatch]) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        for (i, w) in watches.enumerated() {
            let name = "state watch \(i + 1) (\(w.key.isEmpty ? "no key" : w.key))"
            if w.key.isEmpty || w.key.unicodeScalars.contains(where: { !keyCharacters.contains($0) }) {
                out.append("\(name): the key may only have letters, digits, dots, dashes and underscores.")
            }
            if w.key.hasPrefix("command.") || w.key.hasPrefix("surface.") { out.append("\(name): keys starting \(w.key.split(separator: ".")[0]). are set by SonicFlow itself.") }
            if !seen.insert(w.key).inserted { out.append("\(name): another watch sets the same key.") }
            if w.app.isEmpty { out.append("\(name) needs an app.") }
            if let action = w.action {
                if let spec = ActionCatalog.byName[action] {
                    if spec.sideEffect { out.append("\(name): \(action) changes something, so it can't be watched.") }
                } else { out.append("\(name): there's no action called \(action).") }
                if !w.menu.isEmpty { out.append("\(name) has both a menu and an action: keep one.") }
            } else if w.menu.count < 2 || w.menu.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                out.append("\(name) needs a menu path of at least two items, such as Options > Loop Playback.")
            }
        }
        return out
    }
}

/// Polls state watches for the app in front and sets their state keys when they change.
public final class StateWatcher: @unchecked Sendable {
    /// After this many failed reads in a row a watch is paused until the watches are set again.
    public static let failureLimit = 3

    private let lock = NSLock()
    private var watches: [StateWatch] = []
    private var failures: [String: Int] = [:]
    private var lastError: [String: String] = [:]
    private var polling = false
    /// When an action watch may be asked next.
    private var nextAsk: [String: Date] = [:]
    /// Seconds between questions while an app answers, and once it has stopped answering.
    public static let askEvery: TimeInterval = 2, askAgainAfter: TimeInterval = 10
    /// Whether anything on show uses this state key. Action watches wait until something does.
    public var isShown: (@Sendable (String) -> Bool)?

    public init() {}

    public func set(_ watches: [StateWatch]) {
        lock.lock(); self.watches = watches; failures = [:]; lastError = [:]; nextAsk = [:]; lock.unlock()
    }

    public var current: [StateWatch] { lock.lock(); defer { lock.unlock() }; return watches }

    /// Watches that stopped because their menu couldn't be read, with the reason, for Troubleshooting.
    public var paused: [(watch: StateWatch, reason: String)] {
        lock.lock(); defer { lock.unlock() }
        return watches.compactMap { w in w.action == nil && (failures[w.key] ?? 0) >= Self.failureLimit ? (w, lastError[w.key] ?? "Couldn't read the menu.") : nil }
    }

    /// Reads the watches for this app once. Overlapping calls are skipped, so a slow app can't pile reads up.
    /// Returns the keys whose values changed.
    @discardableResult
    public func poll(frontmostApp: String?, engine: Engine, askNow: Bool = false, now: Date = Date()) async -> [String] {
        guard let app = frontmostApp, let due = begin(app, askNow: askNow, now: now) else { return [] }
        defer { locked { polling = false } }
        var changed: [String] = []
        for w in due {
            if let action = w.action {
                var value: JSONValue?
                do { value = try await engine.query(action, w.params ?? [:], app: w.app); locked { failures[w.key] = 0 } }
                catch {
                    // One missed answer, such as while a dialog is open, keeps what's shown. After a few, the list empties.
                    let missed = locked { () -> Int in failures[w.key, default: 0] += 1; return failures[w.key]! }
                    if missed >= Self.failureLimit {
                        locked { nextAsk[w.key] = now.addingTimeInterval(Self.askAgainAfter) }
                        value = .array([])
                    }
                }
                if let value, engine.state[w.key] != value {
                    engine.setState(w.key, value)
                    changed.append(w.key)
                }
                continue
            }
            do {
                let v = try await engine.query("menu.isChecked", ["path": .array(w.menu.map { .string($0) }), "app": .string(w.app)], app: w.app)
                let on = JSONValue.bool(v.isTruthy)
                locked { failures[w.key] = 0 }
                if engine.state[w.key] != on {
                    engine.setState(w.key, on)
                    changed.append(w.key)
                }
            } catch {
                let reason = (error as? AutomationError)?.userMessage ?? error.localizedDescription
                locked { failures[w.key, default: 0] += 1; lastError[w.key] = reason }
            }
        }
        return changed
    }

    /// The watches due for this app, or nil when a poll is already running.
    private func begin(_ app: String, askNow: Bool, now: Date) -> [StateWatch]? {
        let shown = locked { watches }.filter { $0.action != nil && $0.app == app && isShown?($0.key) != false }.map(\.key)
        return locked {
            if polling { return nil }
            polling = true
            return watches.filter { w in
                guard w.app == app else { return false }
                guard w.action != nil else { return !askNow && (failures[w.key] ?? 0) < Self.failureLimit }
                guard shown.contains(w.key), askNow || now >= nextAsk[w.key] ?? .distantPast else { return false }
                nextAsk[w.key] = now.addingTimeInterval(Self.askEvery)
                return true
            }
        }
    }

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
}
