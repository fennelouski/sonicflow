import Foundation

/// Which `{{name}}` placeholders a macro can fill, and the ones nothing sets, so a typo such as
/// `{{trackNme}}` is caught before it types an empty name into your DAW.
public enum VariableScope {
    /// Variables a run has without the command setting them: from the engine, or from the trigger that ran it.
    public static let builtIn: [String: String] = [
        "result": "What the step before returned",
        "index": "Inside Repeat or For each: 0, 1, 2…",
        "iteration": "Inside Repeat or For each: 1, 2, 3…",
        "error": "Inside a Try's other steps: what went wrong",
        "room": "This Mac's room name",
        "triggerFile": "File trigger: the file that arrived",
        "triggerApp": "App trigger: the app's bundle ID",
        "triggerWindow": "App trigger: the window's title",
        "triggerDevice": "Device trigger: the device's name",
        "triggerDeviceKind": "Device trigger: its kind",
        "triggerDeviceSerial": "Device trigger: its serial number",
        "midiValue": "MIDI trigger: the note's velocity or the CC's value",
        "dialSteps": "Stream Deck + dial: whole steps turned",
        "dialDelta": "Stream Deck + dial: how far it turned",
        "surfaceValue": "Phone fader: 0 to 1",
        "surfaceValue127": "Phone fader: 0 to 127",
        "surfaceDelta": "Spring-back fader: how far it moved, -1 to 1",
        "surfaceDelta127": "Spring-back fader: whole 1/127 steps",
        "surfaceSteps": "Spring-back fader: whole steps",
        "surfaceX": "XY pad: across, 0 to 1",
        "surfaceY": "XY pad: up, 0 to 1",
        "surfaceX127": "XY pad: across, 0 to 127",
        "surfaceY127": "XY pad: up, 0 to 127",
        "surfaceText": "Text field: what was typed",
    ]

    /// Names the command sets for itself: inputs, preset inputs, Save as and Set variable names, and For each items.
    public static func ownNames(in command: Command) -> Set<String> {
        var names = Set(command.inputs.map(\.key))
        for p in command.presets { names.formUnion(p.inputs.keys) }
        for s in command.allSteps {
            if let n = s.saveAs, !n.isEmpty { names.insert(n) }
            if s.action == "system.setVariable", let n = s["name"]?.stringValue, !n.isEmpty { names.insert(n) }
            if s.action == "flow.forEach" { names.insert(s["as"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? "item") }
        }
        return names
    }

    /// The variable names a text reads, without `.field` lookups or `?? fallback`. Placeholders with a fallback
    /// are left out when `skipFallbacks`, since they say what to use when the name isn't set.
    public static func placeholders(in text: String, skipFallbacks: Bool = true) -> [String] {
        var out: [String] = []
        var rest = Substring(text)
        while let open = rest.range(of: "{{"), let close = rest[open.upperBound...].range(of: "}}") {
            let inner = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            rest = rest[close.upperBound...]
            if skipFallbacks, inner.contains("??") { continue }
            let name = inner.split(separator: ".").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            if !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) { out.append(name) }
        }
        return out
    }

    public struct Unknown: Equatable, Sendable {
        public var step: Int
        public var name: String
        public var suggestion: String?
        /// False for a name a Calculate step reads without braces, such as tempo in "tempo + 1".
        public var braced = true
        public init(step: Int, name: String, suggestion: String?, braced: Bool = true) {
            self.step = step; self.name = name; self.suggestion = suggestion; self.braced = braced
        }
        public var message: String {
            "step \(step) uses \(braced ? "{{\(name)}}" : name), which nothing in the command sets" + (suggestion.map { ". Did you mean \($0)?" } ?? ". If it's a per-Mac variable, ignore this.")
        }
    }

    /// Placeholders in a macro's steps that no input, earlier step, trigger or the engine sets.
    /// `extra` adds names known elsewhere, such as this Mac's own variables.
    public static func unknown(in command: Command, extra: Set<String> = []) -> [Unknown] {
        guard case .macro = command.kind else { return [] }
        let known = ownNames(in: command).union(builtIn.keys).union(extra)
        var out: [Unknown] = []
        for (i, step) in command.allSteps.enumerated() {
            var seen = Set<String>()
            for text in Library.texts(of: step) + [step.saveAs ?? ""].filter({ $0.contains("{{") }) {
                for name in placeholders(in: text) where !known.contains(name) && seen.insert(name).inserted {
                    let near = known.map { ($0, ScriptCheck.distance($0.lowercased(), name.lowercased())) }
                        .filter { $0.1 <= max(1, name.count / 3) }.min { ($0.1, $0.0) < ($1.1, $1.0) }?.0
                    out.append(Unknown(step: i + 1, name: name, suggestion: near))
                }
            }
            if step.action == "system.calculate", let expression = step["expression"]?.stringValue {
                for name in Calculation.names(in: expression) where !known.contains(name) && seen.insert(name).inserted {
                    let near = known.map { ($0, ScriptCheck.distance($0.lowercased(), name.lowercased())) }
                        .filter { $0.1 <= max(1, name.count / 3) }.min { ($0.1, $0.0) < ($1.1, $1.0) }?.0
                    out.append(Unknown(step: i + 1, name: name, suggestion: near, braced: false))
                }
            }
        }
        return out
    }
}
