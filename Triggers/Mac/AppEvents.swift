#if os(macOS)
import AppKit
import ApplicationServices
import Engine

/// Feeds app launches, quits and activations from NSWorkspace into the router, and polls the window
/// lists of apps that window triggers watch. Window titles need Accessibility permission.
public final class AppEventMonitor: @unchecked Sendable {
    public let router: TriggerRouter
    private let windows = WindowTracker()
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    public init(router: TriggerRouter) { self.router = router }

    public func start(windowPollInterval: TimeInterval = 1) {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        let pairs: [(Notification.Name, AppEventInput.Kind)] = [
            (NSWorkspace.didLaunchApplicationNotification, .launched),
            (NSWorkspace.didTerminateApplicationNotification, .quit),
            (NSWorkspace.didActivateApplicationNotification, .activated),
        ]
        for (name, kind) in pairs {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundle = app.bundleIdentifier else { return }
                // Every version of a family (such as iZotope RX) is one app to triggers.
                let id = AppFamily.canonical(bundle)
                if kind == .quit { self.windows.forget(bundleID: id) }
                self.router.handle(.app(kind: kind, bundleID: id, windowTitle: nil))
            })
        }
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.router.handle(.system(kind: .wake, device: nil, name: nil))
        })
        timer = Timer.scheduledTimer(withTimeInterval: windowPollInterval, repeats: true) { [weak self] _ in self?.pollWindows() }
    }

    public func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        timer?.invalidate(); timer = nil
    }

    func pollWindows() {
        let apps = router.watchedWindowApps
        guard !apps.isEmpty, AXIsProcessTrusted() else { return }
        for id in apps {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { continue }
            let titles = Self.windowTitles(pid: app.processIdentifier)
            for event in windows.update(bundleID: id, titles: titles) { router.handle(event) }
        }
    }

    static func windowTitles(pid: pid_t) -> [String] {
        let ax = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(ax, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return [] }
        return list.compactMap { w in
            var t: CFTypeRef?
            guard AXUIElementCopyAttributeValue(w, kAXTitleAttribute as CFString, &t) == .success else { return nil }
            return t as? String
        }
    }
}
#endif
