import Foundation

/// The editor's interactive tour: it points at one part of the editor at a time, for a macro or a script. Some stops
/// move on by themselves when you do what they ask, such as adding a step; the others have a Next button.
public struct EditorTour: Equatable, Sendable {
    public enum Kind: String, Sendable { case macro, script }

    /// The parts of the editor a stop points at. The app marks each with an anchor.
    public enum Spot: String, CaseIterable, Sendable {
        case addStep, inspector, steps, runMenu, save
        case code, insertMenu, check, console, reference
    }

    /// What happens in the editor while the tour is open.
    public enum Event: Equatable, Sendable { case next, back, stepAdded, stepSelected, dryRunFinished, saved, codeChanged, checked }

    public struct Stop: Equatable, Sendable {
        public var spot: Spot
        public var title: String
        public var body: String
        /// The event that moves the tour on. Nil: the stop has a Next button.
        public var waitsFor: Event?
        /// What the card says while it waits, in place of Next.
        public var hint: String?
    }

    /// The action the tour suggests adding: harmless, and it shows something when it runs.
    public static let suggestedAction = "system.notify"

    /// The macro tour's stops.
    public static let stops: [Stop] = [
        Stop(spot: .addStep, title: "Add a step",
             body: "A command is a list of steps. Each one does one thing, such as pressing keys or choosing a menu item. Click Add step, then choose System > Notify: it shows a notification, so it's safe to try.",
             waitsFor: .stepAdded, hint: "Add a step to go on"),
        Stop(spot: .inspector, title: "Set the step up",
             body: "The inspector shows the selected step's settings. Type a message for Notify. A step that acts on a control in your DAW has a target too, and Pick lets you click the control to fill it in."),
        Stop(spot: .steps, title: "Steps run top to bottom",
             body: "Drag steps to change their order. A new step goes after the selected one. If a step fails, the command stops there, unless the step has Keep going if this step fails ticked."),
        Stop(spot: .runMenu, title: "Try it safely",
             body: "Open the Test menu and choose Dry run. It goes through the steps without pressing or clicking anything, and each step shows what it would have done.",
             waitsFor: .dryRunFinished, hint: "Do a dry run to go on"),
        Stop(spot: .steps, title: "See how it went",
             body: "Each step shows whether it passed, and what went wrong if it didn't. The same menu has Step through, to run one step at a time, and puts the command on a deck key or a keyboard shortcut."),
        Stop(spot: .save, title: "Save it",
             body: "Save shows here whenever there are changes to keep, and Command-S works too. Running a command, or a dry run, saves it first. Open this tour again from Help > Editor Tour."),
    ]

    /// The script tour's stops.
    public static let scriptStops: [Stop] = [
        Stop(spot: .code, title: "Write the script",
             body: "Scripts are JavaScript. Type a dot or press Esc for suggestions, each with what it takes and what it does. Every call that touches an app is a step in the run log, so put await before each one."),
        Stop(spot: .insertMenu, title: "Insert a line",
             body: "Open Insert and choose a line to start from, such as pressing keys or choosing a menu item. It goes at the end of the script. Click the control under the pointer writes a line that clicks it.",
             waitsFor: .codeChanged, hint: "Insert a line or type to go on"),
        Stop(spot: .check, title: "Check it",
             body: "Check finds syntax errors, and calls the script API doesn't have, such as a misspelt action or input, before anything runs.",
             waitsFor: .checked, hint: "Click Check to go on"),
        Stop(spot: .runMenu, title: "Try it safely",
             body: "Open the Test menu and choose Dry run. The script runs, but no step presses or clicks anything: each one says what it would have done.",
             waitsFor: .dryRunFinished, hint: "Do a dry run to go on"),
        Stop(spot: .console, title: "See what happened",
             body: "The console lists each step the run took, what log() wrote, and the error if there was one. Stop ends a run that's still going."),
        Stop(spot: .reference, title: "Look things up",
             body: "The Script API reference has every call with an example. Running a command, or a dry run, saves it first. Open this tour again from Help > Editor Tour."),
    ]

    public static func stops(for kind: Kind) -> [Stop] { kind == .script ? scriptStops : stops }

    public let kind: Kind
    public private(set) var index = 0
    public private(set) var finished = false

    public init(kind: Kind = .macro) { self.kind = kind }

    public var allStops: [Stop] { Self.stops(for: kind) }
    public var current: Stop? { finished ? nil : allStops[index] }
    public var isLast: Bool { index + 1 == allStops.count }
    /// "2 of 6", for the card.
    public var progress: String { "\(index + 1) of \(allStops.count)" }

    /// Moves the tour on, or back. Events a stop isn't waiting for are ignored, so clicking about doesn't skip ahead.
    public mutating func handle(_ event: Event) {
        guard let stop = current else { return }
        switch event {
        case .back:
            index = max(0, index - 1)
        case .next:
            guard stop.waitsFor == nil else { return }
            advance()
        default:
            if stop.waitsFor == event { advance() }
        }
    }

    /// Skips a stop that's waiting, for when its spot isn't on screen, such as a command you can't edit.
    public mutating func skip() { if current != nil { advance() } }

    public mutating func end() { finished = true }

    mutating func advance() {
        if index + 1 < allStops.count { index += 1 } else { finished = true }
    }
}
