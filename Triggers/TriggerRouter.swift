import Foundation
import Engine

/// Takes inputs from every source (keyboard, MIDI, OSC, Stream Deck, surfaces), finds the trigger
/// for the current app and window, and runs its command. Also powers learn mode.
public final class TriggerRouter: @unchecked Sendable {
    public typealias Fire = @Sendable (Trigger, InputEvent) -> Void
    /// Fires with inputs the router adds, such as {{midiValue}} or an encoder's {{dialDelta}}.
    public typealias FireWithInputs = @Sendable (Trigger, InputEvent, [String: JSONValue]) -> Void

    private let lock = NSLock()
    private var _triggers: [Trigger] = []
    private var learner: (@Sendable (InputEvent) -> Void)?
    private var lastFire: [TriggerInput: Date] = [:]
    /// Fader values and encoder turns that arrived within the debounce window, sent when it ends.
    private struct Pending { var trigger: Trigger; var event: InputEvent; var value: Int; var delta: Int }
    private var pending: [String: Pending] = [:]
    /// Where the user is now. The Mac app reads the frontmost app and its focused window title.
    public var context: @Sendable () -> InputContext
    public var fire: FireWithInputs
    /// Hardware can bounce. Ignore repeats of the same input within this window.
    public var debounce: TimeInterval = 0.05
    /// Paused while the app's own windows are recording a shortcut, or from the menu bar.
    public var paused = false
    /// Whether a text field has focus now. Asked only for single-key shortcuts, which then type as usual
    /// instead of running (see `TypingGuard`). The Mac app reads the focused control's role.
    public var isTyping: @Sendable () -> Bool = { false }

    public init(context: @escaping @Sendable () -> InputContext = { InputContext() }, fire: @escaping Fire) {
        self.context = context
        self.fire = { t, e, _ in fire(t, e) }
    }

    public init(context: @escaping @Sendable () -> InputContext = { InputContext() }, fireWithInputs: @escaping FireWithInputs) {
        self.context = context
        self.fire = fireWithInputs
    }

    public var triggers: [Trigger] {
        get { lock.lock(); defer { lock.unlock() }; return _triggers }
        set { lock.lock(); _triggers = newValue; lock.unlock() }
    }

    /// The next input goes to `handler` instead of running anything. Escape on the keyboard cancels in the UI.
    public func learn(_ handler: @escaping @Sendable (InputEvent) -> Void) {
        lock.lock(); learner = handler; lock.unlock()
    }

    public func cancelLearning() { lock.lock(); learner = nil; lock.unlock() }

    public var isLearning: Bool { lock.lock(); defer { lock.unlock() }; return learner != nil }

    /// Handles one input. Returns true when it was used, so a keyboard tap can swallow the key.
    @discardableResult
    public func handle(_ event: InputEvent, now: Date = Date()) -> Bool {
        // App, file and schedule events never feed learn mode, and fire every trigger that matches.
        if TriggerResolver.isEvent(event) {
            guard !paused else { return false }
            let hits = TriggerResolver.resolveEvents(event, triggers: triggers)
            for t in hits { fire(t, event, [:]) }
            return !hits.isEmpty
        }
        lock.lock()
        if let l = learner {
            // Releases and zero values are not presses, so they don't count when learning either.
            if case .midi(let kind, _, _, let value, _) = event, value == 0, kind != .programChange { lock.unlock(); return false }
            learner = nil
            lock.unlock()
            l(event)
            return true
        }
        let list = _triggers
        lock.unlock()
        guard !paused, let trigger = TriggerResolver.resolve(event, context: context(), triggers: list) else { return false }
        if TypingGuard.passesThrough(trigger, typing: isTyping) { return false }
        if case .midi(let m) = trigger.input, m.effectiveMode == .value || m.effectiveMode == .relative,
           case .midi(_, _, _, let value, _) = event {
            continuous(trigger, m, event: event, value: value, now: now)
            return true
        }
        lock.lock()
        if let last = lastFire[trigger.input], now.timeIntervalSince(last) < debounce { lock.unlock(); return true }
        lastFire[trigger.input] = now
        lock.unlock()
        fire(trigger, event, [:])
        return true
    }

    /// Faders and encoders send many messages a second. The first runs at once; the rest of each debounce
    /// window are combined (the last fader value, the sum of encoder turns) and run when it ends, so a
    /// fast turn is neither dropped nor run fifty times.
    private func continuous(_ trigger: Trigger, _ m: MIDIInput, event: InputEvent, value: Int, now: Date) {
        let delta = m.effectiveMode == .relative ? MIDIInput.decode(value, m.encoding ?? .twosComplement) : 0
        lock.lock()
        if var p = pending[trigger.id] {
            p.value = value; p.delta += delta; p.event = event
            pending[trigger.id] = p
            lock.unlock(); return
        }
        if let last = lastFire[trigger.input], now.timeIntervalSince(last) < debounce {
            pending[trigger.id] = Pending(trigger: trigger, event: event, value: value, delta: delta)
            let wait = debounce - now.timeIntervalSince(last)
            lock.unlock()
            DispatchQueue.global().asyncAfter(deadline: .now() + max(0, wait)) { [weak self] in self?.flush(trigger.id) }
            return
        }
        lastFire[trigger.input] = now
        lock.unlock()
        fire(trigger, event, Self.inputs(m, value: value, delta: delta))
    }

    private func flush(_ id: String) {
        lock.lock()
        guard let p = pending.removeValue(forKey: id) else { lock.unlock(); return }
        lastFire[p.trigger.input] = Date()
        lock.unlock()
        guard case .midi(let m) = p.trigger.input, m.effectiveMode != .relative || p.delta != 0 else { return }
        fire(p.trigger, p.event, Self.inputs(m, value: p.value, delta: p.delta))
    }

    /// What a fader or encoder hands its command.
    public static func inputs(_ m: MIDIInput, value: Int, delta: Int) -> [String: JSONValue] {
        if m.effectiveMode == .relative {
            return ["dialSteps": .number(Double(abs(delta))), "dialDelta": .number(Double(delta))]
        }
        return ["midiValue": .number(Double(value)), "midiValue01": .number((Double(value) / 127 * 1000).rounded() / 1000)]
    }

    /// True when a key chord has any trigger, so the keyboard tap knows which keys to watch at all.
    public func hasHotkey(_ chord: KeyChord) -> Bool {
        triggers.contains { if case .hotkey(let k) = $0.input { return $0.enabled && k == chord }; return false }
    }
}
