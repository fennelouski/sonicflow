import Foundation
import Engine

/// An input as it arrives from hardware or the keyboard.
public enum InputEvent: Hashable, Sendable {
    case key(KeyChord)
    case midi(kind: MIDIInput.Kind, channel: Int, number: Int, value: Int, source: String?)
    case osc(OSCMessage)
    case streamDeck(deckID: String, position: Int)
    case surface(deckID: String, position: Int)
    case app(kind: AppEventInput.Kind, bundleID: String, windowTitle: String?)
    /// A file that finished arriving: its full path.
    case file(path: String)
    /// A schedule came due. Schedules name their trigger, since two can share a time.
    case schedule(triggerID: String)
    /// This Mac woke, or a device connected or went away. Device events carry its kind and name.
    case system(kind: SystemEventInput.Kind, device: SystemEventInput.Device?, name: String?, serial: String? = nil)
    /// A key went down on a USB keypad: its model name and the key's index.
    case keypad(device: String, key: Int)
}

/// Where the user is right now. Triggers can be scoped to an app or a window title pattern.
public struct InputContext: Hashable, Sendable {
    public var bundleID: String?
    public var windowTitle: String?
    public init(bundleID: String? = nil, windowTitle: String? = nil) { self.bundleID = bundleID; self.windowTitle = windowTitle }
}

public enum TriggerResolver {
    /// The trigger to fire for an input. The most specific scope wins when two triggers share an input.
    public static func resolve(_ event: InputEvent, context: InputContext, triggers: [Trigger]) -> Trigger? {
        triggers
            .filter { $0.enabled && !$0.input.isEvent && matches($0.input, event) && $0.scope.matches(bundleID: context.bundleID, windowTitle: context.windowTitle) }
            .max { $0.scope.specificity < $1.scope.specificity }
    }

    /// Every event trigger an app, file or schedule event fires. Scope doesn't apply: the event says where.
    public static func resolveEvents(_ event: InputEvent, triggers: [Trigger]) -> [Trigger] {
        if case .schedule(let id) = event {
            return triggers.filter { $0.enabled && $0.id == id && { if case .schedule = $0.input { return true }; return false }($0) }
        }
        return triggers.filter { $0.enabled && $0.input.isEvent && matches($0.input, event) }
    }

    public static func isEvent(_ event: InputEvent) -> Bool {
        switch event { case .app, .file, .schedule, .system: return true; default: return false }
    }

    public static func matches(_ input: TriggerInput, _ event: InputEvent) -> Bool {
        switch (input, event) {
        case (.hotkey(let a), .key(let b)): return a == b
        case (.midi(let m), .midi(let kind, let ch, let num, let value, let source)):
            guard m.kind == kind && m.number == num && (m.channel == nil || m.channel == ch) && (m.source == nil || m.source == source) else { return false }
            switch m.effectiveMode {
            // A note-off or a CC back to zero is not a press, and only those are releases.
            case .press: return kind == .programChange || value != 0
            case .release: return kind != .programChange && value == 0
            case .value: return kind != .programChange
            case .relative: return kind == .cc && MIDIInput.decode(value, m.encoding ?? .twosComplement) != 0
            }
        case (.osc(let address), .osc(let msg)): return Wildcard.matches(address, msg.address)
        case (.streamDeck(let d, let p), .streamDeck(let d2, let p2)): return d == d2 && p == p2
        case (.surface(let d, let p), .surface(let d2, let p2)): return d == d2 && p == p2
        case (.appEvent(let a), .app(let kind, let b, let title)): return a.matches(kind: kind, bundleID: b, windowTitle: title)
        case (.fileAdded(let f), .file(let path)): return f.matches(path: path)
        case (.system(let e), .system(let kind, let device, let name, let serial)): return e.matches(kind: kind, device: device, name: name, serial: serial)
        case (.keypad(let k), .keypad(let device, let key)): return k.key == key && (k.device == nil || k.device == device)
        default: return false
        }
    }

    /// Converts a learned event into a trigger input, for learn mode.
    public static func input(from event: InputEvent) -> TriggerInput {
        switch event {
        case .key(let k): return .hotkey(k)
        case .midi(let kind, let ch, let num, _, let source): return .midi(MIDIInput(kind: kind, channel: ch, number: num, source: source))
        case .osc(let m): return .osc(address: m.address)
        case .streamDeck(let d, let p): return .streamDeck(deckID: d, position: p)
        case .surface(let d, let p): return .surface(deckID: d, position: p)
        case .app(let kind, let b, let title): return .appEvent(AppEventInput(kind: kind, bundleID: b, titlePattern: kind.isWindow ? title : nil))
        case .file(let path): return .fileAdded(FileArrivalInput(folder: URL(fileURLWithPath: path).deletingLastPathComponent().path))
        case .schedule: return .schedule(Schedule())
        case .system(let kind, let device, let name, _): return .system(SystemEventInput(kind: kind, device: device ?? .any, namePattern: name))
        case .keypad(let device, let key): return .keypad(KeypadInput(device: device, key: key))
        }
    }
}

/// A warning shown on the Triggers screen.
public struct TriggerConflict: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable { case duplicate(otherTriggerID: String), system(String), app(appName: String, menuItem: String) }
    public var id: String { triggerID + "\(kind)" }
    public var triggerID: String
    public var kind: Kind

    public var message: String {
        switch kind {
        case .duplicate: return "Another trigger uses the same input in the same place. Only one of them will run."
        case .system(let what): return "macOS uses this shortcut for \(what)."
        case .app(let app, let item): return "\(app) uses this shortcut for \(item). Your command will take it over in \(app)."
        }
    }
}

