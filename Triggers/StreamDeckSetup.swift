import Foundation

/// Names, brightness and the Elgato app check for connected Stream Decks. No hardware access here.
public enum StreamDeckSetup {
    /// Elgato's own Stream Deck app. While it runs, it holds the devices.
    public static let elgatoBundleID = "com.elgato.StreamDeck"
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
