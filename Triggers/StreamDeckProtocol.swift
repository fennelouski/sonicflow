import Foundation

/// The Stream Deck USB HID protocol, talked to directly so Elgato's app doesn't need to run.
/// Covers the second-generation protocol used by Stream Deck MK.2, XL, Original v2 and +.
/// First-generation devices (original, Mini) are detected and read, and get images in a later release.
public struct StreamDeckModel: Hashable, Sendable {
    public static let vendorID = 0x0FD9

    public enum Generation: Sendable { case v1, v2 }

    public var name: String
    public var productID: Int
    public var rows: Int
    public var columns: Int
    public var imageSize: Int
    public var generation: Generation
    /// Images are rotated 180 degrees on MK.2 and XL.
    public var rotate180: Bool
    public var dials: Int
    /// False on the Pedal, which has three keys and no screens: no images, brightness or reset.
    public var hasDisplay: Bool = true

    public var keyCount: Int { rows * columns }

    public static let all: [StreamDeckModel] = [
        .init(name: "Stream Deck", productID: 0x0060, rows: 3, columns: 5, imageSize: 72, generation: .v1, rotate180: true, dials: 0),
        .init(name: "Stream Deck Mini", productID: 0x0063, rows: 2, columns: 3, imageSize: 80, generation: .v1, rotate180: false, dials: 0),
        .init(name: "Stream Deck Mini", productID: 0x0090, rows: 2, columns: 3, imageSize: 80, generation: .v1, rotate180: false, dials: 0),
        .init(name: "Stream Deck XL", productID: 0x006C, rows: 4, columns: 8, imageSize: 96, generation: .v2, rotate180: true, dials: 0),
        .init(name: "Stream Deck XL", productID: 0x008F, rows: 4, columns: 8, imageSize: 96, generation: .v2, rotate180: true, dials: 0),
        .init(name: "Stream Deck", productID: 0x006D, rows: 3, columns: 5, imageSize: 72, generation: .v2, rotate180: true, dials: 0),
        .init(name: "Stream Deck MK.2", productID: 0x0080, rows: 3, columns: 5, imageSize: 72, generation: .v2, rotate180: true, dials: 0),
        // The MK.2 with scissor keys: python-elgato-streamdeck drives it as an MK.2. Not yet tried on one.
        .init(name: "Stream Deck MK.2", productID: 0x00A5, rows: 3, columns: 5, imageSize: 72, generation: .v2, rotate180: true, dials: 0),
        // Elgato's Modules, from its HID docs (docs.elgato.com/streamdeck/hid) and python-elgato-streamdeck, which drives
        // each one as its parent model. Not yet tried on one.
        // The 15-key Module: the MK.2 protocol.
        .init(name: "Stream Deck Module 15", productID: 0x00B9, rows: 3, columns: 5, imageSize: 72, generation: .v2, rotate180: true, dials: 0),
        // The 32-key Module: the XL protocol.
        .init(name: "Stream Deck Module 32", productID: 0x00BA, rows: 4, columns: 8, imageSize: 96, generation: .v2, rotate180: true, dials: 0),
        // The 6-key Module and the Mini Discord edition: the Mini protocol, so keys work and images don't yet.
        .init(name: "Stream Deck Module 6", productID: 0x00B8, rows: 2, columns: 3, imageSize: 80, generation: .v1, rotate180: false, dials: 0),
        .init(name: "Stream Deck Mini", productID: 0x00B3, rows: 2, columns: 3, imageSize: 80, generation: .v1, rotate180: false, dials: 0),
        .init(name: "Stream Deck +", productID: 0x0084, rows: 2, columns: 4, imageSize: 120, generation: .v2, rotate180: false, dials: 4),
        // Neo: eight keys on the XL protocol, as python-elgato-streamdeck drives it. Its two touch keys and the
        // info bar aren't used yet. Not yet tried on one.
        .init(name: "Stream Deck Neo", productID: 0x009A, rows: 2, columns: 4, imageSize: 96, generation: .v2, rotate180: true, dials: 0),
        // Left, middle and right pedal. Key states start at byte 4, as on the v2 decks (from python-elgato-streamdeck).
        .init(name: "Stream Deck Pedal", productID: 0x0086, rows: 1, columns: 3, imageSize: 0, generation: .v2, rotate180: false, dials: 0, hasDisplay: false),
    ]

