import Foundation

/// macOS ties a privacy permission to the app's signature. After an update or a rebuild signed only for
/// this Mac, System Settings can show SonicFlow switched on while macOS no longer honours it. Resetting
/// the entry with `tccutil` and asking again fixes it. This holds the rules; the Mac side runs the tool.
public enum PermissionReset {
    /// Seconds a permission may stay off after SonicFlow asked for it before setup suggests a reset.
    public static let waitSeconds: TimeInterval = 10

    public static let tool = "/usr/bin/tccutil"

    /// The TCC service name for a permission, or nil when there's nothing to reset.
    public static func service(for permission: String) -> String? {
        switch permission {
        case "accessibility": return "Accessibility"
        case "inputMonitoring": return "ListenEvent"
        case "screenRecording": return "ScreenCapture"
        default: return nil
        }
    }

    /// Arguments for `tccutil`: reset only this app's entry, never every app's.
    public static func arguments(permission: String, bundleID: String) -> [String]? {
        let id = bundleID.trimmingCharacters(in: .whitespaces)
        guard let service = service(for: permission), !id.isEmpty, !id.contains(" ") else { return nil }
        return ["reset", service, id]
    }

    /// The same, as a line to paste into Terminal.
    public static func commandLine(permission: String, bundleID: String) -> String? {
        arguments(permission: permission, bundleID: bundleID).map { ([tool.split(separator: "/").last.map(String.init) ?? tool] + $0).joined(separator: " ") }
    }

    /// True once a permission asked for at `askedAt` is still off `waitSeconds` later.
    public static func looksStale(askedAt: Date?, now: Date, granted: Bool) -> Bool {
        guard !granted, let askedAt else { return false }
        return now.timeIntervalSince(askedAt) >= waitSeconds
    }
}
