import Foundation

/// A named set of input values for a command, such as "New vocal track" with "Backing vocal" and
/// "Talkback" presets. Anywhere a command ID goes (deck keys, triggers, OSC, the CLI, flow.runCommand),
/// `commandID#preset` runs the command with that preset's values. Inputs a preset leaves out are asked
/// for as usual.
public struct CommandPreset: Hashable, Sendable, Identifiable {
    /// Optional stable ID. When missing, the name is the key, so renaming the preset breaks references.
    public var presetID: String?
    public var name: String
    public var inputs: [String: JSONValue]
    public var icon: String?

    public init(id: String? = nil, name: String, inputs: [String: JSONValue] = [:], icon: String? = nil) {
        self.presetID = id; self.name = name; self.inputs = inputs; self.icon = icon
    }

    /// What follows `#` in a reference.
    public var key: String { presetID ?? name }
    public var id: String { key }

    public init?(json: JSONValue) {
        guard let name = json["name"]?.stringValue, !name.isEmpty else { return nil }
        self.name = name
        self.presetID = json["id"]?.stringValue
        self.inputs = json["inputs"]?.objectValue ?? [:]
        self.icon = json["icon"]?.stringValue
    }

    public func toJSON() -> JSONValue {
        var o: [String: JSONValue] = ["name": .string(name), "inputs": .object(inputs)]
        if let presetID { o["id"] = .string(presetID) }
        if let icon { o["icon"] = .string(icon) }
        return .object(o)
    }
}

/// `commandID` or `commandID#preset`.
public struct CommandRef: Hashable, Sendable {
    public static let separator: Character = "#"
    public var commandID: String
    public var presetKey: String?

    public init(commandID: String, presetKey: String? = nil) { self.commandID = commandID; self.presetKey = presetKey }

    public init(_ ref: String) {
        if let i = ref.firstIndex(of: Self.separator) {
            commandID = String(ref[..<i])
            let rest = String(ref[ref.index(after: i)...])
            presetKey = rest.isEmpty ? nil : rest
        } else {
            commandID = ref; presetKey = nil
        }
    }

    public var string: String { presetKey.map { "\(commandID)\(Self.separator)\($0)" } ?? commandID }
}

extension Command {
    /// Presets live in the file's "presets" array, which older versions kept as an unknown field.
    public var presets: [CommandPreset] {
        get { extra["presets"]?.arrayValue?.compactMap(CommandPreset.init(json:)) ?? [] }
        set { extra["presets"] = newValue.isEmpty ? nil : .array(newValue.map { $0.toJSON() }) }
    }

    /// Finds a preset by ID, or by name ignoring case.
    public func preset(_ key: String) -> CommandPreset? {
        let all = presets
        return all.first { $0.presetID == key } ?? all.first { $0.name.compare(key, options: .caseInsensitive) == .orderedSame }
    }

    /// This command as a preset runs it: its name shows the preset, and the preset's values become inputs
    /// so they aren't asked for.
    public func applying(_ preset: CommandPreset) -> Command {
        var c = self
        c.name = "\(name): \(preset.name)"
        if let icon = preset.icon { c.icon = icon }
        return c
    }
}
