#if os(macOS)
import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Engine

/// Keyboard and mouse events. Events carry a tag so the app's own hotkey tap ignores them.
public enum SyntheticInput {
    /// Marks events this app posts, read back by the hotkey tap so commands can't trigger themselves.
    public static let eventTag: Int64 = 0x5042_4159 // "PBAY"

    private static let source: CGEventSource? = {
        let s = CGEventSource(stateID: .privateState)
        s?.userData = eventTag
        return s
    }()

    private static let lock = NSLock()
    private static var held: Set<CGKeyCode> = []
    private static var heldMouse = false

    // MARK: Key names

    /// KeyChord.keyNames lists these names for lint; change both together.
    public static let keyCodes: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G,
        "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N,
        "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U,
        "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "-": kVK_ANSI_Minus, "minus": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "equal": kVK_ANSI_Equal,
        "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket, "\\": kVK_ANSI_Backslash, "backslash": kVK_ANSI_Backslash,
        ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, ",": kVK_ANSI_Comma, "comma": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "period": kVK_ANSI_Period,
        "/": kVK_ANSI_Slash, "slash": kVK_ANSI_Slash, "`": kVK_ANSI_Grave, "grave": kVK_ANSI_Grave,
        "return": kVK_Return, "enter": kVK_ANSI_KeypadEnter, "tab": kVK_Tab, "space": kVK_Space, "delete": kVK_Delete, "backspace": kVK_Delete,
        "forwarddelete": kVK_ForwardDelete, "escape": kVK_Escape, "esc": kVK_Escape,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
        "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown, "help": kVK_Help,
        "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8,
        "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12, "f13": kVK_F13, "f14": kVK_F14, "f15": kVK_F15,
        "f16": kVK_F16, "f17": kVK_F17, "f18": kVK_F18, "f19": kVK_F19, "f20": kVK_F20,
        "num0": kVK_ANSI_Keypad0, "num1": kVK_ANSI_Keypad1, "num2": kVK_ANSI_Keypad2, "num3": kVK_ANSI_Keypad3, "num4": kVK_ANSI_Keypad4,
        "num5": kVK_ANSI_Keypad5, "num6": kVK_ANSI_Keypad6, "num7": kVK_ANSI_Keypad7, "num8": kVK_ANSI_Keypad8, "num9": kVK_ANSI_Keypad9,
        "num.": kVK_ANSI_KeypadDecimal, "num+": kVK_ANSI_KeypadPlus, "num-": kVK_ANSI_KeypadMinus, "num*": kVK_ANSI_KeypadMultiply,
        "num/": kVK_ANSI_KeypadDivide, "num=": kVK_ANSI_KeypadEquals, "clear": kVK_ANSI_KeypadClear,
    ]

    public static func keyName(for code: Int) -> String? {
        // Prefer the short names when several map to one code.
        let preferred = ["return", "enter", "space", "delete", "escape", "left", "right", "up", "down", "-", "=", "\\", ",", ".", "/", "`"]
        if let p = preferred.first(where: { keyCodes[$0] == code }) { return p }
        return keyCodes.first { $0.value == code }?.key
    }

    public static func flags(_ mods: Set<KeyChord.Modifier>) -> CGEventFlags {
        var f: CGEventFlags = []
        if mods.contains(.cmd) { f.insert(.maskCommand) }
        if mods.contains(.shift) { f.insert(.maskShift) }
        if mods.contains(.opt) { f.insert(.maskAlternate) }
        if mods.contains(.ctrl) { f.insert(.maskControl) }
        if mods.contains(.fn) { f.insert(.maskSecondaryFn) }
        return f
    }

    public static func modifiers(_ f: CGEventFlags) -> Set<KeyChord.Modifier> {
        var m = Set<KeyChord.Modifier>()
        if f.contains(.maskCommand) { m.insert(.cmd) }
        if f.contains(.maskShift) { m.insert(.shift) }
        if f.contains(.maskAlternate) { m.insert(.opt) }
        if f.contains(.maskControl) { m.insert(.ctrl) }
        return m
    }

    static func code(_ chord: KeyChord) throws -> CGKeyCode {
        guard let c = keyCodes[chord.key] else { throw AutomationError.invalidStep("There's no key called \(chord.key).") }
        return CGKeyCode(c)
    }

    // MARK: Keys

    /// Presses a chord. Posted to one app's process when `pid` is set, so focus changes can't misdirect it.
    public static func press(_ chord: KeyChord, pid: pid_t? = nil) throws {
        let k = try code(chord)
        let f = flags(chord.modifiers)
        post(key: k, down: true, flags: f, pid: pid)
        usleep(8_000)
        post(key: k, down: false, flags: f, pid: pid)
        if pid == nil, !chord.modifiers.isEmpty { letGoOfModifiers() }
    }

    private static let modifierKeys: [(flag: CGEventFlags, keys: [CGKeyCode])] = [
        (.maskCommand, [CGKeyCode(kVK_Command), CGKeyCode(kVK_RightCommand)]), (.maskShift, [CGKeyCode(kVK_Shift), CGKeyCode(kVK_RightShift)]),
        (.maskAlternate, [CGKeyCode(kVK_Option), CGKeyCode(kVK_RightOption)]), (.maskControl, [CGKeyCode(kVK_Control), CGKeyCode(kVK_RightControl)]),
    ]

    private static var lastLetGo = Date.distantPast

    /// Lets go of modifier keys and waits until the app has heard about it, before choosing a menu item. Logic Pro 13.0.1
    /// needed more than 15 ms.
    static func settleModifiers() {
        letGoOfModifiers()
        let left = 0.06 + lock.withLock { lastLetGo }.timeIntervalSinceNow
        if left > 0 { usleep(useconds_t(left * 1_000_000)) }
    }

    /// Lets go of modifier keys macOS still counts as down, except ones a step holds. A shortcut leaves its own that way,
    /// and so does a person who starts a command with one. It matters to menus: in Logic, choosing an item with Control
    /// down opens Key Commands for it instead.
    static func letGoOfModifiers() {
        let kept = lock.withLock { held }
        let down = CGEventSource.flagsState(.combinedSessionState).intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        var left = down
        for (flag, keys) in modifierKeys where left.contains(flag) && kept.isDisjoint(with: keys) {
            left.remove(flag)
            post(key: keys[0], down: false, flags: left, pid: nil)
        }
        if left != down { lock.withLock { lastLetGo = Date() } }
    }

    public static func hold(_ chord: KeyChord) throws {
        let k = try code(chord)
        post(key: k, down: true, flags: flags(chord.modifiers), pid: nil)
        lock.lock(); held.insert(k); lock.unlock()
    }

    /// Holds modifier keys while `body` runs, for menus that act differently with Option or Shift down.
    static func holding<T>(_ mods: Set<KeyChord.Modifier>, _ body: () async throws -> T) async throws -> T {
        guard !mods.isEmpty else { return try await body() }
        let codes: [KeyChord.Modifier: Int] = [.cmd: kVK_Command, .shift: kVK_Shift, .opt: kVK_Option, .ctrl: kVK_Control]
        let keys = mods.compactMap { codes[$0] }.map { CGKeyCode($0) }
        for k in keys { post(key: k, down: true, flags: flags(mods), pid: nil) }
        lock.withLock { held.formUnion(keys) }
        defer {
            for k in keys { post(key: k, down: false, flags: [], pid: nil) }
            lock.withLock { held.subtract(keys) }
        }
        usleep(20_000)
        return try await body()
    }

    public static func release(_ chord: KeyChord) throws {
        let k = try code(chord)
        post(key: k, down: false, flags: [], pid: nil)
        lock.lock(); held.remove(k); lock.unlock()
    }

    /// Types text as Unicode, so it works whatever the keyboard layout.
    public static func type(_ text: String, pid: pid_t? = nil, delayMs: Int = 4) {
        for chunk in text.utf16.chunked(20) {
            var chars = Array(chunk)
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                e.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: &chars)
                e.flags = []
                if let pid { e.postToPid(pid) } else { e.post(tap: .cghidEventTap) }
            }
            usleep(useconds_t(delayMs * 1000))
        }
    }

    private static func post(key: CGKeyCode, down: Bool, flags: CGEventFlags, pid: pid_t?) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        e.flags = flags
        if let pid { e.postToPid(pid) } else { e.post(tap: .cghidEventTap) }
    }

    // MARK: Mouse

    public static func click(at p: CGPoint, button: CGMouseButton = .left, count: Int = 1, modifiers: Set<KeyChord.Modifier> = []) {
        let (down, up): (CGEventType, CGEventType) = button == .right ? (.rightMouseDown, .rightMouseUp) : (.leftMouseDown, .leftMouseUp)
        move(to: p)
        for i in 1...max(1, count) {
            for t in [down, up] {
                guard let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: button) else { continue }
                e.setIntegerValueField(.mouseEventClickState, value: Int64(i))
                // Apps such as Pro Tools only see Shift or Command on a real click carrying the flags.
                if !modifiers.isEmpty { e.flags = flags(modifiers) }
                e.post(tap: .cghidEventTap)
                usleep(10_000)
            }
        }
    }

    public static func move(to p: CGPoint) {
        CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    }

    /// Presses, moves in steps and lets go. The short waits at both ends give an app time to pick the thing up and to see where it's dropped.
    public static func drag(from a: CGPoint, to b: CGPoint, steps: Int = 20, modifiers: Set<KeyChord.Modifier> = []) {
        func send(_ type: CGEventType, _ p: CGPoint) {
            guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
            if !modifiers.isEmpty { e.flags = flags(modifiers) }
            e.post(tap: .cghidEventTap)
        }
        move(to: a)
        send(.leftMouseDown, a)
        lock.lock(); heldMouse = true; lock.unlock()
        usleep(60_000)
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            send(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            usleep(8_000)
        }
        usleep(60_000)
        send(.leftMouseUp, b)
        usleep(20_000)
        lock.lock(); heldMouse = false; lock.unlock()
    }

    public static func scroll(dx: Int32, dy: Int32) {
        CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0)?.post(tap: .cghidEventTap)
    }

    /// Panic key: lets go of every key and mouse button this app is holding.
    public static func releaseAll() {
        lock.lock(); let keys = held; held = []; let mouse = heldMouse; heldMouse = false; lock.unlock()
        for k in keys { post(key: k, down: false, flags: [], pid: nil) }
        for k in [kVK_Command, kVK_Shift, kVK_Option, kVK_Control] { post(key: CGKeyCode(k), down: false, flags: [], pid: nil) }
        if mouse {
            let p = CGEvent(source: nil)?.location ?? .zero
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
    }
}

extension Collection {
    func chunked(_ size: Int) -> [SubSequence] {
        var out: [SubSequence] = []
        var i = startIndex
        while i != endIndex {
            let j = index(i, offsetBy: size, limitedBy: endIndex) ?? endIndex
            out.append(self[i..<j]); i = j
        }
        return out
    }
}
#endif
