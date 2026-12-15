import Foundation

/// The Get started checklist on the Help screen after setup. Each item ticks itself from what you've done,
/// so there's nothing to tick by hand and nothing to fall out of date.
public enum GetStarted {
    public struct Facts: Equatable, Sendable {
        public var ranCommand = false
        public var checkedDAW = false
        public var madeCommand = false
        public var hasShortcut = false
        public var hasDevice = false
        public var madeSurface = false
        public init(ranCommand: Bool = false, checkedDAW: Bool = false, madeCommand: Bool = false, hasShortcut: Bool = false,
                    hasDevice: Bool = false, madeSurface: Bool = false) {
            self.ranCommand = ranCommand; self.checkedDAW = checkedDAW; self.madeCommand = madeCommand
            self.hasShortcut = hasShortcut; self.hasDevice = hasDevice; self.madeSurface = madeSurface
        }
    }

    public struct Item: Equatable, Identifiable, Sendable {
        public var id: String
        public var title: String
        public var detail: String
        public var done: Bool
    }

    public static func items(_ f: Facts) -> [Item] {
        [Item(id: "run", title: "Run a command", detail: "Open the palette, or press a key on a deck. The run log shows each step.", done: f.ranCommand),
         Item(id: "daw", title: "Check your DAW", detail: "Check my DAW looks for every menu item its pack uses, without clicking anything.", done: f.checkedDAW),
         Item(id: "device", title: "Connect a Stream Deck or a phone", detail: "Plug in a Stream Deck, or pair a phone or tablet on the same Wi-Fi.", done: f.hasDevice),
         Item(id: "command", title: "Make your own command", detail: "Record or build a macro in the Library, or copy a pack's command and change it.", done: f.madeCommand),
         Item(id: "shortcut", title: "Give a command a shortcut", detail: "A key, a MIDI note or a Stream Deck key, under Triggers.", done: f.hasShortcut),
         Item(id: "surface", title: "Design a phone surface", detail: "Buttons, faders and labels where you want them, under Surfaces.", done: f.madeSurface)]
    }

    /// The deck to show on a new device for a DAW: one the size of the device, if one is given, else the one
    /// its pack shows when the app comes forward, else its biggest top-level deck. Among decks of the right size,
    /// the app's own deck wins, then the one sharing the most commands with it (Logic's Transport and markers
    /// rather than Comping), then the name.
    /// A designed phone surface for the app, if a pack or the user made one: setup offers it on phones in place of
    /// a deck, since it was laid out for a phone. Phone layouts first, then ones without presets or lists (a layout
    /// that acts on a chosen insert, or whose lists are empty until a Refresh runs, is for one job, not a first look),
    /// then by name.
    public static func surface(forApp app: String, in surfaces: [Surface]) -> Surface? {
        func rank(_ s: Surface) -> (Int, Int, String) {
            let oneJob = !s.presets.isEmpty || s.items.contains { $0.kind == .list }
            return (s.device == .phone ? 0 : 1, oneJob ? 1 : 0, s.name)
        }
        return surfaces.filter { $0.app == app && !$0.items.isEmpty }.min { rank($0) < rank($1) }
    }

    public static func deck(forApp app: String, in decks: [Deck], fitting size: (rows: Int, columns: Int)? = nil) -> Deck? {
        let top = decks.filter { $0.app == app && $0.parentID == nil }
        let main = top.first { $0.isAppDefault == true }
        let mainCommands = Set(main?.buttons.compactMap(\.commandID) ?? [])
        let shared = { (d: Deck) in d.buttons.compactMap(\.commandID).filter(mainCommands.contains).count }
        // A deck the device's size, if it's like the main deck: not a list deck, empty until a Refresh runs, and,
        // when the main deck runs commands, one that runs some of the same ones.
        let alike = { (d: Deck) in d.list == nil && (mainCommands.isEmpty || shared(d) > 0) }
        if let size, let exact = top.filter({ $0.rows == size.rows && $0.columns == size.columns && ($0.isAppDefault == true || alike($0)) })
            .sorted(by: { ($0.isAppDefault == true ? 0 : 1, -shared($0), $0.name) < ($1.isAppDefault == true ? 0 : 1, -shared($1), $1.name) }).first {
            return exact
        }
        return main
            ?? top.max { ($0.rows * $0.columns, $1.name) < ($1.rows * $1.columns, $0.name) }
    }
}
