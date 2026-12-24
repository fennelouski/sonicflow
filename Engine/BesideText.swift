import Foundation

/// Finds a control by the text shown to its left. Apps such as Logic Pro leave a settings pop-up without a name and
/// put its caption beside it as a separate text: "I/O Buffer Size:" [32] Samples.
public enum BesideText {
    public struct Box: Hashable, Sendable {
        public var x, y, w, h: Double
        public init(x: Double, y: Double, w: Double, h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
        var right: Double { x + w }
        /// Whether two boxes share a line: they overlap by at least half of the lower one's height.
        func sameLine(as o: Box) -> Bool { min(y + h, o.y + o.h) - max(y, o.y) >= min(h, o.h) / 2 }
    }

    /// The control a caption belongs to: the nearest on its line to the right, with no other text in between.
    /// Nil when two captions match, since either could be meant.
    public static func pick(_ label: String, texts: [(text: String, box: Box)], controls: [Box]) -> Int? {
        let captions = texts.filter { matches(label, $0.text) }
        guard captions.count == 1, let caption = captions.first?.box else { return nil }
        let slack = 4.0
        let right = controls.indices.filter { controls[$0].x >= caption.right - slack && controls[$0].sameLine(as: caption) }
        guard let nearest = right.min(by: { controls[$0].x < controls[$1].x }) else { return nil }
        let between = texts.contains { $0.box != caption && $0.box.sameLine(as: caption) && $0.box.x >= caption.right - slack
            && $0.box.right <= controls[nearest].x + slack }
        return between ? nil : nearest
    }

    /// As labels match elsewhere, but the caption's colon needn't be given.
    static func matches(_ label: String, _ text: String) -> Bool {
        let pattern = clean(label), shown = clean(text)
        guard !pattern.isEmpty, !shown.isEmpty else { return false }
        return pattern.contains("*") || pattern.contains("?") ? Wildcard.matches(pattern, shown) : pattern.caseInsensitiveCompare(shown) == .orderedSame
    }

    static func clean(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "…", with: "...").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasSuffix(":") ? String(t.dropLast()).trimmingCharacters(in: .whitespaces) : t
    }
}
