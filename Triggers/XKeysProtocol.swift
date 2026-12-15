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
