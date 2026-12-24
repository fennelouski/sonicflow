import Foundation

/// A command is a macro (JSON steps) or a script (JavaScript). Both carry the same metadata.
/// File format is documented in Docs/command-format.md.
public struct Command: Identifiable, Hashable, Sendable {
    public static let currentSchemaVersion = 1

    public enum Kind: Hashable, Sendable {
        case macro
        case script(source: String)
        public var isScript: Bool { if case .script = self { return true }; return false }
    }

    public var schemaVersion: Int
    public var id: String
    public var name: String
    /// Bundle identifier of the app this command targets, such as com.avid.ProTools.
    public var app: String?
    public var version: Int
    public var icon: String?
    public var tags: [String]
    public var summary: String?
    public var favorite: Bool
    public var inputs: [CommandInput]
    public var steps: [Step]
    public var onError: OnError
    public var requires: Requirements?
    /// Marks commands that change a session. The engine asks the app to save first (undo safety).
    public var destructive: Bool
    public var kind: Kind
    /// Fields this version doesn't know about. Written back unchanged.
    public var extra: [String: JSONValue]

    public init(id: String = IDGenerator.make(), name: String, app: String? = nil, version: Int = 1, icon: String? = nil,
                tags: [String] = [], summary: String? = nil, favorite: Bool = false, inputs: [CommandInput] = [],
                steps: [Step] = [], onError: OnError = .stop, requires: Requirements? = nil, destructive: Bool = false,
                kind: Kind = .macro, extra: [String: JSONValue] = [:]) {
        self.schemaVersion = Command.currentSchemaVersion
        self.id = id; self.name = name; self.app = app; self.version = version; self.icon = icon
        self.tags = tags; self.summary = summary; self.favorite = favorite; self.inputs = inputs; self.steps = steps
        self.onError = onError; self.requires = requires; self.destructive = destructive; self.kind = kind; self.extra = extra
    }

    static let knownKeys: Set<String> = ["schemaVersion", "id", "name", "app", "version", "icon", "tags", "description",
                                         "favorite", "inputs", "steps", "onError", "requires", "destructive"]

    /// Builds a command from its JSON metadata. `source` is set for scripts.
    public init(json: JSONValue, source: String? = nil) throws {
        guard case .object(var o) = json else { throw FormatError.invalid("A command file must hold a JSON object") }
        guard let id = o["id"]?.stringValue, !id.isEmpty else { throw FormatError.missingField("id") }
        guard let name = o["name"]?.stringValue else { throw FormatError.missingField("name") }
        self.schemaVersion = o["schemaVersion"]?.intValue ?? 1
        self.id = id
        self.name = name
        self.app = o["app"]?.stringValue
        self.version = o["version"]?.intValue ?? 1
        self.icon = o["icon"]?.stringValue
        self.tags = o["tags"]?.arrayValue?.compactMap(\.stringValue) ?? []
        self.summary = o["description"]?.stringValue
        self.favorite = o["favorite"]?.boolValue ?? false
        self.inputs = try (o["inputs"]?.arrayValue ?? []).map(CommandInput.init(json:))
        self.steps = (o["steps"]?.arrayValue ?? []).map(Step.init(json:))
        self.onError = OnError(json: o["onError"])
        self.requires = o["requires"].flatMap(Requirements.init(json:))
        self.destructive = o["destructive"]?.boolValue ?? false
        self.kind = source.map { .script(source: $0) } ?? .macro
        for k in Command.knownKeys { o.removeValue(forKey: k) }
        self.extra = o
    }

    public func toJSON(includeSteps: Bool = true) -> JSONValue {
        var o = extra
        o["schemaVersion"] = .number(Double(Command.currentSchemaVersion))
        o["id"] = .string(id)
        o["name"] = .string(name)
        if let app { o["app"] = .string(app) }
        o["version"] = .number(Double(version))
        if let icon { o["icon"] = .string(icon) }
        if !tags.isEmpty { o["tags"] = .array(tags.map(JSONValue.string)) }
        if let summary { o["description"] = .string(summary) }
        if favorite { o["favorite"] = true }
        if !inputs.isEmpty { o["inputs"] = .array(inputs.map { $0.toJSON() }) }
        if includeSteps, !kind.isScript { o["steps"] = .array(steps.map { .object($0.json) }) }
        o["onError"] = onError.toJSON()
        if let requires { o["requires"] = requires.toJSON() }
        if destructive { o["destructive"] = true }
        return .object(o)
    }

