#if os(macOS)
import AppKit
import ApplicationServices
import CoreGraphics
import Engine

/// The engine's link to macOS. The app can replace `promptHandler` with its own sheet.
public final class MacHost: AutomationHost, @unchecked Sendable {
    public typealias PromptHandler = @MainActor (CommandInput, String) async -> JSONValue?

    /// Return nil when the user cancels. Defaults to a plain alert.
    public var promptHandler: PromptHandler = { input, name in await MacHost.alertPrompt(input, commandName: name) }
    /// Per-Mac values such as the room name or bounce folder, from Settings.
    public var variables: () -> [String: JSONValue] = { [:] }
    /// Shows a deck on Stream Decks; set by the app, which owns the devices.
    public var deckHandler: (@MainActor (String, String?) throws -> String)?
    /// Asks a Choose step on a Stream Deck; set by the app. Returns nil when no Stream Deck can show it.
    public var chooserHandler: (@MainActor (String, [String], String?) async throws -> String?)?

    public init() {}

    public func appVersion(_ bundleID: String) -> String? {
        guard let url = MacActions.installedURL(bundleID),
              let info = Bundle(url: url)?.infoDictionary else { return nil }
        return (info["CFBundleShortVersionString"] as? String) ?? (info["CFBundleVersion"] as? String)
    }

    public func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue {
        let handler = promptHandler
        guard let v = await handler(input, commandName) else {
            throw AutomationError.cancelledByUser
        }
        return v
    }

    /// Reading every menu takes a moment, and a dry run of the whole library asks once per shortcut.
    private var shortcutCache: [pid_t: (read: Date, items: [MenuShortcut])] = [:]
    private let shortcutLock = NSLock()

    public func menuShortcuts(app: String) -> [MenuShortcut]? {
        guard AXIsProcessTrusted(), let pid = MacActions.running(app)?.processIdentifier else { return nil }
        if let c = shortcutLock.withLock({ shortcutCache[pid] }), Date().timeIntervalSince(c.read) < 60 { return c.items }
        let items = AXMenu.shortcuts(in: AXNode.app(pid: pid))
        shortcutLock.withLock { shortcutCache[pid] = (Date(), items) }
        return items
    }

    public func releaseHeldInputs() { SyntheticInput.releaseAll() }

    public func chooseOnHardware(prompt: String, options: [String], device: String?) async throws -> String? {
        guard let handler = chooserHandler else { return nil }
        return try await handler(prompt, options, device)
    }

    public func showDeck(_ deck: String, on device: String?) async throws -> String {
        guard let handler = deckHandler else { throw AutomationError.invalidStep("Decks can only be shown from the SonicFlow app.") }
        return try await MainActor.run { try handler(deck, device) }
    }

    public func captureFailureScreenshot(app: String?, to url: URL) -> Bool {
        // Only the app's own window, never the whole screen: the picture goes in the run log, and feedback can attach it.
        guard CGPreflightScreenCaptureAccess(), let app, let pid = MacActions.running(app)?.processIdentifier,
              let id = Self.frontWindowID(pid: pid) else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-o", "-l", String(id), url.path]
        do { try p.run(); p.waitUntilExit() } catch { return false }
        return p.terminationStatus == 0 && FileManager.default.fileExists(atPath: url.path)
    }

    static func frontWindowID(pid: pid_t) -> CGWindowID? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        return list.first { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
            .flatMap { $0[kCGWindowNumber as String] as? CGWindowID }
    }

    /// Undo safety: save the session before a command marked destructive.
    public func prepareForDestructiveCommand(app: String?) async {
        guard let app, let running = NSRunningApplication.runningApplications(withBundleIdentifier: app).first else { return }
        running.activate()
        try? await Task.sleep(nanoseconds: 150_000_000)
        // Command-S goes to whichever app is in front, so leave it out if that isn't this one.
        guard MacActions.isInFront(running) else { return }
        try? SyntheticInput.press(KeyChord("s", [.cmd]))
        try? await Task.sleep(nanoseconds: 400_000_000)
    }

    public func machineVariables() -> [String: JSONValue] {
        var v = variables()
        if v["room"] == nil { v["room"] = .string(MachineName.computer) }
        return v
    }

    // MARK: Default prompt

