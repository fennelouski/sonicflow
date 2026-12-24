import Foundation

/// Keeps single-key shortcuts out of the way while someone types.
///
/// A keyboard trigger on a key that types or moves the cursor (a letter, a digit, Space, an arrow),
/// with no Command, Control or Fn, would otherwise fire in the middle of a word in a search box or a
/// clip name. Unless the trigger says it fires while typing, SonicFlow lets such a key through when
/// the focused control is a text field. F-keys, Escape and chords with Command or Control always fire.
public enum TypingGuard {
    /// Keys a text field uses: they type a character, delete one, or move the insertion point.
    static let editingKeys: Set<String> = [
        "-", "minus", "=", "equal", "[", "]", "\\", "backslash", ";", "'", ",", "comma", ".", "period",
        "/", "slash", "`", "grave", "space", "return", "enter", "tab", "delete", "backspace", "forwarddelete",
        "left", "right", "up", "down", "home", "end",
        "num0", "num1", "num2", "num3", "num4", "num5", "num6", "num7", "num8", "num9",
        "num.", "num+", "num-", "num*", "num/", "num=",
    ]

    /// Whether this chord would type into, or edit in, a text field: no Command, Control or Fn, and a
    /// key that types (Shift and Option still type: capitals and special characters).
    public static func isTypingKey(_ chord: KeyChord) -> Bool {
        guard chord.modifiers.isDisjoint(with: [.cmd, .ctrl, .fn]) else { return false }
        let k = chord.key
        if k.count == 1, let c = k.unicodeScalars.first, CharacterSet.alphanumerics.contains(c) { return true }
        return editingKeys.contains(k)
    }

    /// Whether a text field would insert a character for this chord. Return, Tab, Delete and the arrows don't.
    public static func insertsText(_ chord: KeyChord) -> Bool {
        isTypingKey(chord) && !["return", "enter", "tab", "delete", "backspace", "forwarddelete", "left", "right", "up", "down", "home", "end"].contains(chord.key)
    }

    /// Accessibility roles and subroles of controls that take typing.
    static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    static let textSubroles: Set<String> = ["AXSearchField", "AXSecureTextField"]

    /// Whether the focused control takes typing, from what Accessibility reports about it. Editable web
    /// content (a browser's text boxes) reports an editable ancestor instead of a text role.
    public static func isTextInput(role: String?, subrole: String?, editableAncestor: Bool = false) -> Bool {
        if let role, textRoles.contains(role) { return true }
        if let subrole, textSubroles.contains(subrole) { return true }
        return editableAncestor
    }

    /// Whether to let this trigger's key through instead of running its command, given whether a text
    /// field has focus. Only consulted for keyboard triggers.
    public static func passesThrough(_ trigger: Trigger, typing: () -> Bool) -> Bool {
        guard case .hotkey(let chord) = trigger.input, trigger.firesWhileTyping != true, isTypingKey(chord) else { return false }
        return typing()
    }
}
