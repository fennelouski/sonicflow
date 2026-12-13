import Foundation
import Engine

/// The script API's type definitions, shipped with the app, and the editor's completions made from them.
public enum ScriptTypes {
    public static let definitions: String = {
        guard let url = Bundle.module.url(forResource: "automation", withExtension: "d.ts", subdirectory: "types")
                ?? Bundle.module.url(forResource: "types/automation", withExtension: "d.ts") else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }()

    public static let completions = ScriptCompletionIndex(definitions: definitions)
}
