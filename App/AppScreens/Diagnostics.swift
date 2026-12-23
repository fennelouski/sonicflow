import AppKit
import Engine
import Actions
import Sync

/// The state of the app and this Mac, for Troubleshooting's checks, Copy diagnostic report and Send Feedback.
extension AppModel {
    typealias Check = TroubleshootingScreen.Check

    var healthChecks: [Check] {
        var out: [Check] = []
        let ax = Permission.accessibility.isGranted
        out.append(Check(name: "Accessibility", status: ax ? "OK" : "Not allowed", kind: ax ? .ok : .error, fix: ax ? nil : { Permission.accessibility.request() }))
        out.append(Check(name: "Keyboard triggers", status: self.hotkeysActive ? "OK" : "Off", kind: self.hotkeysActive ? .ok : .error,
                         fix: self.hotkeysActive ? nil : { Permission.inputMonitoring.request(); self.startTriggers() }))
        for daw in self.prefs.daws.isEmpty ? ["Pro Tools"] : self.prefs.daws {
            guard let id = AppNames.bundleID(forName: daw) else { continue }
            let installed = MacActions.installedURL(id) != nil
            let running = MacActions.running(id) != nil
            out.append(Check(name: daw, status: running ? "Detected" : (installed ? "Not open" : "Not installed"), kind: running ? .ok : .plain, fix: nil))
        }
        out.append(Check(name: "Stream Deck", status: self.streamDecks.isEmpty ? "None connected" : "OK", kind: self.streamDecks.isEmpty ? .plain : .ok, fix: nil))
        // A phone that can't find the Mac is often macOS's Local Network permission, which apps can't read.
        let noPhoneYet = self.prefs.surfaceServerOn && self.serverError == nil && self.connectedSurfaces.isEmpty
        out.append(Check(name: "Surface server", status: self.prefs.surfaceServerOn ? (self.serverError == nil ? (noPhoneYet ? "On · no phone connected" : "On") : "Error") : "Off",
                         kind: self.serverError != nil ? .error : (self.prefs.surfaceServerOn ? .ok : .plain),
                         fix: noPhoneYet ? { Permission.open(.localNetwork) } : nil, fixLabel: "Local Network"))
        let sync: (String, TagKind) = {
            if !self.conflicts.isEmpty { return (SyncStatus.conflict(self.conflicts.count).label, .accent) }
            switch self.syncStatus {
            case .synced: return ("OK", .ok)
            case .error: return ("Error", .error)
            default: return (self.syncStatus.label, .plain)
            }
        }()
        out.append(Check(name: "Sync", status: sync.0, kind: sync.1, fix: self.conflicts.isEmpty ? nil : { self.screen = .sync }))
        let watcher = self.workspace.stateWatcher
        if !watcher.current.isEmpty {
            let paused = watcher.paused
            out.append(Check(name: "Key lights", status: paused.isEmpty ? "OK" : "\(paused.count) can't read the menu", kind: paused.isEmpty ? .ok : .error,
                             fix: paused.isEmpty ? nil : { self.toast = paused.map { "\($0.watch.display): \($0.reason)" }.joined(separator: "\n"); watcher.set(watcher.current) }))
        }
        if !self.library.loadErrors.isEmpty {
            out.append(Check(name: "Library files", status: "\(self.library.loadErrors.count) unreadable", kind: .error, fix: { NSWorkspace.shared.open(self.library.root) }))
        }
        return out
    }

    /// Such as "Mac14,13, 12 cores, 32 GB".
    static var hardware: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var name = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &name, &size, nil, 0)
        let info = ProcessInfo.processInfo
        return "\(String(cString: name)), \(info.processorCount) cores, \(info.physicalMemory / 1_073_741_824) GB"
    }

    /// The DAWs picked in Settings that are installed.
    var dawVersions: [FeedbackReport.App] {
        self.prefs.daws.compactMap { daw in
            guard let id = AppNames.bundleID(forName: daw), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
                  let v = Bundle(url: url)?.infoDictionary?["CFBundleShortVersionString"] as? String else { return nil }
            return .init(name: daw, version: v)
        }
    }

    /// What `diagnosticText` says, in fields.
    var feedbackFacts: FeedbackReport.Facts {
        var f = FeedbackReport.Facts()
        f.macos = Self.macOS; f.mac = Self.hardware; f.design = "\(self.prefs.design.rawValue), \(self.prefs.themeID)"
        f.daws = dawVersions
        f.health = healthChecks.map { .init(name: $0.name, status: $0.status) }
        return f
    }

    static var macOS: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    var diagnosticText: String {
        var lines: [String] = []
        lines.append("\(AppInfo.displayName) \(AppInfo.version)")
        lines.append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("Mac: \(Self.hardware)")
        lines.append("Design: \(self.prefs.design.rawValue), theme: \(self.prefs.themeID)")
        lines.append("")
        lines.append("Health")
        for c in healthChecks { lines.append("  \(c.name): \(c.status)") }
        lines.append("")
        lines.append("Library: \(self.library.commands.count) commands, \(self.library.decks.count) decks, \(self.library.packs.count) packs, \(self.library.triggers.count) triggers")
        for e in self.library.loadErrors { lines.append("  Unreadable: \(e.url.lastPathComponent): \(e.message)") }
        for daw in dawVersions { lines.append("\(daw.name) \(daw.version)") }
        lines.append("")
        lines.append("Recent failures")
        for r in self.runs.filter({ $0.status == .failed }).prefix(10) {
            lines.append("  \(r.startedAt.formatted()) \(r.commandName): \(r.headline). \(r.failure?.message ?? "")")
        }
        lines.append("")
        lines.append("No command contents, names of people or file paths beyond the above are included.")
        return lines.joined(separator: "\n")
    }
}
