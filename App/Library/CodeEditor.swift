import SwiftUI
import AppKit
import Engine

/// A plain-text code editor with the script API's completions: they open after a dot, or with Esc,
/// and the line under it shows the signature of what's being typed.
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var textColor: NSColor
    var editable: Bool
    /// Suggestions for the text before the cursor.
    var complete: (String) -> [ScriptCompletion]
    /// Called with the best match for the word being typed, or nil.
    var onHint: (ScriptCompletion?) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let tv = CompletingTextView()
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
        scroll.documentView = tv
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
        tv.font = font
        tv.textColor = textColor
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        init(_ parent: CodeEditor) { self.parent = parent }

        func textBeforeCursor(_ tv: NSTextView) -> String {
            let loc = min(tv.selectedRange().location, (tv.string as NSString).length)
            return (tv.string as NSString).substring(to: loc)
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
            let before = textBeforeCursor(tv)
            parent.onHint(parent.complete(before).first)
            // A dot after a name opens the list of what can follow.
            if before.hasSuffix("."), let prev = before.dropLast().last, prev.isLetter || prev.isNumber || prev == ")" || prev == "_" {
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

/// Completes the identifier before the cursor, even when it's empty right after a dot.
final class CompletingTextView: NSTextView {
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
