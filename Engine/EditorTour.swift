import Foundation

/// The editor's interactive tour: it points at one part of the macro editor at a time. Some stops move on by
/// themselves when you do what they ask, such as adding a step; the others have a Next button.
public struct EditorTour: Equatable, Sendable {
    /// The parts of the editor a stop points at. The app marks each with an anchor.
    public enum Spot: String, CaseIterable, Sendable { case addStep, inspector, steps, runMenu, save }

    /// What happens in the editor while the tour is open.
    public enum Event: Equatable, Sendable { case next, back, stepAdded, stepSelected, dryRunFinished, saved }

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

    public private(set) var index = 0
    public private(set) var finished = false

    public init() {}

    public var current: Stop? { finished ? nil : Self.stops[index] }
    /// "2 of 6", for the card.
    public var progress: String { "\(index + 1) of \(Self.stops.count)" }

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
        if index + 1 < Self.stops.count { index += 1 } else { finished = true }
    }
}