    /// Every action this command uses, including nested steps. Used for pack permissions and "used by".
    public var allSteps: [Step] { Step.flatten(steps) }

    /// Permissions a reviewer should see before the first run of an imported command.
    public var sensitivePermissions: Set<String> {
        var p = Set<String>()
        if case .script(let src) = kind {
            if src.contains("shell(") || src.contains("system.shell") || src.contains("system.exec(") { p.insert("shell") }
            if src.contains("appleScript(") || src.contains("system.appleScript") || src.contains("execAppleScript") || src.contains("__osa") { p.insert("appleScript") }
            if src.contains("openURL(") || src.contains("osc.send") || src.contains("system.openURL") { p.insert("network") }
            if src.contains("files.write") || src.contains("file.writeText") || src.contains("file.writeJson")
                || src.contains("files.trash") || src.contains("file.delete") { p.insert("files") }
        }
        for s in allSteps {
            if s.action == "system.shell" { p.insert("shell") }
            if s.action == "system.appleScript" { p.insert("appleScript") }
            if s.action == "system.openURL" { p.insert("network") }
            if s.action == "files.writeText" || s.action == "files.trash" { p.insert("files") }
        }
        return p
    }
}

public struct CommandInput: Hashable, Sendable {
    public enum InputType: String, Sendable, CaseIterable { case text, number, choice, bool, file }
    public var key: String
    public var type: InputType
    public var prompt: String
    public var defaultValue: JSONValue?
    public var options: [String]

    public init(key: String, type: InputType = .text, prompt: String, defaultValue: JSONValue? = nil, options: [String] = []) {
        self.key = key; self.type = type; self.prompt = prompt; self.defaultValue = defaultValue; self.options = options
    }

