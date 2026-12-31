import Foundation

// MARK: Wire format

/// What a phone or tablet sees: decks with live button state, what's running and the room.
public struct SurfaceSnapshot: Codable, Hashable, Sendable {
    public struct Button: Codable, Hashable, Sendable {
        public var position: Int
        public var label: String
        public var color: String?
        public var textColor: String?
        public var icon: String?
        public var opensDeck: String?
        public var active: Bool
        /// The command failed in the last few seconds. Phones outline the key in red, like the Stream Deck.
        public var failed: Bool?
        /// The key's command is running now, told by its command ID, so two keys with the same label don't both light.
        public var running: Bool?
        public init(position: Int, label: String, color: String? = nil, textColor: String? = nil, icon: String? = nil, opensDeck: String? = nil,
                    active: Bool = false, failed: Bool? = nil, running: Bool? = nil) {
            self.position = position; self.label = label; self.color = color; self.textColor = textColor; self.icon = icon; self.opensDeck = opensDeck
            self.active = active; self.failed = failed; self.running = running
        }
    }
    public struct DeckView: Codable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var rows: Int
        public var columns: Int
        public var parentID: String?
        public var buttons: [Button]
        /// The app the deck is for, by bundle ID, and its name, such as "Pro Tools". Nil for decks for any app.
        public var app: String?
        public var appName: String?
        public init(id: String, name: String, rows: Int, columns: Int, parentID: String? = nil, buttons: [Button], app: String? = nil, appName: String? = nil) {
            self.id = id; self.name = name; self.rows = rows; self.columns = columns; self.parentID = parentID; self.buttons = buttons
            self.app = app; self.appName = appName
        }
    }
    public struct Running: Codable, Hashable, Sendable {
        public var runID: String
        public var name: String
        public var detail: String
        public init(runID: String, name: String, detail: String) { self.runID = runID; self.name = name; self.detail = detail }
    }
    public struct Channel: Codable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var volumeDB: Double
        public var muted: Bool
        public var soloed: Bool
        public init(id: String, name: String, volumeDB: Double, muted: Bool = false, soloed: Bool = false) {
            self.id = id; self.name = name; self.volumeDB = volumeDB; self.muted = muted; self.soloed = soloed
        }
    }

    /// One item of a free-layout surface. `kind` is button, fader, label or group.
    public struct LayoutItem: Codable, Hashable, Sendable {
        public var id: String
        public var kind: String
        public var x: Int
        public var y: Int
        public var width: Int
        public var height: Int
        public var label: String
        public var color: String?
        public var textColor: String?
        public var icon: String?
        public var active: Bool?
        public var failed: Bool?
        /// The button's command is running now.
        public var running: Bool?
        /// Faders: 0 to 1.
        public var value: Double?
        /// Buttons that show a deck or surface on the phone instead of running a command.
        public var opens: String?
        /// Faders: how the value reads (percent, midi, decibels or pan). Percent when left out.
        public var format: String?
        /// Faders that spring back to the middle and send how far they moved.
        public var relative: Bool?
        /// Faders: "drag" moves the fader by how far the finger moves, so a touch never makes it jump.
        public var touch: String?
        /// Faders with a command to run when the finger lifts: the phone then says when it does.
        public var release: Bool?
        /// Text fields: the keyboard to show, "text", "number" or "timecode".
        public var keyboard: String?
        /// XY pads: the point's height, 0 at the bottom to 1 at the top. `value` is across.
        public var valueY: Double?
        /// Lists: the rows, in order, and which is selected. A tap sends the row's place in this list.
        public var rows: [ListRow]?
        public struct ListRow: Codable, Hashable, Sendable {
            public var title: String
            public var selected: Bool?
            public init(title: String, selected: Bool? = nil) { self.title = title; self.selected = selected }
        }
        public init(id: String, kind: String, x: Int, y: Int, width: Int, height: Int, label: String, color: String? = nil, textColor: String? = nil,
                    icon: String? = nil, active: Bool? = nil, failed: Bool? = nil, value: Double? = nil) {
            self.id = id; self.kind = kind; self.x = x; self.y = y; self.width = width; self.height = height; self.label = label
            self.color = color; self.textColor = textColor; self.icon = icon; self.active = active; self.failed = failed; self.value = value
        }
    }
    /// A surface laid out in the designer, drawn at `width` × `height` points and scaled to fit.
    public struct SurfaceView: Codable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var width: Int
        public var height: Int
        public var items: [LayoutItem]
        /// The surface's preset names, in order, and the one chosen. Nil when it has none.
        public var presets: [String]?
        public var preset: String?
        public init(id: String, name: String, width: Int, height: Int, items: [LayoutItem], presets: [String]? = nil, preset: String? = nil) {
            self.id = id; self.name = name; self.width = width; self.height = height; self.items = items
            self.presets = presets; self.preset = preset
        }
    }

    public var macName: String
    public var room: String?
    public var appName: String
    public var decks: [DeckView]
    /// The deck that matches the frontmost app, when context switching is on.
    public var activeDeckID: String?
    public var running: [Running]
    public var transport: Bool
    /// Empty until a native DAW hook provides mixer state (V2). The surface explains this.
    public var mixer: [Channel]
    public var theme: [String: String]
    /// Pictures for keys' icons, by icon name: `data:` URLs of SF Symbols drawn on the Mac and of image
    /// files in the library. Phones can't draw SF Symbols or read the Mac's files themselves.
    public var icons: [String: String]?
    /// The tile behind each SF Symbol on a key without a color of its own: a gradient's top and bottom color.
    public var iconTiles: [String: [String]]?
    /// Surfaces made in the designer. Phones show each as a tab beside the decks.
    public var surfaces: [SurfaceView]?
    /// The app being worked in: the last one in front that has decks, by bundle ID. Phones show its decks, and decks
    /// for any app, as tabs, and the rest under More decks. Nil shows every deck as a tab.
    public var workingApp: String?

    public init(macName: String, room: String? = nil, appName: String = "SonicFlow", decks: [DeckView] = [], activeDeckID: String? = nil,
                running: [Running] = [], transport: Bool = true, mixer: [Channel] = [], theme: [String: String] = [:], icons: [String: String]? = nil,
                iconTiles: [String: [String]]? = nil, surfaces: [SurfaceView]? = nil, workingApp: String? = nil) {
        self.macName = macName; self.room = room; self.appName = appName; self.decks = decks; self.activeDeckID = activeDeckID
        self.running = running; self.transport = transport; self.mixer = mixer; self.theme = theme; self.icons = icons; self.iconTiles = iconTiles
        self.surfaces = surfaces; self.workingApp = workingApp
    }
}
