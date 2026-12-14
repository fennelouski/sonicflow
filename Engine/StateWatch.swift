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

    public init(key: String, app: String, menu: [String], label: String? = nil) {
        self.key = key; self.app = app; self.menu = menu; self.label = label
    }

    public var display: String { label ?? "\(menu.joined(separator: " > ")) is ticked" }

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
            if w.menu.count < 2 || w.menu.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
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

    public init() {}

    public func set(_ watches: [StateWatch]) {
        lock.lock(); self.watches = watches; failures = [:]; lastError = [:]; lock.unlock()
    }

    public var current: [StateWatch] { lock.lock(); defer { lock.unlock() }; return watches }

    /// Watches that stopped because their menu couldn't be read, with the reason, for Troubleshooting.
    public var paused: [(watch: StateWatch, reason: String)] {
        lock.lock(); defer { lock.unlock() }
        return watches.compactMap { w in (failures[w.key] ?? 0) >= Self.failureLimit ? (w, lastError[w.key] ?? "Couldn't read the menu.") : nil }
    }

    /// Reads the watches for this app once. Overlapping calls are skipped, so a slow app can't pile reads up.
    /// Returns the keys whose values changed.
    @discardableResult
    public func poll(frontmostApp: String?, engine: Engine) async -> [String] {
        guard let app = frontmostApp, let due = begin(app) else { return [] }
        defer { locked { polling = false } }
        var changed: [String] = []
        for w in due {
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
    private func begin(_ app: String) -> [StateWatch]? {
        locked {
            if polling { return nil }
            polling = true
            return watches.filter { $0.app == app && (failures[$0.key] ?? 0) < Self.failureLimit }
        }
    }

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
}
