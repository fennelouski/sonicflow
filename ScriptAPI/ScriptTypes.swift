import Foundation
import Engine

/// The script API's type definitions, shipped with the app, and the editor's completions made from them.
public enum ScriptTypes {
    /// The copy inside the Mac app first: see ThemeResources in Themes for why `Bundle.module` alone isn't enough there.
    private static var bundle: Bundle {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("SonicFlow_ScriptAPI.bundle"), let b = Bundle(url: url) { return b }
        return .module
    }

    public static let definitions: String = {
        guard let url = bundle.url(forResource: "automation", withExtension: "d.ts", subdirectory: "types")
                ?? bundle.url(forResource: "types/automation", withExtension: "d.ts") else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }()

    public static let completions = ScriptCompletionIndex(definitions: definitions)
}
