import SwiftUI
import AppKit
import Engine
import ScriptAPI

/// Colours for the script editor's tokens and gutter, from the palette.
struct CodeColors: Equatable {
    var keyword: NSColor, api: NSColor, string: NSColor, number: NSColor, comment: NSColor
    var lineNumber: NSColor, ok: NSColor, error: NSColor, running: NSColor, onRunning: NSColor

    init(_ p: Palette) {
        keyword = NSColor(p.accent); api = NSColor(p.info); string = NSColor(p.ok); number = NSColor(p.accentHover)
        comment = NSColor(p.muted); lineNumber = NSColor(p.muted); ok = NSColor(p.ok); error = NSColor(p.error); running = NSColor(p.accent); onRunning = NSColor(p.onAccent)
    }

    func color(_ kind: ScriptHighlight.Kind) -> NSColor {
        switch kind {
        case .keyword: return keyword
        case .api: return api
        case .string: return string
        case .number: return number
        case .comment: return comment
        }
    }
}

/// A plain-text code editor with the script API's completions: they open after a dot, or with Esc,
/// and the line under it shows the signature of what's being typed. Scripts get token colours, line numbers,
/// and a gutter that marks Check's problems and the last run's passed and failed lines.
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var textColor: NSColor
    var editable: Bool
    /// Suggestions for the text before the cursor.
    var complete: (String) -> [ScriptCompletion]
    /// Called with the best match for the word being typed, or nil.
    var onHint: (ScriptCompletion?) -> Void = { _ in }
    /// What hovering a name shows, given the text up to the end of that name.
    var hover: (String) -> String? = { ScriptTypes.completions.hover($0) }
    /// Colours tokens when set; nil leaves the text plain.
    var colors: CodeColors? = nil
    /// Names coloured as the script API's roots.
    var api: Set<String> = []
    /// Gutter marks by line number, from 1.
    var marks: [Int: ScriptHighlight.Mark] = [:]
    /// Called with the line number when a mark in the gutter is clicked.
    var onMarkClick: (Int) -> Void = { _ in }
    /// Puts the cursor at the start of a line and scrolls to it, once per request.
    var reveal: LineRequest? = nil
    /// Lines with a breakpoint, drawn on their numbers; clicking a number toggles one.
    var breakpoints: Set<Int> = []
    var onToggleBreakpoint: ((Int) -> Void)? = nil
    /// The line whose step a paused run waits before, highlighted.
    var currentLine: Int? = nil

    struct LineRequest: Equatable {
        var line: Int
        var id = UUID()
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let tv = CompletingTextView()
        tv.hoverText = { [weak coordinator = context.coordinator] text in coordinator?.parent.hover(text) }
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isGrammarCheckingEnabled = false
        tv.drawsBackground = false
        tv.font = font
        tv.textColor = textColor
        tv.insertionPointColor = textColor
        tv.isEditable = editable
        tv.string = text
        tv.delegate = context.coordinator
        tv.isVerticallyResizable = true
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainerInset = NSSize(width: 4, height: 6)
        // Command-F finds and replaces, Command-G finds the next match.
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true
        scroll.documentView = tv
        if let colors {
            let ruler = LineNumberRuler(textView: tv, colors: colors)
            ruler.font = font
            ruler.onMarkClick = { [weak coordinator = context.coordinator] line in coordinator?.parent.onMarkClick(line) }
            ruler.onNumberClick = { [weak coordinator = context.coordinator] line in coordinator?.parent.onToggleBreakpoint?(line) }
            scroll.verticalRulerView = ruler
            scroll.hasVerticalRuler = true
            scroll.rulersVisible = true
            context.coordinator.ruler = ruler
        }
        context.coordinator.restyle(tv)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? NSTextView else { return }
        if tv.string != text {
            let sel = tv.selectedRange()
            tv.string = text
            tv.setSelectedRange(NSRange(location: min(sel.location, (text as NSString).length), length: 0))
        }
        tv.isEditable = editable
        let c = context.coordinator
        // Setting textColor recolours every character, so it's only set when it changes, and colours go back on after.
        let styleChanged = tv.font != font || c.textColor != textColor || c.marks != marks || c.colors != colors
        if tv.font != font { tv.font = font }
        if c.textColor != textColor {
            tv.textColor = textColor
            tv.insertionPointColor = textColor
        }
        if let ruler = c.ruler {
            if let colors, ruler.colors != colors { ruler.colors = colors }
            if ruler.font != font { ruler.font = font }
            if ruler.breakpoints != breakpoints { ruler.breakpoints = breakpoints }
            if ruler.currentLine != currentLine { ruler.currentLine = currentLine }
        }
        if c.currentLine != currentLine || styleChanged {
            c.currentLine = currentLine
            c.highlightCurrentLine(tv)
        }
        if styleChanged || context.coordinator.styledText != tv.string { context.coordinator.restyle(tv) }
        if let reveal, reveal.id != c.revealed {
            c.revealed = reveal.id
            let starts = LineNumberRuler.lineStarts(tv.string as NSString)
            let r = NSRange(location: starts[min(reveal.line, starts.count) - 1], length: 0)
            DispatchQueue.main.async {
                tv.setSelectedRange(r)
                tv.scrollRangeToVisible(r)
                let lineEnd = (tv.string as NSString).lineRange(for: r)
                if lineEnd.length > 0 { tv.showFindIndicator(for: lineEnd) }
                tv.window?.makeFirstResponder(tv)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        weak var ruler: LineNumberRuler?
        /// The marks and text the colours were last laid on.
        var marks: [Int: ScriptHighlight.Mark] = [:]
        var styledText = ""
        var colors: CodeColors?
        var textColor: NSColor?
        var revealed: UUID?
        var currentLine: Int?

        /// A paused run's line gets a tinted background, which isn't part of the text.
        func highlightCurrentLine(_ tv: NSTextView) {
            guard let lm = tv.layoutManager else { return }
            let ns = tv.string as NSString
            lm.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: ns.length))
            guard let line = currentLine, let colors = parent.colors else { return }
            let starts = LineNumberRuler.lineStarts(ns)
            guard line >= 1, line <= starts.count else { return }
            let range = ns.lineRange(for: NSRange(location: starts[line - 1], length: 0))
            lm.addTemporaryAttribute(.backgroundColor, value: colors.running.withAlphaComponent(0.22), forCharacterRange: range)
            tv.scrollRangeToVisible(range)
        }
        init(_ parent: CodeEditor) { self.parent = parent }

        /// Lays colours and problem underlines on the text. Attribute changes don't touch undo or the binding.
        func restyle(_ tv: NSTextView) {
            marks = parent.marks
            colors = parent.colors
            textColor = parent.textColor
            styledText = tv.string
            ruler?.marks = parent.marks
            ruler?.needsDisplay = true
            guard let storage = tv.textStorage, let colors = parent.colors else { return }
            let ns = tv.string as NSString
            let all = NSRange(location: 0, length: ns.length)
            storage.beginEditing()
            storage.removeAttribute(.underlineStyle, range: all)
            storage.removeAttribute(.underlineColor, range: all)
            storage.addAttribute(.foregroundColor, value: parent.textColor, range: all)
            for t in ScriptHighlight.tokens(tv.string, api: parent.api) where NSMaxRange(NSRange(location: t.location, length: t.length)) <= ns.length {
                storage.addAttribute(.foregroundColor, value: colors.color(t.kind), range: NSRange(location: t.location, length: t.length))
            }
            // A dotted underline under the text of each line with a problem or a failed step.
            let starts = LineNumberRuler.lineStarts(ns)
            for (line, mark) in parent.marks where line >= 1 && line <= starts.count {
                switch mark {
                case .problem, .failed: break
                default: continue
                }
                let start = starts[line - 1]
                let end = line < starts.count ? starts[line] : ns.length
                var r = NSRange(location: start, length: end - start)
                let text = ns.substring(with: r)
                let lead = text.prefix(while: { $0 == " " || $0 == "\t" }).utf16.count
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
                guard trimmed > 0 else { continue }
                r = NSRange(location: start + lead, length: trimmed)
                storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue, range: r)
                storage.addAttribute(.underlineColor, value: colors.error, range: r)
            }
            storage.endEditing()
            tv.typingAttributes[.foregroundColor] = parent.textColor
            let notes = parent.marks.sorted { $0.key < $1.key }.prefix(5).map { "Line \($0.key): \($0.value.help)" }
            tv.setAccessibilityHelp(notes.isEmpty ? nil : notes.joined(separator: ". "))
        }

        func textBeforeCursor(_ tv: NSTextView) -> String {
            let loc = min(tv.selectedRange().location, (tv.string as NSString).length)
            return (tv.string as NSString).substring(to: loc)
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
            restyle(tv)
            let before = textBeforeCursor(tv)
            parent.onHint(parent.complete(before).first)
            // A dot after a name opens the list of what can follow.
            if before.hasSuffix("."), let prev = before.dropLast().last, prev.isLetter || prev.isNumber || prev == ")" || prev == "_" {
                DispatchQueue.main.async { tv.complete(nil) }
            } else if before.hasSuffix("{ ") || before.hasSuffix(", "),
                      let keys = ScriptTypes.completions.optionKeys(before), !keys.isEmpty {
                // In a call's options object, the names it takes.
                DispatchQueue.main.async { tv.complete(nil) }
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.onHint(parent.complete(textBeforeCursor(tv)).first)
        }

        func textView(_ textView: NSTextView, completions words: [String], forPartialWordRange charRange: NSRange,
                      indexOfSelectedItem index: UnsafeMutablePointer<Int>?) -> [String] {
            let end = charRange.location + charRange.length
            let before = (textView.string as NSString).substring(to: min(end, (textView.string as NSString).length))
            index?.pointee = 0
            return parent.complete(before).map(\.name)
        }
    }
}

