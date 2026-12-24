import SwiftUI
import ServiceManagement
import Engine

/// Opening at login, through macOS's own login items (System Settings > General > Login Items), so the user can
/// see and change it there too. Without it, Stream Decks and phones do nothing after a restart until SonicFlow opens.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    /// macOS sometimes wants the user to approve it in System Settings first.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

/// The open-at-login checkbox, with what went wrong if macOS refused, for setup and Settings.
struct OpenAtLoginRow: View {
    @Environment(\.palette) var p
    @State private var on = LoginItem.isOn
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CheckRow("Open \(AppInfo.displayName) when I log in", isOn: Binding(get: { on }, set: { want in
                do { try LoginItem.set(want); error = nil } catch {
                    self.error = "macOS didn't allow it: \(error.localizedDescription) You can add it in System Settings > General > Login Items."
                }
                on = LoginItem.isOn
            }))
            Muted("\(AppInfo.displayName) stays in the menu bar when you close its window, so your shortcuts, Stream Decks and phones keep working. Quit it from the menu bar icon.", size: 13)
            if LoginItem.needsApproval {
                HStack {
                    Muted("Waiting for your approval in System Settings > General > Login Items.", size: 13)
                    Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.pbSmall)
                }
            }
            if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
        }
    }
}

/// Shown when the app isn't running from an Applications folder, before permissions are asked for.
struct InstallLocationCard: View {
    @Environment(\.palette) var p
    var body: some View {
        if let advice = InstallLocation.advice(InstallLocation.problem(bundlePath: Bundle.main.bundlePath), appName: AppInfo.displayName) {
            Card {
                SectionTitle("Move \(AppInfo.displayName) to Applications first", art: .truck)
                Muted(advice, size: 14)
                HStack {
                    Button("Show the app in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }.buttonStyle(.pb)
                    Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.pb)
                    Spacer()
                }
            }
        }
    }
}
