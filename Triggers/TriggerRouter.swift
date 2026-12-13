import Foundation
import Engine

/// Takes inputs from every source (keyboard, MIDI, OSC, Stream Deck, surfaces), finds the trigger
/// for the current app and window, and runs its command. Also powers learn mode.
public final class TriggerRouter: @unchecked Sendable {
    public typealias Fire = @Sendable (Trigger, InputEvent) -> Void

    private let lock = NSLock()
    private var _triggers: [Trigger] = []
    private var learner: (@Sendable (InputEvent) -> Void)?
    private var lastFire: [TriggerInput: Date] = [:]
    /// Where the user is now. The Mac app reads the frontmost app and its focused window title.
    public var context: @Sendable () -> InputContext
    public var fire: Fire
    /// Hardware can bounce. Ignore repeats of the same input within this window.
    public var debounce: TimeInterval = 0.05
    /// Paused while the app's own windows are recording a shortcut, or from the menu bar.
    public var paused = false

    public init(context: @escaping @Sendable () -> InputContext = { InputContext() }, fire: @escaping Fire) {
        self.context = context
        self.fire = fire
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
            for t in hits { fire(t, event) }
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
        lock.lock()
        if let last = lastFire[trigger.input], now.timeIntervalSince(last) < debounce { lock.unlock(); return true }
        lastFire[trigger.input] = now
        lock.unlock()
        fire(trigger, event)
        return true
    }

    /// True when a key chord has any trigger, so the keyboard tap knows which keys to watch at all.
    public func hasHotkey(_ chord: KeyChord) -> Bool {
        triggers.contains { if case .hotkey(let k) = $0.input { return $0.enabled && k == chord }; return false }
    }
}