/// Completes the identifier before the cursor, even when it's empty right after a dot. Hovering a script API name
/// shows its signature and doc as a tooltip.
final class CompletingTextView: NSTextView {
    var hoverText: ((String) -> String?)?
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let s = string as NSString
        let i = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
        guard i < s.length, let scalar = Unicode.Scalar(s.character(at: i)), CharacterSet.alphanumerics.contains(scalar) || scalar == "_" else {
            if toolTip != nil { toolTip = nil }
            return
        }
        var end = i
        while end < s.length, let c = Unicode.Scalar(s.character(at: end)), CharacterSet.alphanumerics.contains(c) || c == "_" { end += 1 }
        let text = hoverText?(s.substring(to: end))
        if toolTip != text { toolTip = text }
    }

    override var rangeForUserCompletion: NSRange {
        let s = string as NSString
        let end = selectedRange().location
        var start = end
        while start > 0 {
            let c = s.character(at: start - 1)
            guard let scalar = Unicode.Scalar(c), CharacterSet.alphanumerics.contains(scalar) || c == 95 || c == 36 else { break }
            start -= 1
        }
        return NSRange(location: start, length: end - start)
    }
}

/// Line numbers down the left of the script, with a mark for lines that Check flagged or the last run reached:
/// ✓ passed, ✕ failed, ! a problem, ▸ running, – skipped. Hovering a mark shows what it means.
final class LineNumberRuler: NSRulerView {
    var colors: CodeColors { didSet { needsDisplay = true } }
    var font: NSFont = .monospacedSystemFont(ofSize: 11, weight: .regular) { didSet { if oldValue != font { fitThickness(); needsDisplay = true } } }
    var marks: [Int: ScriptHighlight.Mark] = [:] { didSet { if oldValue != marks { needsDisplay = true } } }
    private weak var textView: NSTextView?
    private var hoverArea: NSTrackingArea?
    var onMarkClick: ((Int) -> Void)?
    var onNumberClick: ((Int) -> Void)?
    var breakpoints: Set<Int> = [] { didSet { needsDisplay = true } }
    var currentLine: Int? { didSet { needsDisplay = true } }

