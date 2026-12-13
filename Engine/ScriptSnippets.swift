import Foundation

/// Lines the script editor's Insert menu adds, filled in with the command's app.
public enum ScriptSnippets {
    public struct Snippet: Hashable, Sendable {
        public var title: String
        public var code: String
    }

    public static func all(app: String?) -> [Snippet] {
        let a = (try? JSONValue.encodeString(.string(app ?? "com.avid.ProTools"), pretty: false)) ?? "\"com.avid.ProTools\""
        return [
            Snippet(title: "Click a menu item", code: "await app(\(a)).menu(\"Track\", \"New...\").click();"),
            Snippet(title: "Click a button in a window", code: "await app(\(a)).window(\"Edit: *\").button(\"Solo\").click();"),
            Snippet(title: "Wait for a window", code: "await app(\(a)).window(\"New Tracks\").wait({ timeoutMs: 3000 });"),
            Snippet(title: "Set a pop-up", code: "await app(\(a)).window(\"New Tracks\").popUp(\"Track Format\").set(\"Mono\");"),
            Snippet(title: "Press keys", code: "await keys.press(\"cmd+s\");"),
            Snippet(title: "Type text", code: "await keys.type(input.trackName);"),
            Snippet(title: "Wait", code: "await wait(500);"),
            Snippet(title: "Ask for text", code: "const answer = await prompt(\"Track name\");"),
            Snippet(title: "Ask yes or no", code: "if (!confirm(\"Carry on?\")) return;"),
            Snippet(title: "Run another command", code: "await run(\"command-id\");"),
            Snippet(title: "Show a deck", code: "await showDeck(\"Mixing\");"),
            Snippet(title: "Catch a failed step", code: "try {\n  await app(\(a)).button(\"OK\").click();\n} catch (e) {\n  log.warn(e.message);\n}"),
            Snippet(title: "Write to the run log", code: "log(\"Done\");"),
        ]
    }

    /// Adds a line at the end of a script, on its own line.
    public static func append(_ code: String, to source: String) -> String {
        if source.isEmpty { return code + "\n" }
        return source + (source.hasSuffix("\n") ? "" : "\n") + code + "\n"
    }
}
