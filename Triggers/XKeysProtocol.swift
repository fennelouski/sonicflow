import Foundation
import Engine

/// P.I. Engineering's X-keys keypads and foot pedal, from their SDK's data report pages
/// (PI-Engineering-SDK/Documentation/pages/*Data Report.htm). Written from the documentation; not yet tried on hardware.
public struct XKeysModel: Hashable, Sendable {
    public static let vendorID = 0x05F3
    /// The data interface: Consumer usage page, usage 1. The same device also shows keyboard and mouse interfaces.
    public static let usagePage = 0x0C, usage = 0x01

    public let name: String
    public let columns: Int
    public let rows: Int
    /// The foot pedal reports three pedals in one byte instead of columns of keys.
    public let isPedal: Bool
    /// PIDs #1 and #3 send key reports. #2 and #4 are Hardware Mode, where the keypad types its stored macros itself.
    public let dataPIDs: [Int]
    public let hardwareModePIDs: [Int]
    /// Added to a key's index to light its second backlight colour (bank 2), or nil without one.
    public let bank2Offset: Int?

    public static let all: [XKeysModel] = [
        XKeysModel(name: "X-keys XK-24", columns: 4, rows: 6, isPedal: false, dataPIDs: [0x0403, 0x0405], hardwareModePIDs: [0x0404, 0x04E1], bank2Offset: 32),
        XKeysModel(name: "X-keys XK-80", columns: 10, rows: 8, isPedal: false, dataPIDs: [0x0441, 0x0443], hardwareModePIDs: [0x0442, 0x04E2], bank2Offset: 80),
        XKeysModel(name: "X-keys XK-60", columns: 10, rows: 8, isPedal: false, dataPIDs: [0x0461, 0x0463], hardwareModePIDs: [0x0462, 0x04E6], bank2Offset: 80),
        XKeysModel(name: "X-keys foot pedal", columns: 1, rows: 3, isPedal: true, dataPIDs: [0x0438, 0x043A], hardwareModePIDs: [0x0439, 0x04E8], bank2Offset: nil),
    ]

    /// The model for a product ID, and whether that ID is a Hardware Mode one that sends no key reports.
    public static func model(productID: Int) -> (model: XKeysModel, hardwareMode: Bool)? {
        for m in all {
            if m.dataPIDs.contains(productID) { return (m, false) }
            if m.hardwareModePIDs.contains(productID) { return (m, true) }
        }
        return nil
    }

    public static func model(named name: String) -> XKeysModel? { all.first { $0.name == name } }

    /// Every key's index, in the order the keypad numbers them: down each column, column by column.
    public var keyIndexes: [Int] {
        isPedal ? [0, 1, 2] : (0..<columns).flatMap { c in (0..<rows).map { c * 8 + $0 } }
    }

    /// A key as people see it: "Column 2, row 3", or a pedal by side.
    public func keyName(_ index: Int) -> String {
        KeypadInput.keyName(index, pedal: isPedal)
    }

    /// The keys held down in an input report, or nil for a report that isn't key data (such as a descriptor reply).
    /// The report is the whole state, so presses and releases come from comparing with the last one (`XKeysKeyTracker`).
    /// macOS may leave out the leading report ID byte: both 32- and 33-byte reports are read.
    public func pressedKeys(_ report: [UInt8]) -> Set<Int>? {
        let r = report.count >= 33 ? Array(report.dropFirst()) : report
        // r[0] is the unit ID, r[1] the program switch (0 or 1, or 2 or 3 after Generate Data), then the key bytes.
        guard r.count >= 2 + columns, r[1] <= 3 else { return nil }
        var keys = Set<Int>()
        if isPedal {
            for (i, bit) in [UInt8(0x02), 0x04, 0x08].enumerated() where r[2] & bit != 0 { keys.insert(i) }
            return keys
        }
        for c in 0..<columns {
            let b = r[2 + c]
            for row in 0..<rows where b & (1 << row) != 0 { keys.insert(c * 8 + row) }
        }
        return keys
    }

    public enum Light: UInt8, Sendable { case off = 0, on = 1, flash = 2 }

    /// An output report of 36 bytes, the first the report ID.
    static func report(_ bytes: [UInt8]) -> [UInt8] { bytes + Array(repeating: 0, count: max(0, 36 - bytes.count)) }

    /// Asks the keypad to send its current state, such as right after it connects.
    public static let generateDataReport = report([0, 177])

