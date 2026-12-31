import Foundation

/// The color a symbol's tile gets, on screen, on Stream Deck keys and on phones, so a command is found by its color
/// before its name is read. Colors follow what studios expect: record is red, play is green, solo is yellow.
public enum SymbolHue: String, CaseIterable, Sendable {
    case red, orange, amber, green, teal, blue, purple, pink, slate

    /// The tile's gradient, top and bottom. White symbols read on every one of them.
    public var top: String {
        switch self {
        case .red: return "#FF6B6B"
        case .orange: return "#FF914D"
        case .amber: return "#F5B32E"
        case .green: return "#4CC764"
        case .teal: return "#2FC4B2"
        case .blue: return "#4FA5FF"
        case .purple: return "#AC82FF"
        case .pink: return "#FF7AB0"
        case .slate: return "#8497A8"
        }
    }

    public var bottom: String {
        switch self {
        case .red: return "#CF2438"
        case .orange: return "#D9480F"
        case .amber: return "#C97700"
        case .green: return "#188038"
        case .teal: return "#0A7F78"
        case .blue: return "#1560CC"
        case .purple: return "#6638D6"
        case .pink: return "#C92574"
        case .slate: return "#4D5E6E"
        }
    }

    /// The hue for an SF Symbol, with or without the `sf:` that deck icons carry.
    public static func of(_ symbol: String) -> SymbolHue {
        let name = symbol.hasPrefix("sf:") ? String(symbol.dropFirst(3)) : symbol
        if let exact = exact[name] { return exact }
        // "speaker.wave.2.fill": try "speaker.wave.2", "speaker.wave", then "speaker".
        var parts = name.split(separator: ".")
        while !parts.isEmpty {
            if let hue = families[parts.joined(separator: ".")] { return hue }
            parts.removeLast()
        }
        return .slate
    }

    private static let exact: [String: SymbolHue] = [
        "s.circle": .amber, "m.circle": .orange, "r.circle": .red, "xmark.circle": .pink,
        "square.and.arrow.down": .blue, "square.and.arrow.down.on.square": .blue, "square.and.arrow.up": .amber,
        "square.and.pencil": .pink, "arrow.down.doc": .blue, "waveform.badge.minus": .pink,
        "arrow.triangle.branch": .pink, "clock.arrow.circlepath": .orange, "arrow.triangle.2.circlepath": .teal,
    ]

    private static let families: [String: SymbolHue] = [
        // Recording and stopping.
        "record": .red, "stop": .red, "trash": .red, "power": .orange, "xmark": .pink, "mic": .red, "exclamationmark": .red,
        // Transport.
        "play": .green, "playpause": .green, "pause": .green, "forward": .green, "backward": .green, "checkmark": .green,
        // Time and silence.
        "timer": .orange, "clock": .orange, "speaker.slash": .orange, "hand": .orange, "graduationcap": .orange,
        // Marks.
        "flag": .amber, "star": .amber, "bolt": .amber, "bell": .amber, "folder": .amber, "lock": .amber, "lightbulb": .amber, "pin": .amber,
        // Cutting and drawing.
        "scissors": .pink, "crop": .pink, "bandage": .pink, "pencil": .pink, "line": .pink, "point": .pink, "mouth": .pink,
        "textformat": .pink, "character": .pink,
        // Moving, repeating, sending.
        "arrow": .teal, "repeat": .teal, "shuffle": .teal, "link": .teal, "dot": .teal, "scope": .teal, "ear": .teal, "computermouse": .teal,
        "rectangle.2": .teal, "wind": .teal, "switch": .teal, "metronome": .teal,
        // Levels, listening, windows, looking.
        "slider": .blue, "speaker": .blue, "headphones": .blue, "doc": .blue, "keyboard": .blue, "macwindow": .blue, "cursorarrow": .blue,
        "snowflake": .blue, "magnifyingglass": .blue, "plus.magnifyingglass": .blue, "minus.magnifyingglass": .blue, "info": .blue,
        "viewfinder": .blue, "eye": .blue, "questionmark": .blue, "chart": .blue, "text": .blue, "app": .blue, "person": .blue,
        // Sound, music and layers.
        "waveform": .purple, "music": .purple, "pianokeys": .purple, "tuningfork": .purple, "wand": .purple, "paintpalette": .purple,
        "square.stack": .purple, "square.on": .purple, "plus.square": .purple, "rectangle": .purple, "squareshape": .purple,
        "curlybraces": .purple, "filemenu": .purple,
    ]
}
