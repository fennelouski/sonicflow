import AppKit
import SwiftUI

/// The app's single-line text field: the Mac's own NSTextField, laid out by us. SwiftUI's TextField now and then keeps
/// the height of a field shown before it, on another screen and in another font, which cuts its text or draws it too
/// high; neither `fixedSize` nor a set height prevents that. It also draws its hint in a gray too pale to read on white.
/// Give it to people inside a PBTextField, or on its own for a title that can be edited in place.
struct ThemedField: NSViewRepresentable {
    @Environment(\.palette) var p
    let hint: String
    @Binding var text: String
    var size: CGFloat = 13
    var weight: NSFont.Weight = .regular
    var mono = false
    /// Follows the field's focus, and moves it into the field when set to true.
    var focused: Binding<Bool>?
    /// Runs on Return. Without it, Return presses the window's default button, as it does in any Mac sheet.
    var onSubmit: (() -> Void)?
    /// Keys such as the arrows and Escape, as the selectors AppKit gives them. Return true for the ones you handle.
    var onKey: ((Selector) -> Bool)?
    /// What VoiceOver and Voice Control call it. The hint, unless that's only an example.
    var name: String?

    init(_ hint: String, text: Binding<String>, size: CGFloat = 13, weight: NSFont.Weight = .regular, mono: Bool = false,
         focused: Binding<Bool>? = nil, onSubmit: (() -> Void)? = nil, onKey: ((Selector) -> Bool)? = nil) {
        self.hint = hint; _text = text; self.size = size; self.weight = weight; self.mono = mono
        self.focused = focused; self.onSubmit = onSubmit; self.onKey = onKey
    }

    func named(_ name: String) -> ThemedField { var f = self; f.name = name; return f }

    /// Tells when it gets the insertion point; the delegate only hears of the first change to the text.
    final class Field: NSTextField {
        var onFocus: () -> Void = {}
        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            if ok { onFocus() }
            return ok
        }
    }

    /// Holds the field at the height its font needs, in the middle of whatever space there is.
    final class Holder: NSView {
        let field = Field()
        var wantsFocus = false

        override init(frame: NSRect) {
            super.init(frame: frame)
            field.isBordered = false
            field.isBezeled = false
            field.drawsBackground = false
            field.focusRingType = .none
            // Not usesSingleLineMode, which draws text over 13 points too high until someone types in the field.
            field.maximumNumberOfLines = 1
            field.lineBreakMode = .byClipping
            field.cell?.wraps = false
            field.cell?.isScrollable = true
            addSubview(field)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { nil }

        var height: CGFloat { ceil(field.cell?.cellSize.height ?? 0) }

        override func layout() {
            super.layout()
            let frame = NSRect(x: 0, y: ((bounds.height - height) / 2).rounded(), width: bounds.width, height: height)
            if field.frame != frame { field.frame = frame }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            focusIfWanted()
        }

        func focusIfWanted() {
            // Not while SwiftUI is still putting the view in place.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.wantsFocus, let window = self.window else { return }
                self.wantsFocus = false
                if self.field.currentEditor() == nil { window.makeFirstResponder(self.field) }
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ThemedField
        /// The last value of `focused` seen, so that only a change to true moves the focus.
        var focusSeen = false
        /// What the binding made of the last thing typed. A field that stores "12." as 12 mustn't take the dot away
        /// while someone types "12.5", so that value waits until they're done.
        var echo: String?
        var typing = 0

        init(_ parent: ThemedField) { self.parent = parent }

        func focusChanged(_ on: Bool) {
            // It can happen while SwiftUI updates its views, when setting state isn't allowed.
            DispatchQueue.main.async { [self] in
                if let focused = parent.focused, focused.wrappedValue != on { focused.wrappedValue = on }
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            // Pasted text with line breaks becomes one line.
            if let editor = field.currentEditor(), editor.string.contains(where: \.isNewline) {
                let before = (editor.string as NSString).substring(to: editor.selectedRange.location)
                editor.string = Self.oneLine(editor.string)
                editor.selectedRange = NSRange(location: min(Self.oneLine(before).utf16.count, editor.string.utf16.count), length: 0)
            }
            typing += 1
            let now = typing
            parent.text = field.stringValue
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
                if now == typing { typing = 0; echo = parent.text }
            }
        }

        static func oneLine(_ s: String) -> String { s.split(whereSeparator: \.isNewline).joined(separator: " ") }

        func controlTextDidEndEditing(_ notification: Notification) {
            typing = 0
            echo = nil
            if let field = notification.object as? NSTextField, field.stringValue != parent.text { field.stringValue = parent.text }
            focusChanged(false)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if let onKey = parent.onKey, onKey(selector) { return true }
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            if let onSubmit = parent.onSubmit {
                typing = 0
                echo = parent.text
                onSubmit()
                return true
            }
            if let event = NSApp.currentEvent, event.type == .keyDown { return control.window?.performKeyEquivalent(with: event) ?? false }
            return false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Holder {
        let holder = Holder()
        let coordinator = context.coordinator
        holder.field.delegate = coordinator
        holder.field.onFocus = { [weak coordinator] in coordinator?.focusChanged(true) }
        holder.field.stringValue = text
        return holder
    }

    func updateNSView(_ holder: Holder, context: Context) {
        let field = holder.field, coordinator = context.coordinator
        coordinator.parent = self

        let font = mono ? p.nsMono(size) : p.nsUI(size, weight)
        if field.font != font { field.font = font; holder.needsLayout = true }
        let color = NSColor(p.text)
        if field.textColor != color { field.textColor = color }
        let placeholder = NSAttributedString(string: hint, attributes: [.font: font, .foregroundColor: NSColor(p.muted)])
        if field.placeholderAttributedString != placeholder { field.placeholderAttributedString = placeholder }
        // The cell is what VoiceOver meets.
        field.cell?.setAccessibilityLabel(name ?? hint)
        field.setAccessibilityLabel(name ?? hint)
        let enabled = context.environment.isEnabled
        if field.isEnabled != enabled { field.isEnabled = enabled }

        if let editor = field.currentEditor() as? NSTextView {
            if coordinator.typing == 0, text != coordinator.echo, text != field.stringValue, !editor.hasMarkedText() {
                field.stringValue = text
                coordinator.echo = nil
            }
        } else if field.stringValue != text {
            field.stringValue = text
        }

        let wanted = focused?.wrappedValue ?? false
        if wanted, !coordinator.focusSeen, field.currentEditor() == nil { holder.wantsFocus = true; holder.focusIfWanted() }
        if !wanted { holder.wantsFocus = false }
        coordinator.focusSeen = wanted
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView holder: Holder, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 120, height: holder.height)
    }
}