    public init(json: JSONValue) throws {
        guard let key = json["key"]?.stringValue else { throw FormatError.missingField("inputs[].key") }
        self.key = key
        self.type = InputType(rawValue: json["type"]?.stringValue ?? "text") ?? .text
        self.prompt = json["prompt"]?.stringValue ?? key
        self.defaultValue = json["default"]
        self.options = json["options"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    public func toJSON() -> JSONValue {
        var o: [String: JSONValue] = ["key": .string(key), "type": .string(type.rawValue), "prompt": .string(prompt)]
        if let defaultValue { o["default"] = defaultValue }
        if !options.isEmpty { o["options"] = .array(options.map(JSONValue.string)) }
        return .object(o)
    }
}

public enum OnError: Hashable, Sendable {
    case stop
    case `continue`
    case cleanup(commandID: String)

    init(json: JSONValue?) {
        switch json {
        case .string("continue"): self = .continue
        case .string(let s) where s.hasPrefix("run:"): self = .cleanup(commandID: String(s.dropFirst(4)))
        case .object(let o): self = o["run"]?.stringValue.map { .cleanup(commandID: $0) } ?? .stop
        default: self = .stop
        }
    }

    func toJSON() -> JSONValue {
        switch self {
        case .stop: return "stop"
        case .continue: return "continue"
        case .cleanup(let id): return ["run": .string(id)]
        }
    }
}

public struct Requirements: Hashable, Sendable {
    /// Semver-like constraint such as ">=2024.3".
    public var appVersion: String?
    public var extra: [String: JSONValue]

    public init(appVersion: String?) { self.appVersion = appVersion; self.extra = [:] }

    init?(json: JSONValue) {
        guard case .object(var o) = json else { return nil }
        appVersion = o.removeValue(forKey: "appVersion")?.stringValue
        extra = o
    }
    func toJSON() -> JSONValue {
        var o = extra
        if let appVersion { o["appVersion"] = .string(appVersion) }
        return .object(o)
    }
}

/// One step of a macro. Stored as its raw JSON object, so per-action parameters and unknown fields round-trip.
public struct Step: Hashable, Sendable, Identifiable {
    public var json: [String: JSONValue]
    /// Editor-only identity. Not saved.
    public let id: UUID

    public init(action: String, _ params: [String: JSONValue] = [:]) {
        var j = params
        j["action"] = .string(action)
        self.json = j
        self.id = UUID()
    }
    public init(json: JSONValue) {
        self.json = json.objectValue ?? [:]
        self.id = UUID()
    }

    public static func == (a: Step, b: Step) -> Bool { a.json == b.json }
    public func hash(into h: inout Hasher) { h.combine(json) }

    public var action: String {
        get { json["action"]?.stringValue ?? "" }
        set { json["action"] = .string(newValue) }
    }
    public subscript(key: String) -> JSONValue? {
        get { json[key] }
        set { json[key] = newValue }
    }
    public var target: Target? {
        get { json["target"].flatMap(Target.init(json:)) }
        set { json["target"] = newValue?.toJSON() }
    }
    public var timeoutMs: Int? {
        get { json["timeoutMs"]?.intValue }
        set { json["timeoutMs"] = newValue.map { .number(Double($0)) } }
    }
    public var retries: Int {
        get { json["retries"]?.intValue ?? 0 }
        set { json["retries"] = newValue == 0 ? nil : .number(Double(newValue)) }
    }
    public var optional: Bool {
        get { json["optional"]?.boolValue ?? false }
        set { json["optional"] = newValue ? true : nil }
    }

    /// What to say when this step fails, in your own words, such as "Select a track first". It leads the
    /// failure message; what actually went wrong follows it.
    public var failMessage: String? {
        get { json["failMessage"]?.stringValue.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
        set { json["failMessage"] = newValue.flatMap { $0.isEmpty ? nil : .string($0) } }
    }
    /// App versions this step is for, such as "<13" or ">=13", so one command can press Logic Pro 12's key on 12
    /// and Logic Pro 13's on 13. Steps for other versions are skipped. Empty means every version.
    public var appVersions: String? {
        get { json["appVersions"]?.stringValue.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
        set { json["appVersions"] = newValue.flatMap { $0.isEmpty ? nil : .string($0) } }
    }

    public var disabled: Bool {
        get { json["disabled"]?.boolValue ?? false }
        set { json["disabled"] = newValue ? true : nil }
    }
    /// Stores the action's result in a variable for later steps: `{{name}}`.
    public var saveAs: String? {
        get { json["saveAs"]?.stringValue }
        set { json["saveAs"] = newValue.map(JSONValue.string) }
    }
    public var note: String? {
        get { json["note"]?.stringValue }
        set { json["note"] = newValue.map(JSONValue.string) }
    }

    /// Nested step lists for flow actions.
    public static let nestedKeys = ["then", "else", "steps", "catch"]

    public func nested(_ key: String) -> [Step] {
        (json[key]?.arrayValue ?? []).map(Step.init(json:))
    }

    public static func flatten(_ steps: [Step]) -> [Step] {
        steps.flatMap { s in [s] + nestedKeys.flatMap { flatten(s.nested($0)) } }
    }
}

/// Describes a control by role, label, identifier and position in the tree, tried in that order.
public struct Target: Hashable, Sendable, Codable {
    public var role: String?
    public var label: String?
    public var identifier: String?
    /// Child indexes from the window down to the control.
    public var path: [Int]?
    /// Window title to search in. Defaults to the focused window, then all windows.
    /// `@dialog` means whichever dialog, modal window or sheet is open, whatever its title.
    public var window: String?
    public static let openDialog = "@dialog"
    /// Which match to use when several controls fit. Zero based.
    public var index: Int?
    /// Only look inside a control whose label matches this, such as one track's header: `Vocal - * Track`.
    /// Takes `*` and `?` wildcards, like `label`.
    public var within: String?
    /// Only a control whose current value matches, such as `* Samples` for the pop-up that shows a buffer size.
    /// Takes `*` and `?` wildcards. Unlike the label, it changes as the control does, so a target with a value
    /// also checks the control is in the state a command expects before it acts.
    public var value: String?
    /// The controls it's inside, outermost first, each found within the one before: a track's strip, then its insert
    /// section. For what `within` can't say, such as the third cell of the second row.
    public var inside: [Target]?
    /// Only a control directly inside `inside` (or the window), not one deeper down. `within` doesn't count here.
    public var direct: Bool?
    /// A control that `ui.list` found earlier in the same session, so it's used again without a search. It isn't
    /// kept in files: when the control is gone, the rest of the target finds it.
    public var ref: String?

    public init(role: String? = nil, label: String? = nil, identifier: String? = nil, path: [Int]? = nil, window: String? = nil,
                index: Int? = nil, within: String? = nil, value: String? = nil, inside: [Target]? = nil, direct: Bool? = nil, ref: String? = nil) {
        self.role = role; self.label = label; self.identifier = identifier; self.path = path; self.window = window; self.index = index
        self.within = within; self.value = value; self.inside = inside; self.direct = direct; self.ref = ref
    }

    /// Whether a control's current value fits `value`: case aside, with wildcards.
    public static func valueMatches(_ pattern: String, _ current: String?) -> Bool {
        guard let current else { return false }
        return pattern.contains("*") || pattern.contains("?") ? Wildcard.matches(pattern, current)
            : current.caseInsensitiveCompare(pattern) == .orderedSame
    }

    public init?(json: JSONValue) {
        guard let t = try? JSONBridge.fromJSON(Target.self, json) else { return nil }
        self = t
    }
    public func toJSON() -> JSONValue { (try? JSONBridge.toJSON(self)) ?? .null }

    /// "button" for AXButton, "pop-up menu" for AXPopUpButton, and so on.
    public static func friendlyRole(_ role: String?) -> String {
        guard var r = role else { return "control" }
        if r.hasPrefix("AX") { r.removeFirst(2) }
        let map = ["button": "button", "popupbutton": "pop-up menu", "checkbox": "checkbox", "radiobutton": "radio button",
                   "textfield": "text field", "statictext": "text", "slider": "slider", "menuitem": "menu item",
                   "window": "window", "row": "row", "cell": "cell", "combobox": "combo box", "tab": "tab", "group": "group"]
        return map[r.lowercased()] ?? r.lowercased()
    }

    /// Plain description used in failure messages, such as "the Create button".
    public var plainDescription: String {
        if let within, !within.isEmpty {
            var inner = self
            inner.within = nil
            return inner.plainDescription + " in \(within)"
        }
        if let outer = inside?.last {
            var inner = self
            inner.inside = nil
            return inner.plainDescription + " in " + outer.plainDescription
        }
        if let value, !value.isEmpty, label?.isEmpty ?? true { return "the \(Target.friendlyRole(role)) showing \(value)" }
        if let label, !label.isEmpty { return "the \(label) \(Target.friendlyRole(role))" }
        if let identifier { return "the \(Target.friendlyRole(role)) with identifier \(identifier)" }
        if let path { return "the \(Target.friendlyRole(role)) at \(path.map(String.init).joined(separator: "."))" }
        return "a \(Target.friendlyRole(role))"
    }
}

public enum FormatError: Error, LocalizedError, Equatable {
    case invalid(String)
    case missingField(String)
    case unsupportedSchema(Int)

    public var errorDescription: String? {
        switch self {
        case .invalid(let s): return s
        case .missingField(let f): return "The file is missing the \"\(f)\" field."
        case .unsupportedSchema(let v): return "This file uses format version \(v), which is newer than this app. Update the app to open it."
        }
    }
}

/// Stable, sortable IDs (time prefix + randomness, Crockford base32). Never reused.
public enum IDGenerator {
    static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    public static func make(date: Date = Date()) -> String {
        var ms = UInt64(max(0, date.timeIntervalSince1970 * 1000))
        var time = [Character](repeating: "0", count: 8)
        for i in stride(from: 7, through: 0, by: -1) { time[i] = alphabet[Int(ms % 32)]; ms /= 32 }
        let rand = (0..<8).map { _ in alphabet[Int.random(in: 0..<32)] }
        return String(time + rand)
    }
}
