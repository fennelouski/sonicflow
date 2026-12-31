import Foundation

/// SF Symbol names that SonicFlow knows draw on macOS 14: every symbol the starter packs use, and common ones.
/// Lint checks `sf:` icons in packs against this list to catch misspellings, which would otherwise show as a blank key
/// only on a Mac. A name missing here may still exist; check it in Apple's SF Symbols app and add it.
public enum SFSymbols {
    public static let known: Set<String> = [
    // iZotope RX starter 1.1.
    "waveform.badge.minus", "person.wave.2", "mouth", "wind", "textformat.size.smaller", "arrow.up.and.down",
    "chart.line.downtrend.xyaxis", "graduationcap",
    // Ableton Live starter 1.2.
    "arrow.uturn.backward.circle", "sidebar.left", "arrow.uturn.left", "rectangle.bottomhalf.filled", "info.circle", "snowflake",
    "rectangle.badge.plus", "xmark.circle", "pianokeys.inverse",
    "1.square", "10.square", "2.square", "3.square", "4.square", "5.square", "6.square", "7.square", "8.square", "9.square",
    "arrow.down.doc", "arrow.down.right.and.arrow.up.left", "arrow.left.and.right", "arrow.triangle.branch", "arrow.turn.down.right",
    "arrow.up.left.and.arrow.down.right", "arrow.clockwise", "arrow.uturn.backward", "arrow.uturn.forward", "backward.end.fill", "bandage", "bell", "bolt",
    "character.cursor.ibeam", "checkmark", "chevron.left", "chevron.right", "crop", "cursorarrow.rays", "doc.on.doc", "eye", "eye.slash",
    "flag", "folder", "folder.fill", "forward.end.fill", "gearshape", "grid", "hand.point.up.left", "hand.raised", "headphones",
    "line.diagonal", "link", "pin", "cursorarrow", "list.bullet", "lock", "lock.open", "magnifyingglass", "metronome", "mic", "mic.fill", "minus", "music.note",
    "music.note.list", "paintpalette", "pause", "pause.fill", "pencil", "pianokeys", "play", "play.fill", "playpause", "plus",
    "plus.square.on.square", "record.circle", "record.circle.fill", "rectangle.2.swap", "rectangle.compress.vertical", "repeat",
    "s.circle", "scissors", "scope", "shuffle", "slider.horizontal.3", "slider.vertical.3", "speaker.slash", "speaker.slash.fill",
    "speaker.wave.2.fill", "speaker.wave.3", "square.and.arrow.down", "square.and.arrow.down.on.square", "square.and.arrow.up",
    "square.and.pencil", "square.on.square", "square.stack", "square.stack.3d.up", "squareshape.split.2x2", "star", "star.fill", "stop",
    "stop.fill", "timer", "trash", "tuningfork", "wand.and.stars", "waveform", "waveform.circle", "waveform.path", "xmark",
    // Logic Pro starter 1.2.
    "backward.fill", "forward.fill", "arrow.left.to.line", "arrow.right.to.line", "clock.arrow.circlepath", "hand.draw", "chevron.up", "chevron.down", "square.stack.3d.down.right", "arrow.up", "arrow.down", "waveform.badge.plus", "rectangle.split.3x1", "arrow.left.arrow.right", "point.topleft.down.curvedto.point.bottomright.up", "pencil.and.outline", "rectangle.3.group", "doc.on.clipboard", "speaker.wave.2", "ear", "macwindow.on.rectangle", "power",
    // All commands decks: icons of commands that weren't on a deck before.
    "plus.magnifyingglass", "minus.magnifyingglass", "keyboard"
    ]

    /// The icon picker's symbols, by group. Every one is in `known`.
    public static let groups: [(name: String, symbols: [String])] = [
        ("Transport", ["play.fill", "pause.fill", "stop.fill", "record.circle", "playpause", "backward.end.fill", "forward.end.fill",
                       "backward.fill", "forward.fill", "repeat", "metronome", "timer"]),
        ("Editing", ["scissors", "crop", "pencil", "doc.on.doc", "square.on.square", "arrow.uturn.backward", "arrow.uturn.forward",
                     "trash", "wand.and.stars", "bandage", "magnifyingglass", "arrow.left.and.right"]),
        ("Tracks and mixing", ["mic", "mic.fill", "headphones", "waveform", "music.note", "pianokeys", "speaker.wave.2.fill",
                               "speaker.slash", "slider.horizontal.3", "slider.vertical.3", "s.circle", "ear"]),
        ("Session", ["square.and.arrow.down", "square.and.arrow.up", "folder", "folder.fill", "flag", "bell", "lock", "lock.open",
                     "eye", "eye.slash", "gearshape", "power"]),
        ("Navigation", ["chevron.left", "chevron.right", "chevron.up", "chevron.down", "arrow.up", "arrow.down", "list.bullet",
                        "grid", "sidebar.left", "link", "star.fill", "bolt"]),
        ("Numbers", ["1.square", "2.square", "3.square", "4.square", "5.square", "6.square", "7.square", "8.square", "9.square", "10.square"]),
    ]

    /// Emoji the icon picker offers. Any emoji works; these are a start.
    public static let emoji = ["🎤", "🎧", "🎹", "🎸", "🥁", "🎻", "🎺", "🎷", "🔊", "🔇", "🎚️", "🎛️", "⏺️", "▶️", "⏸️", "⏹️",
                               "✂️", "📁", "💾", "⭐️", "🔥", "✅", "❌", "⚠️", "🔒", "🔁", "🎬", "📝"]

    /// The symbol to draw for a name. The metronome looks like a warning sign when it's small, so a row of beats stands in for it.
    public static func drawn(_ name: String) -> String { name == "metronome" ? "music.quarternote.3" : name }

    /// The closest known name, for "did you mean".
    public static func suggestion(for name: String) -> String? {
        known.map { ($0, ScriptCheck.distance(name, $0)) }.filter { $0.1 <= max(2, name.count / 4) }.min { $0.1 < $1.1 }?.0
    }
}