    @MainActor
    public static func alertPrompt(_ input: CommandInput, commandName: String) async -> JSONValue? {
        if input.type == .file {
            let panel = NSOpenPanel()
            panel.canChooseFiles = true; panel.canChooseDirectories = true
            panel.message = "\(commandName): \(input.prompt)"
            panel.prompt = "Choose"
            NSApp.activate()
            guard panel.runModal() == .OK, let url = panel.url else { return nil }
            return .string(url.path)
        }
        let alert = NSAlert()
        // A question of several lines, such as Bounce queue's plan, has its first line as the title.
        let lines = input.prompt.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        alert.messageText = lines[0]
        alert.informativeText = lines.count > 1 ? lines[1] : commandName
        alert.addButton(withTitle: input.type == .bool ? "Yes" : "OK")
        alert.addButton(withTitle: input.type == .bool ? "No" : "Cancel")
        var field: NSTextField?
        var popup: NSPopUpButton?
        switch input.type {
        case .choice:
            let p = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
            p.addItems(withTitles: input.options)
            if let d = input.defaultValue?.stringValue { p.selectItem(withTitle: d) }
            alert.accessoryView = p; popup = p
        case .bool:
            break
        default:
            let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            f.stringValue = input.defaultValue?.stringValue ?? input.defaultValue.map { "\($0)" } ?? ""
            alert.accessoryView = f; field = f
            alert.window.initialFirstResponder = f
        }
        NSApp.activate()
        let response = alert.runModal()
        if input.type == .bool { return .bool(response == .alertFirstButtonReturn) }
        guard response == .alertFirstButtonReturn else { return nil }
        if let popup { return .string(popup.titleOfSelectedItem ?? "") }
        let text = field?.stringValue ?? ""
        if input.type == .number { return Double(text).map(JSONValue.number) ?? .string(text) }
        return .string(text)
    }
}

// MARK: Permissions

/// The permissions the app asks for, each only when it's needed.
public enum Permission: String, CaseIterable, Identifiable, Sendable {
    case accessibility, inputMonitoring, automation, screenRecording
    // No microphone: only Send Feedback records, and it asks when you press Record. Add it here with voice commands.
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .accessibility: return "Accessibility"
        case .inputMonitoring: return "Input Monitoring"
        case .automation: return "Automation"
        case .screenRecording: return "Screen Recording"
        }
    }

    /// Plain reason, shown on the Permissions screen.
    public var reason: String {
        switch self {
        case .accessibility: return "Lets commands click buttons, choose menus and read controls in your apps. Required."
        case .inputMonitoring: return "Lets keyboard shortcuts work in any app."
        case .automation: return "Lets AppleScript steps talk to other apps. Asked the first time a command needs it."
        case .screenRecording: return "Only for image matching, failure screenshots and pictures you add to feedback. Optional."
        }
    }

    public var required: Bool { self == .accessibility }

    public var isGranted: Bool {
        switch self {
        case .accessibility: return AXIsProcessTrusted()
        case .inputMonitoring: return CGPreflightListenEventAccess()
        case .automation: return true // Checked per app, on demand.
        case .screenRecording: return CGPreflightScreenCaptureAccess()
        }
    }

    /// Shows the system prompt where one exists, else opens the right pane in System Settings.
    public func request() {
        switch self {
        case .accessibility:
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        case .inputMonitoring: _ = CGRequestListenEventAccess()
        case .screenRecording: _ = CGRequestScreenCaptureAccess()
        case .automation: openSettings()
        }
    }

    /// Clears this app's entry for the permission with `tccutil`, then asks again. Fixes a permission that
    /// System Settings shows on but macOS no longer honours after an update or a rebuild. Returns false
    /// when there's nothing to reset or the tool failed.
    @discardableResult
    public func resetAndAskAgain() -> Bool {
        guard let id = Bundle.main.bundleIdentifier,
              let args = PermissionReset.arguments(permission: rawValue, bundleID: id) else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: PermissionReset.tool)
        task.arguments = args
        do { try task.run(); task.waitUntilExit() } catch { return false }
        guard task.terminationStatus == 0 else { return false }
        request()
        return true
    }

    public func openSettings() {
        let anchor: String
        switch self {
        case .accessibility: anchor = "Privacy_Accessibility"
        case .inputMonitoring: anchor = "Privacy_ListenEvent"
        case .automation: anchor = "Privacy_Automation"
        case .screenRecording: anchor = "Privacy_ScreenCapture"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") { NSWorkspace.shared.open(url) }
    }

    /// Other System Settings pages SonicFlow points to.
    public enum Page: String, Sendable {
        /// Privacy & Security > Local Network, which phones need to reach the Mac (macOS 15 and later).
        case localNetwork = "com.apple.preference.security?Privacy_LocalNetwork"
        /// General > Login Items, where Elgato's Stream Deck app can be stopped from opening at login.
        case loginItems = "com.apple.LoginItems-Settings.extension"
    }

    public static func open(_ page: Page) {
        if let url = URL(string: "x-apple.systempreferences:" + page.rawValue) { NSWorkspace.shared.open(url) }
    }

    /// Automation permission for one app. Asks if not yet decided.
    public static func automation(for bundleID: String, ask: Bool) -> Bool {
        var target = AEAddressDesc()
        let status: OSStatus = bundleID.withCString { ptr in
            guard AECreateDesc(typeApplicationBundleID, ptr, strlen(ptr), &target) == 0 else { return -1 }
            defer { AEDisposeDesc(&target) }
            return AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, ask)
        }
        return status == 0
    }
}
#endif
