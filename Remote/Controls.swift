import Foundation

/// A fader's arithmetic, the same as the browser page's in Surfaces/src/app.ts.
public struct FaderDrag: Sendable {
    public enum Mode: Sendable { case jump, drag, relative }
    public let mode: Mode
    /// 0 to 1. A relative fader rests at 0.5.
    public private(set) var value: Double
    private var grab: (finger: Double, value: Double)?
    /// Relative faders: how far the whole drag has gone.
    public private(set) var total = 0.0

    public init(mode: Mode, value: Double) { self.mode = mode; self.value = mode == .relative ? 0.5 : value }

    /// `finger` is where the finger is along the track, 0 to 1, and may be past its ends. True if the value changed.
    public mutating func move(to finger: Double) -> Bool {
        let old = value
        switch mode {
        case .jump:
            value = min(1, max(0, finger))
        case .drag, .relative:
            // The touch itself changes nothing; the fader then moves by as much as the finger does.
            guard let grab else { self.grab = (finger, value); return false }
            value = min(1, max(0, grab.value + finger - grab.finger))
            if mode == .relative { total = value - grab.value }
        }
        return value != old
    }

    public mutating func end() {
        grab = nil
        if mode == .relative { value = 0.5; total = 0 }
    }
}

public enum FaderText {
    /// A fader's value as text, matching the Mac's SurfaceItem.ValueFormat.
    public static func text(_ format: String?, _ value: Double) -> String {
        let v = min(1, max(0, value))
        switch format {
        case "midi": return String(Int((v * 127).rounded()))
        case "decibels":
            guard v > 0 else { return "−∞ dB" }
            let db = 48 * log10(v / 0.75)
            if db < -90 { return "−∞ dB" }
            let r = (db * 10).rounded() / 10
            return r == 0 ? "0.0 dB" : (r > 0 ? "+" : "−") + String(format: "%.1f dB", abs(r))
        case "pan":
            let c = Int(((v - 0.5) * 200).rounded())
            return c == 0 ? "C" : c < 0 ? "L\(-c)" : "R\(c)"
        default: return "\(Int((v * 100).rounded()))%"
        }
    }

    /// How far a relative fader has moved, such as "+12".
    public static func moved(_ total: Double) -> String {
        let n = Int((total * 100).rounded())
        return n == 0 ? "0" : (n > 0 ? "+" : "−") + "\(abs(n))"
    }
}

public enum FieldText {
    /// What a text field keeps of what's typed: "timecode" keeps digits and puts the colons in, "number" keeps digits,
    /// dots and minus signs.
    public static func clean(_ text: String, keyboard: String?) -> String {
        switch keyboard {
        case "timecode":
            let d = Array(text.filter { ("0"..."9").contains($0) }.prefix(8))
            return stride(from: 0, to: d.count, by: 2).map { String(d[$0..<min($0 + 2, d.count)]) }.joined(separator: ":")
        case "number": return String(text.filter { ("0"..."9").contains($0) || $0 == "." || $0 == "-" }.prefix(200))
        default: return String(text.prefix(200))
        }
    }
}