    public static func model(productID: Int) -> StreamDeckModel? { all.first { $0.productID == productID } }

    public var supportsImages: Bool { generation == .v2 && hasDisplay }

    // MARK: Output

    public static let imageReportLength = 1024
    static let imageHeaderLength = 8

    /// Splits a JPEG into output reports: 0x02 0x07 key final lenLE pageLE, then payload, padded to 1024 bytes.
    public func imageReports(key: Int, jpeg: Data) -> [Data] {
        let payloadMax = Self.imageReportLength - Self.imageHeaderLength
        var reports: [Data] = []
        var page = 0
        var offset = 0
        let bytes = [UInt8](jpeg)
        repeat {
            let chunk = min(payloadMax, bytes.count - offset)
            let isLast = offset + chunk >= bytes.count
            var r = [UInt8](repeating: 0, count: Self.imageReportLength)
            r[0] = 0x02
            r[1] = 0x07
            r[2] = UInt8(key)
            r[3] = isLast ? 1 : 0
            r[4] = UInt8(chunk & 0xFF); r[5] = UInt8(chunk >> 8)
            r[6] = UInt8(page & 0xFF); r[7] = UInt8(page >> 8)
            if chunk > 0 { r.replaceSubrange(8..<(8 + chunk), with: bytes[offset..<(offset + chunk)]) }
            reports.append(Data(r))
            offset += chunk
            page += 1
        } while offset < bytes.count
        return reports
    }

    /// The touch strip above the dials on a Stream Deck +, in pixels.
    public var touchStripSize: (width: Int, height: Int)? { dials > 0 ? (800, 100) : nil }

    static let stripHeaderLength = 16

