import SwiftUI
import Engine

/// The SF Symbol for each kind of step, so a macro reads at a glance.
enum StepGlyph {
    static func symbol(_ action: String) -> String {
        switch action {
        case "ui.click", "ui.doubleClick", "ui.rightClick": return "cursorarrow.click"
        case "ui.setValue", "ui.select", "keys.type": return "character.cursor.ibeam"
        case "flow.repeat", "flow.forEach": return "repeat"
        case "flow.stop": return "stop"
        case "flow.runCommand": return "arrow.turn.down.right"
        case "deck.show": return "square.grid.3x3"
        case "system.log": return "text.alignleft"
        case "system.notify": return "bell"
        default: break
        }
        switch action.split(separator: ".").first.map(String.init) ?? "" {
        case "menu": return "filemenu.and.selection"
        case "wait": return "clock"
        case "keys": return "keyboard"
        case "mouse": return "computermouse"
        case "ui": return "eye"
        case "app": return "app"
        case "window": return "macwindow"
        case "flow": return "arrow.triangle.branch"
        case "input": return "questionmark.bubble"
        case "files": return "folder"
        case "midi": return "pianokeys"
        case "osc": return "dot.radiowaves.left.and.right"
        case "image": return "viewfinder"
        case "protools", "ptsl": return "waveform"
        case "text": return "textformat"
        case "state": return "switch.2"
        default: return "gearshape"
        }
    }

    /// The step in words. Menu paths read as they do on screen, "File › Bounce Mix…".
    static func title(_ step: Step) -> String {
        if step.action == "menu.click", step.appVersions == nil,
           let path = step["path"]?.arrayValue?.compactMap(\.stringValue), !path.isEmpty {
            return path.joined(separator: " › ").replacingOccurrences(of: "...", with: "…")
        }
        return StepDescriber.describe(step)
    }
}

extension AppModel {
    /// Each command's icon, taken from the first deck key that runs it. Commands have no icon of their own.
    var commandSymbols: [String: String] {
        _ = libraryVersion
        var out: [String: String] = [:]
        for deck in library.sortedDecks {
            for b in deck.buttons {
                guard let icon = b.icon, icon.hasPrefix("sf:"), let ref = b.commandID else { continue }
                let id = CommandRef(ref).commandID
                if out[id] == nil { out[id] = String(icon.dropFirst(3)) }
            }
        }
        return out
    }

    /// The icon to show for a command: its deck key's, or one for a script or a macro.
    static func symbol(for c: Command, in symbols: [String: String]) -> String {
        symbols[CommandRef(c.id).commandID] ?? (c.kind.isScript ? "curlybraces" : "list.bullet")
    }
}