    init(textView: NSTextView, colors: CodeColors) {
        self.colors = colors
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 44
        fitThickness()
        NotificationCenter.default.addObserver(self, selector: #selector(textChanged), name: NSText.didChangeNotification, object: textView)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func textChanged() { fitThickness(); needsDisplay = true }

    /// Wide enough for the last line's number and a mark.
    func fitThickness() {
        let count = Self.lineStarts((textView?.string ?? "") as NSString).count
        let digits = String(max(count, 99)).count
        let wanted = (CGFloat(digits) * numberFont.maximumAdvancement.width + 26).rounded(.up)
        if abs(wanted - ruleThickness) > 1 { ruleThickness = wanted }
    }

    /// Where each line starts, in UTF-16 offsets.
    static func lineStarts(_ s: NSString) -> [Int] {
        var starts = [0]
        for i in 0..<s.length where s.character(at: i) == 10 { starts.append(i + 1) }
        return starts
    }

    private var numberFont: NSFont { NSFont.monospacedDigitSystemFont(ofSize: max(9, font.pointSize - 2), weight: .regular) }

    /// Each visible line's number and its rect in this ruler's coordinates.
    private func visibleLines() -> [(line: Int, rect: NSRect)] {
        guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return [] }
        let ns = tv.string as NSString
        let starts = Self.lineStarts(ns)
        let visible = tv.visibleRect
        let glyphs = lm.glyphRange(forBoundingRect: visible, in: tc)
        let chars = lm.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var out: [(Int, NSRect)] = []
        // The first line that starts in or before the visible text.
        var line = max(0, (starts.lastIndex(where: { $0 <= chars.location }) ?? 0))
        while line < starts.count {
            let start = starts[line]
            if start > NSMaxRange(chars) { break }
            let rect: NSRect
            if start >= ns.length {
                rect = lm.extraLineFragmentRect.isEmpty ? .zero : lm.extraLineFragmentRect
                if rect == .zero { break }
            } else {
                let g = lm.glyphIndexForCharacter(at: start)
                rect = lm.lineFragmentRect(forGlyphAt: g, effectiveRange: nil)
            }
            let y = convert(NSPoint(x: 0, y: rect.minY + tv.textContainerOrigin.y), from: tv).y
            out.append((line + 1, NSRect(x: 0, y: y, width: ruleThickness, height: rect.height)))
            line += 1
        }
        return out
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        for (line, r) in visibleLines() where r.intersects(rect) {
            let isBreak = breakpoints.contains(line)
            let number = NSAttributedString(string: "\(line)", attributes: [
                .font: isBreak ? NSFont.monospacedDigitSystemFont(ofSize: numberFont.pointSize, weight: .bold) : numberFont,
                .foregroundColor: isBreak ? colors.onRunning : colors.lineNumber])
            let size = number.size()
            if isBreak {
                // A breakpoint: a tab of the running colour behind the number, like a flag on the line.
                let tab = NSRect(x: Self.markColumn, y: r.minY + 2, width: ruleThickness - Self.markColumn - 2, height: max(4, r.height - 4))
                colors.running.setFill()
                NSBezierPath(roundedRect: tab, xRadius: 4, yRadius: 4).fill()
            }
            number.draw(at: NSPoint(x: ruleThickness - size.width - 6, y: r.minY + (r.height - size.height) / 2))
            if line == currentLine {
                let g = NSAttributedString(string: "▶", attributes: [.font: NSFont.systemFont(ofSize: numberFont.pointSize), .foregroundColor: colors.running])
                g.draw(at: NSPoint(x: 3, y: r.minY + (r.height - g.size().height) / 2))
                continue
            }
            guard let mark = marks[line] else { continue }
            let (glyph, color): (String, NSColor) = {
                switch mark {
                case .passed: return ("✓", colors.ok)
                case .failed: return ("✕", colors.error)
                case .problem: return ("!", colors.error)
                case .running: return ("▸", colors.running)
                case .skipped: return ("–", colors.lineNumber)
                }
            }()
            let g = NSAttributedString(string: glyph, attributes: [.font: NSFont.systemFont(ofSize: numberFont.pointSize, weight: .bold), .foregroundColor: color])
            g.draw(at: NSPoint(x: 4, y: r.minY + (r.height - g.size().height) / 2))
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    /// Clicking a mark says what it means; clicking a line's number sets or clears a breakpoint there.
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let hit = visibleLines().first(where: { $0.rect.minY <= p.y && p.y < $0.rect.maxY }) else { return }
        if p.x < Self.markColumn, marks[hit.line] != nil {
            onMarkClick?(hit.line)
        } else {
            onNumberClick?(hit.line)
        }
    }

    /// The marks' column at the ruler's left edge.
    static let markColumn: CGFloat = 18

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let hit = visibleLines().first { $0.rect.minY <= p.y && p.y < $0.rect.maxY }
        toolTip = hit.map { h in
            if p.x < Self.markColumn, let m = marks[h.line] { return m.help }
            return breakpoints.contains(h.line) ? "Breakpoint: a run pauses before line \(h.line). Click to clear it." : "Click for a breakpoint on line \(h.line)"
        }
    }
}
