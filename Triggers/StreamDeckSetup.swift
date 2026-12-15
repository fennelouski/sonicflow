import Foundation

/// Names, brightness and the Elgato app check for connected Stream Decks. No hardware access here.
public enum StreamDeckSetup {
    /// Elgato's own Stream Deck app. While it runs, it holds the devices.
    public static let elgatoBundleID = "com.elgato.StreamDeck"
    /// SoundFlow's bundle ID, from its staff's own `tccutil reset All org.soundflow.sfsx` advice. SoundFlow runs a
    /// second, nested app from Helpers, which may have another ID, so the name and "soundflow" still match too.
    public static let soundFlowBundleID = "org.soundflow.sfsx"
    /// Other apps that can drive Stream Decks, and so keep SonicFlow from them while they run.
    public struct Holder: Equatable, Sendable {
        public var name: String
        public var detail: String
    }

    /// The running apps that may hold the Stream Decks, from each running app's bundle ID and name. SoundFlow
    /// is matched by its bundle ID, any bundle ID containing "soundflow", or its name.
    public static func holders(running: [(bundleID: String?, name: String?)]) -> [Holder] {
        var out: [Holder] = []
        func add(_ h: Holder) { if !out.contains(h) { out.append(h) } }
        for app in running {
            let id = (app.bundleID ?? "").lowercased(), name = (app.name ?? "").lowercased()
            if id == elgatoBundleID.lowercased() {
                add(Holder(name: "Elgato's Stream Deck app", detail: "It may open again when you log in: to stop that, remove Stream Deck under System Settings > General > Login Items."))
            } else if id == soundFlowBundleID || id.contains("soundflow") || name == "soundflow" {
                add(Holder(name: "SoundFlow", detail: "SoundFlow drives Stream Decks on its paid plans and trial, not on SoundFlow Free, the plan that comes with Pro Tools. If it's using yours, quit it here; you can keep it installed. It may open again when you log in: if it does, look for it under System Settings > General > Login Items. While both are open, give SonicFlow and SoundFlow different shortcuts, or one key may run a command in each."))
            }
        }
        return out
    }

    /// Whether a running app is the holder with that name.
    public static func isHolder(_ name: String, bundleID: String?, appName: String?) -> Bool {
        holders(running: [(bundleID, appName)]).contains { $0.name == name }
    }

    public static let defaultBrightness = 70
    public static let brightnessRange = 10...100

    /// What to call each device: the name you gave it, else its model, numbered when two unnamed devices share a model.
    public static func names(for devices: [(id: String, model: String)], custom: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        let unnamed = devices.filter { (custom[$0.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
        let counts = Dictionary(grouping: unnamed, by: \.model).mapValues(\.count)
        var seen: [String: Int] = [:]
        for d in devices {
            if let c = custom[d.id]?.trimmingCharacters(in: .whitespaces), !c.isEmpty { out[d.id] = c; continue }
            seen[d.model, default: 0] += 1
            out[d.id] = (counts[d.model] ?? 0) > 1 ? "\(d.model) \(seen[d.model]!)" : d.model
        }
        return out
    }

    /// The brightness to send, from a saved value or the default, kept in range.
    public static func brightness(_ saved: Int?) -> Int {
        min(max(saved ?? defaultBrightness, brightnessRange.lowerBound), brightnessRange.upperBound)
    }

    /// Brightness steps for Identify: a few bright and dim flashes, then back to where it was.
    public static func identifySteps(restoring level: Int) -> [Int] {
        Array(repeating: [100, 10], count: 3).flatMap { $0 } + [brightness(level)]
    }

    /// Which devices a "Show deck" step means: every one when no name is given, else those whose
    /// name matches, ignoring case. Throws when a name is given and nothing connected has it.
    public static func devices(named name: String?, in names: [String: String]) throws -> [String] {
        let wanted = (name ?? "").trimmingCharacters(in: .whitespaces)
        if wanted.isEmpty || wanted.lowercased() == "all" { return names.keys.sorted() }
        let hits = names.filter { $0.value.compare(wanted, options: .caseInsensitive) == .orderedSame }.keys.sorted()
        if hits.isEmpty {
            let have = names.values.sorted()
            throw StreamDeckChoiceError.notConnected(wanted, connected: have)
        }
        return hits
    }
}

public enum StreamDeckChoiceError: Error, CustomStringConvertible, Equatable {
    case notConnected(String, connected: [String])
    public var description: String {
        switch self {
        case .notConnected(let name, let have):
            return have.isEmpty ? "No Stream Deck called \"\(name)\" is connected. None are connected now."
                : "No Stream Deck called \"\(name)\" is connected. Connected: \(have.joined(separator: ", "))."
        }
    }
}
