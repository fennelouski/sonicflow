import Foundation

/// Turns a macro's steps into a script that does the same thing, for when a command outgrows the step list.
/// Common steps become readable calls (`await keys.press("cmd+s")`); anything else becomes
/// `await action("name", {...})` with every setting kept, so the script always runs the same steps.
/// `{{name}}` values stay as they are: script steps fill them in just like macro steps.
public enum MacroToScript {
    public static func convert(_ command: Command) -> String {
        var lines = ["// Converted from the macro \"\(command.name)\". Each line runs one step, as before."]
        if !command.inputs.isEmpty {
            lines.append("// Inputs: " + command.inputs.map { "input.\($0.key)" }.joined(separator: ", ") + ". {{name}} values in steps still work.")
        }
        lines.append("")
        lines += body(command.steps, app: command.app, indent: "")
        return lines.joined(separator: "\n") + "\n"
    }

    /// Script lines for some steps, such as one copied from the step list.
    public static func lines(_ steps: [Step], app: String?) -> String {
        body(steps, app: app, indent: "").joined(separator: "\n")
    }

    static func body(_ steps: [Step], app: String?, indent: String) -> [String] {
        var out: [String] = []
        for step in steps {
            if let note = step.note, !note.isEmpty { out.append(indent + "// " + note.replacingOccurrences(of: "\n", with: " ")) }
            if step.disabled {
                out.append(indent + "// Turned off: " + generic(step).replacingOccurrences(of: "\n", with: " "))
                continue
            }
            out += line(step, app: app, indent: indent)
        }
        return out
    }

    static func q(_ s: String) -> String { (try? JSONValue.encodeString(.string(s), pretty: false)) ?? "\"\(s)\"" }
    static func js(_ v: JSONValue) -> String { (try? JSONValue.encodeString(v, pretty: false)) ?? "null" }

    /// True when the step has only these settings (plus its action and note), so a short form loses nothing.
    static func only(_ step: Step, _ keys: Set<String>) -> Bool {
        Set(step.json.keys).subtracting(["action", "note"]).isSubset(of: keys)
    }

    static func generic(_ step: Step) -> String {
        var params = step.json
        params["action"] = nil; params["note"] = nil; params["disabled"] = nil
        return "await action(\(q(step.action)), \(js(.object(params))));"
    }

    static func line(_ step: Step, app commandApp: String?, indent: String) -> [String] {
        let s = { (k: String) in step[k]?.stringValue }
        let stepApp = s("app") ?? commandApp
        let one = { (text: String) in [indent + text] }
        switch step.action {
        case "keys.press" where only(step, ["key", "app"]) && s("key") != nil:
            if let a = s("app") { return one("await app(\(q(a))).press(\(q(s("key")!)));") }
            return one("await keys.press(\(q(s("key")!)));")
        case "keys.type" where only(step, ["text", "app"]) && s("text") != nil:
            if let a = s("app") { return one("await app(\(q(a))).type(\(q(s("text")!)));") }
            return one("await keys.type(\(q(s("text")!)));")
        case "wait.time" where only(step, ["ms"]) && step["ms"]?.intValue != nil:
            return one("await wait(\(step["ms"]!.intValue!));")
        case "menu.click" where only(step, ["app", "path"]) && stepApp != nil:
            guard let path = step["path"]?.arrayValue?.compactMap(\.stringValue), !path.isEmpty else { break }
            return one("await app(\(q(stepApp!))).menu(\(path.map(q).joined(separator: ", "))).click();")
        case "ui.click" where only(step, ["app", "target"]) && stepApp != nil:
            guard let t = step.target else { break }
            return one(InspectorSnippet.script(t, app: stepApp))
        case "app.activate" where only(step, ["app"]) && stepApp != nil:
            return one("await app(\(q(stepApp!))).activate();")
        case "system.notify" where only(step, ["message", "title"]) && s("message") != nil:
            return one(s("title").map { "await notify(\(q(s("message")!)), \(q($0)));" } ?? "await notify(\(q(s("message")!)));")
        case "system.log" where only(step, ["message"]) && s("message") != nil:
            return one("log(\(q(s("message")!)));")
        case "system.openURL" where only(step, ["url"]) && s("url") != nil:
            return one("await openURL(\(q(s("url")!)));")
        case "flow.runCommand" where only(step, ["command", "inputs"]) && s("command") != nil:
            return one(step["inputs"].map { "await run(\(q(s("command")!)), \(js($0)));" } ?? "await run(\(q(s("command")!)));")
        case "state.set" where only(step, ["key", "value"]) && s("key") != nil:
            return one("await state.set(\(q(s("key")!)), \(js(step["value"] ?? true)));")
        case "deck.show" where only(step, ["deck", "device"]) && s("deck") != nil:
            return one(s("device").map { "await showDeck(\(q(s("deck")!)), \(q($0)));" } ?? "await showDeck(\(q(s("deck")!)));")
        case "system.setVariable" where only(step, ["name", "value"]) && s("name") != nil:
            return one("vars.set(\(q(s("name")!)), \(js(step["value"] ?? .null)));")
        case "flow.stop" where only(step, []):
            return one("return;")
        case "flow.try" where only(step, ["steps", "catch"]):
            return [indent + "try {"] + body(step.nested("steps"), app: commandApp, indent: indent + "  ")
                + [indent + "} catch (e) {", indent + "  vars.set(\"error\", e.message); // for {{error}} below"] + body(step.nested("catch"), app: commandApp, indent: indent + "  ") + [indent + "}"]
        case "flow.repeat" where only(step, ["times", "steps"]) && step["times"]?.intValue != nil:
            return [indent + "for (let i = 0; i < \(step["times"]!.intValue!); i++) {"]
                + body(step.nested("steps"), app: commandApp, indent: indent + "  ") + [indent + "}"]
        default: break
        }
        return one(generic(step))
    }
}
