import Foundation

/// The "Check my DAW" step in setup: is the DAW's menu bar in English, and what did a dry run of its pack find?
public enum SetupCheck {
    /// The getting-started page in docs/ for a DAW, by bundle ID: its settings, first ten minutes and commands to try.
    public static let gettingStarted: [String: String] = [
        "com.avid.ProTools": "getting-started-pro-tools",
        "com.apple.logic10": "getting-started-logic",
        "com.ableton.live": "getting-started-live",
        "com.izotope.RX": "getting-started-rx",
        "com.steinberg.cubase": "getting-started-cubase",
        "com.steinberg.nuendo": "getting-started-cubase",
    ]

    /// Menu titles each DAW shows only when its menus are in English. Packs find menu items by these names.
    public static let englishMenus: [String: [String]] = [
        "com.avid.ProTools": ["Track", "Clip", "Event"],
        "com.apple.logic10": ["Track", "Navigate", "Mix"],
        "com.ableton.live": ["Create", "Options"],
        // RX's Modules menu (RX 11 manual); any RX version, through its app family.
        "com.izotope.RX": ["Modules"],
    ]

    /// True when the menu bar has every English title, false when it has none of them, nil when it can't tell.
    /// Settings worth a reminder, beside the dry run. `spansDisplays` is macOS's com.apple.spaces
    /// "spans-displays" value: true means "Displays have separate Spaces" is off. No value means it's on,
    /// macOS's default. It only matters with more than one display.
    /// `version` is the DAW's own version, such as "11.2", when it's known: some notes only apply to some versions.
    public static func settingNotes(app: String, spansDisplays: Bool?, displays: Int, version: String? = nil) -> [String] {
        var notes: [String] = []
        let major = version.flatMap { Int($0.split(separator: ".").first ?? "") }
        if displays > 1 && spansDisplays != true {
            notes.append("\"Displays have separate Spaces\" is on (System Settings > Desktop & Dock). Turn it off if commands can't reach windows on your other display.")
        }
        if app == "com.avid.ProTools" {
            notes.append("Turn on Function and Details tool tips in Pro Tools (Settings > Display). Some controls may only have a readable name while they're on. This can't be checked from outside Pro Tools.")
        }
        if app == "com.apple.logic10" {
            notes.append("The Logic commands press Logic's default key commands. If you changed a key in Logic Pro > Key Commands > Edit Assignments (Option-K), the command for it does something else, and this check can't tell.")
            switch major {
            case .some(let m) where m >= 12:
                break // Logic 12 always has every feature.
            case .some(11):
                notes.append("Some Logic commands, such as Autopunch and Quick Swipe Comping, need Settings > Advanced > Enable Complete Features turned on. A Simplified Mode button in Logic's control bar means it's off.")
            case .some:
                notes.append("Some Logic commands, such as Autopunch and Quick Swipe Comping, need Settings (Preferences in older versions) > Advanced > Show Advanced Tools turned on.")
            case .none:
                notes.append("Some Logic commands, such as Autopunch and Quick Swipe Comping, need Settings > Advanced > Enable Complete Features turned on in Logic 11. Logic 12 always has them.")
            }
        }
        if app == "com.ableton.live" {
            notes.append("The Live commands press Live's default shortcuts, so this check can't tell whether they'll work. Try one from the deck once Live is open.")
            notes.append("Session or Arrangement uses Tab, which switches views only while Navigate > Use Tab to Move Focus (Use Tab Key to Move Focus in some versions) is off.")
            notes.append("Keep the Computer MIDI Keyboard off (M) when using the letter-key commands, such as Arm track (C) and Solo track (S): while it's on, Z, X, C and V change its octave and velocity.")
        }
        return notes
    }

    public static func menusLookEnglish(app: String, titles: [String]) -> Bool? {
        guard let expected = englishMenus[app], !titles.isEmpty else { return nil }
        let have = Set(titles.map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        let hits = expected.filter { have.contains($0.lowercased()) }.count
        if hits == expected.count { return true }
        return hits == 0 ? false : nil
    }

    public struct Summary: Equatable, Sendable {
        /// Commands whose every step found what it needs.
        public var found: [String] = []
        /// Commands with a step that couldn't find its menu item, window or control, with the reason.
        public var missing: [(name: String, why: String)] = []
        /// Commands that passed but have steps behind a dialog the dry run didn't open.
        public var partlyChecked: [String] = []
        /// Commands with nothing a dry run can look for, such as ones that only press keys: they ran without
        /// error, which says nothing about whether they'll work.
        public var notCheckable: [String] = []

        public static func == (a: Summary, b: Summary) -> Bool {
            a.found == b.found && a.partlyChecked == b.partlyChecked && a.notCheckable == b.notCheckable
                && a.missing.map(\.name) == b.missing.map(\.name) && a.missing.map(\.why) == b.missing.map(\.why)
        }

        public var total: Int { found.count + missing.count + partlyChecked.count + notCheckable.count }

        /// "41 of 57 commands found everything they need. 9 couldn't be fully checked without running them. 7 couldn't find something."
        public var headline: String {
            guard total > 0 else { return "Nothing was checked." }
            var parts = ["\(found.count) of \(total) \(total == 1 ? "command" : "commands") found everything \(found.count == 1 ? "it needs" : "they need")."]
            if !notCheckable.isEmpty {
                parts.append(notCheckable.count == 1 ? "1 only presses keys or does nothing a check can look for, so it isn't checked."
                             : "\(notCheckable.count) only press keys or do nothing a check can look for, so they aren't checked.")
            }
            if !partlyChecked.isEmpty { parts.append("\(partlyChecked.count) couldn't be fully checked without running \(partlyChecked.count == 1 ? "it" : "them").") }
            if !missing.isEmpty { parts.append("\(missing.count) couldn't find something.") }
            return parts.joined(separator: " ")
        }
    }

    /// Whether a dry run of this step looked for something in the app: a menu item, window or control. Key
    /// presses, waits and shell steps are skipped or just pass, so they say nothing about the app.
    static func lookedFor(_ step: StepRecord) -> Bool {
        guard let spec = ActionCatalog.spec(step.action) else { return false }
        return spec.dryRunAware || (!spec.sideEffect && spec.macOnly && !step.action.hasPrefix("wait.time"))
    }

    /// Sorts dry runs of a pack's commands into found, partly checked, not checkable and missing.
    public static func summarize(_ runs: [RunRecord]) -> Summary {
        var s = Summary()
        for r in runs.sorted(by: { $0.commandName.localizedCaseInsensitiveCompare($1.commandName) == .orderedAscending }) {
            if r.status == .failed || r.status == .passedWithErrors {
                s.missing.append((r.commandName, r.failure?.message ?? r.steps.first { $0.status == .failed }?.message ?? "A step failed."))
            } else if r.steps.contains(where: { $0.message?.hasPrefix(Engine.notCheckedMessage) == true }) {
                s.partlyChecked.append(r.commandName)
            } else if r.status == .passed {
                if r.steps.contains(where: lookedFor) { s.found.append(r.commandName) } else { s.notCheckable.append(r.commandName) }
            }
        }
        return s
    }
}