    /// Splits a JPEG for the touch strip into output reports: 0x02 0x0C, then x, y, width and height (each 16-bit
    /// little-endian), a last-page flag, the page number and the payload length (16-bit LE), one padding byte,
    /// then the payload, padded to 1024 bytes.
    public func touchStripReports(jpeg: Data, x: Int = 0, y: Int = 0, width: Int, height: Int) -> [Data] {
        let payloadMax = Self.imageReportLength - Self.stripHeaderLength
        let bytes = [UInt8](jpeg)
        var reports: [Data] = []
        var page = 0, offset = 0
        func le(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
        repeat {
            let chunk = min(payloadMax, bytes.count - offset)
            let isLast = offset + chunk >= bytes.count
            var r = [UInt8](repeating: 0, count: Self.imageReportLength)
            var header: [UInt8] = [0x02, 0x0C]
            header += le(x); header += le(y); header += le(width); header += le(height)
            header.append(isLast ? 1 : 0)
            header += le(page); header += le(chunk)
            header.append(0)
            r.replaceSubrange(0..<Self.stripHeaderLength, with: header)
            if chunk > 0 { r.replaceSubrange(Self.stripHeaderLength..<(Self.stripHeaderLength + chunk), with: bytes[offset..<(offset + chunk)]) }
            reports.append(Data(r))
            offset += chunk
            page += 1
        } while offset < bytes.count
        return reports
    }

    /// Feature report that sets brightness, 0–100.
    public func brightnessReport(_ percent: Int) -> Data {
        let p = UInt8(max(0, min(100, percent)))
        switch generation {
        case .v2:
            var r = [UInt8](repeating: 0, count: 32); r[0] = 0x03; r[1] = 0x08; r[2] = p; return Data(r)
        case .v1:
            var r = [UInt8](repeating: 0, count: 17); r[0] = 0x05; r[1] = 0x55; r[2] = 0xAA; r[3] = 0xD1; r[4] = 0x01; r[5] = p; return Data(r)
        }
    }

    /// Feature report that clears the keys to black and shows the logo.
    public var resetReport: Data {
        switch generation {
        case .v2: var r = [UInt8](repeating: 0, count: 32); r[0] = 0x03; r[1] = 0x02; return Data(r)
        case .v1: var r = [UInt8](repeating: 0, count: 17); r[0] = 0x0B; r[1] = 0x63; return Data(r)
        }
    }

    // MARK: Input

    public enum InputReport: Equatable, Sendable {
        case keys([Bool])
        case dialTurn(dial: Int, delta: Int)
        case dialPress([Bool])
        case touch(x: Int, y: Int)
        /// A finger held on the touch strip.
        case longTouch(x: Int, y: Int)
        /// A finger dragged along the touch strip, from one x to another.
        case swipe(fromX: Int, toX: Int)
    }

    /// Parses an input report (report ID 0x01 already included as byte 0).
    public func parse(_ report: [UInt8]) -> InputReport? {
        guard report.first == 0x01 else { return nil }
        switch generation {
        case .v1:
            guard report.count >= 1 + keyCount else { return nil }
            // Gen 1 reports keys right to left on the original Stream Deck.
            var states = Array(report[1..<(1 + keyCount)]).map { $0 != 0 }
            if rotate180 {
                states = (0..<rows).flatMap { r in states[(r * columns)..<((r + 1) * columns)].reversed() }
            }
            return .keys(states)
        case .v2:
            guard report.count >= 4 else { return nil }
            if dials > 0, report[1] == 0x03, report.count >= 5 + dials {
                if report[4] == 0x01 {
                    if let i = (0..<dials).first(where: { report[5 + $0] != 0 }) { return .dialTurn(dial: i, delta: Int(Int8(bitPattern: report[5 + i]))) }
                    return nil
                }
                return .dialPress((0..<dials).map { report[5 + $0] != 0 })
            }
            if dials > 0, report[1] == 0x02, report.count >= 10 {
                // Byte 4 says what the finger did: 1 a tap, 2 a long press, 3 a drag, which adds where it ended
                // in bytes 10 to 13 (as python-elgato-streamdeck reads it; not yet checked on hardware).
                let x = Int(report[6]) | Int(report[7]) << 8, y = Int(report[8]) | Int(report[9]) << 8
                switch report[4] {
                case 0x02: return .longTouch(x: x, y: y)
                case 0x03 where report.count >= 14: return .swipe(fromX: x, toX: Int(report[10]) | Int(report[11]) << 8)
                default: return .touch(x: x, y: y)
                }
            }
            guard report.count >= 4 + keyCount else { return nil }
            return .keys(Array(report[4..<(4 + keyCount)]).map { $0 != 0 })
        }
    }
}

/// Turns Stream Deck + dial-press reports into downs and ups, with how long each dial was held.
public struct DialPressTracker: Sendable {
    var downAt: [Int: Date] = [:]
    var previous: [Bool] = []
    public init() {}
    public enum Change: Equatable, Sendable { case down(Int), up(Int, heldFor: TimeInterval) }
    public mutating func update(_ states: [Bool], now: Date = Date()) -> [Change] {
        defer { previous = states }
        var out: [Change] = []
        for i in states.indices {
            let was = previous.indices.contains(i) && previous[i]
            if states[i] && !was { downAt[i] = now; out.append(.down(i)) }
            if !states[i] && was { out.append(.up(i, heldFor: downAt[i].map { now.timeIntervalSince($0) } ?? 0)); downAt[i] = nil }
        }
        return out
    }
}

/// Turns raw key-state reports into press events, firing on key down only.
public struct StreamDeckKeyTracker: Sendable {
    var previous: [Bool] = []
    public init() {}
    public mutating func pressed(_ states: [Bool]) -> [Int] { update(states).down }

    /// The keys that went down and came up since the last report.
    public mutating func update(_ states: [Bool]) -> (down: [Int], up: [Int]) {
        defer { previous = states }
        func was(_ i: Int) -> Bool { previous.indices.contains(i) && previous[i] }
        return (states.indices.filter { states[$0] && !was($0) }, states.indices.filter { !states[$0] && was($0) })
    }
}