public enum ConflictChecker {
    /// What a SonicFlow-wide key (panic, palette, pause) takes from macOS or a DAW, one sentence each. Those keys
    /// are caught before any app sees them, so the DAW's own command stops working while SonicFlow runs.
    public static func globalKeyWarnings(_ key: String) -> [String] {
        guard let k = KeyChord(parsing: key) else { return [] }
        var out: [String] = []
        if let what = KnownShortcuts.system[k] { out.append("macOS uses this shortcut for \(what).") }
        for (bundle, table) in KnownShortcuts.apps.sorted(by: { $0.key < $1.key }) {
            if let item = table[k] {
                let app = AppNames.display(bundle)
                out.append("\(app) uses this shortcut for \(item). While SonicFlow runs, it won't reach \(app).")
            }
        }
        return out
    }

    public static func conflicts(in triggers: [Trigger]) -> [TriggerConflict] {
        var out: [TriggerConflict] = []
        let enabled = triggers.filter(\.enabled)
        for (i, a) in enabled.enumerated() {
            for b in enabled[(i + 1)...] where a.input == b.input && a.scope == b.scope {
                out.append(TriggerConflict(triggerID: a.id, kind: .duplicate(otherTriggerID: b.id)))
                out.append(TriggerConflict(triggerID: b.id, kind: .duplicate(otherTriggerID: a.id)))
            }
            guard case .hotkey(let k) = a.input else { continue }
            if let what = KnownShortcuts.system[k] { out.append(TriggerConflict(triggerID: a.id, kind: .system(what))) }
            for (bundle, table) in KnownShortcuts.apps {
                let applies: Bool
                switch a.scope {
                case .global: applies = true
                case .app(let b), .window(let b, _): applies = b == bundle
                }
                if applies, let item = table[k] {
                    out.append(TriggerConflict(triggerID: a.id, kind: .app(appName: AppNames.display(bundle), menuItem: item)))
                }
            }
        }
        return out
    }
}

/// Shortcuts the app warns about. Kept short and conservative: only well-known defaults.
public enum KnownShortcuts {
    static func k(_ s: String) -> KeyChord { KeyChord(parsing: s)! }

    public static let system: [KeyChord: String] = [
        k("cmd+space"): "Spotlight",
        k("cmd+tab"): "switching apps",
        k("cmd+q"): "Quit",
        k("cmd+w"): "Close Window",
        k("cmd+h"): "Hide",
        k("cmd+m"): "Minimize",
        k("cmd+`"): "cycling windows",
        k("cmd+opt+esc"): "Force Quit",
        k("cmd+shift+3"): "screenshots",
        k("cmd+shift+4"): "screenshots",
        k("cmd+shift+5"): "screenshots",
        k("ctrl+up"): "Mission Control",
        k("ctrl+down"): "App Exposé",
        k("ctrl+left"): "switching Spaces",
        k("ctrl+right"): "switching Spaces",
        k("cmd+ctrl+q"): "Lock Screen",
    ]

    public static let apps: [String: [KeyChord: String]] = [
        "com.avid.ProTools": [
            k("cmd+n"): "New Session",
            k("cmd+shift+n"): "New Track",
            k("cmd+s"): "Save",
            k("cmd+opt+b"): "Bounce Mix",
            k("cmd+="): "switching Mix and Edit windows",
        ],
        "com.apple.logic10": [
            k("cmd+b"): "Bounce",
            k("cmd+opt+n"): "New Tracks",
            k("cmd+s"): "Save",
            k("ctrl+opt+cmd+p"): "Toggle Autopunch Mode",
            k("ctrl+opt+cmd+z"): "Toggle Individual Track Zoom (before 12.3)",
            k("ctrl+opt+cmd+up"): "Individual Track Zoom Out (before 12.3)",
            k("ctrl+opt+cmd+down"): "Individual Track Zoom In (before 12.3)",
            k("ctrl+opt+cmd+delete"): "Reset Individual Track Zoom (before 12.3)",
        ],
        "com.ableton.live": [
            k("cmd+t"): "Insert Audio Track",
            k("cmd+shift+t"): "Insert MIDI Track",
            k("cmd+shift+r"): "Export Audio/Video",
            k("cmd+s"): "Save Live Set",
        ],
    ]
}

/// Parses MIDI 1.0 channel messages from raw bytes or Universal MIDI Packet words.
public enum MIDIParser {
    public static func event(status: UInt8, data1: UInt8, data2: UInt8, source: String?) -> InputEvent? {
        let channel = Int(status & 0x0F) + 1
        switch status & 0xF0 {
        case 0x90: return .midi(kind: .note, channel: channel, number: Int(data1), value: Int(data2), source: source)
        case 0x80: return .midi(kind: .note, channel: channel, number: Int(data1), value: 0, source: source)
        case 0xB0: return .midi(kind: .cc, channel: channel, number: Int(data1), value: Int(data2), source: source)
        case 0xC0: return .midi(kind: .programChange, channel: channel, number: Int(data1), value: 127, source: source)
        default: return nil
        }
    }

    /// A MIDI 1.0 channel voice message in a 32-bit UMP word (message type 0x2).
    public static func event(umpWord w: UInt32, source: String?) -> InputEvent? {
        guard w >> 28 == 0x2 else { return nil }
        return event(status: UInt8((w >> 16) & 0xFF), data1: UInt8((w >> 8) & 0x7F), data2: UInt8(w & 0x7F), source: source)
    }

    public static func umpWord(status: UInt8, data1: UInt8, data2: UInt8, group: UInt8 = 0) -> UInt32 {
        0x2 << 28 | UInt32(group & 0xF) << 24 | UInt32(status) << 16 | UInt32(data1 & 0x7F) << 8 | UInt32(data2 & 0x7F)
    }
}