    /// Lights a key's backlight, in its first colour or, with `secondColor`, its second.
    public func backlightReport(key: Int, _ light: Light, secondColor: Bool = false) -> [UInt8]? {
        guard !isPedal, keyIndexes.contains(key) else { return nil }
        let index = key + (secondColor ? (bank2Offset ?? 0) : 0)
        guard index <= 255 else { return nil }
        return Self.report([0, 181, UInt8(index), light.rawValue])
    }
}

/// Turns whole-state reports into presses and releases.
public struct XKeysKeyTracker: Sendable {
    public private(set) var down = Set<Int>()
    public init() {}

    /// Keys that went down and came up since the last report, each in key order.
    public mutating func update(_ now: Set<Int>) -> (pressed: [Int], released: [Int]) {
        defer { down = now }
        return (now.subtracting(down).sorted(), down.subtracting(now).sorted())
    }
}

/// What a keypad's backlights show. A key with a trigger lights in its first colour (blue on most X-keys);
/// while its command runs, the second colour (red) flashes instead; after it fails, the second colour stays on
/// until the next run. Keys with nothing on them are dark, so the lit keys show what the keypad does.
public struct XKeysLights: Equatable, Sendable {
    public struct KeyLight: Equatable, Sendable {
        public var first: XKeysModel.Light
        public var second: XKeysModel.Light
        public init(first: XKeysModel.Light, second: XKeysModel.Light) { self.first = first; self.second = second }
        public static let dark = KeyLight(first: .off, second: .off)
    }

    public let model: XKeysModel
    public private(set) var keys: [Int: KeyLight]

    /// Commands by key, for the triggers that fire on this keypad: those naming its model and those for any keypad.
    /// Turned-off triggers leave their keys dark.
    public static func bound(_ triggers: [Trigger], model: XKeysModel) -> [Int: String] {
        var out: [Int: String] = [:]
        for t in triggers where t.enabled {
            guard case .keypad(let k) = t.input, k.device == nil || k.device == model.name else { continue }
            // A trigger for this model wins over one for any keypad on the same key.
            if out[k.key] == nil || k.device != nil { out[k.key] = t.commandID }
        }
        return out
    }

    /// Commands whose deck keys a state rule lights now, such as Loop on while Loop Playback is ticked: the keypad
    /// lights them as the deck does. The light while a command runs is left to `running`, and the rows a list
    /// deck adds aren't keys of their own.
    public static func lit(_ decks: [Deck], state: [String: JSONValue]) -> Set<String> {
        var out: Set<String> = []
        for d in decks {
            for b in d.buttons {
                guard let id = b.commandID, !out.contains(id) else { continue }
                let rules = b.stateRules.filter { !($0.key.hasPrefix("command.") && $0.key.hasSuffix(".running")) }
                if rules.contains(where: { $0.matches(state) }) { out.insert(id) }
            }
        }
        return out
    }

    /// Blue for a key with a trigger; red flashing while its command runs, red after it fails, and both colours
    /// while a state rule lights its command's deck key.
    public init(model: XKeysModel, bound: [Int: String], running: Set<String> = [], failed: Set<String> = [], lit: Set<String> = []) {
        self.model = model
        var keys: [Int: KeyLight] = [:]
        for key in model.keyIndexes {
            guard let id = bound[key] else { keys[key] = .dark; continue }
            if running.contains(id) { keys[key] = KeyLight(first: .off, second: .flash) }
            else if failed.contains(id) { keys[key] = KeyLight(first: .off, second: .on) }
            else if lit.contains(id) { keys[key] = KeyLight(first: .on, second: .on) }
            else { keys[key] = KeyLight(first: .on, second: .off) }
        }
        self.keys = keys
    }

    /// The output reports that change the backlights from `old` to these, in key order: every key when there's no
    /// `old` (as when the keypad connects) or it was for another model, and only changed lights otherwise.
    /// A pedal has no lights, so it gets none.
    public func reports(from old: XKeysLights?) -> [[UInt8]] {
        guard !model.isPedal, model.bank2Offset != nil else { return [] }
        let before = old?.model == model ? old : nil
        var out: [[UInt8]] = []
        for key in model.keyIndexes {
            let now = keys[key] ?? .dark, was = before?.keys[key]
            if was?.first != now.first, let r = model.backlightReport(key: key, now.first) { out.append(r) }
            if was?.second != now.second, let r = model.backlightReport(key: key, now.second, secondColor: true) { out.append(r) }
        }
        return out
    }
}
