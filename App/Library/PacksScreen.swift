import SwiftUI
import AppKit
import Engine
import Core

/// Packs: what's installed, with an update badge when the index has a newer version and what changed, and the
/// pack index to browse, in place rather than in a sheet.
struct PacksScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var expanded: Set<String> = []
    @State private var updating: String?
    @State private var error: String?

    var installed: [(id: String, manifest: PackManifest, url: URL)] {
        model.library.packs.map { (id: $0.key, manifest: $0.value.manifest, url: $0.value.url) }
            .sorted { $0.manifest.name.lowercased() < $1.manifest.name.lowercased() }
    }

    var body: some View {
        let _ = model.libraryVersion
        Page(eyebrow: nil, title: "Packs", art: .package, subtitle: Screen.packs.purpose) {
            EmptyView()
        } content: {
            Card {
                HStack {
                    SectionTitle("Installed", art: .library)
                    Tag("\(installed.count)")
                    if model.packUpdates > 0 { Tag("\(model.packUpdates) update\(model.packUpdates == 1 ? "" : "s")", .accent) }
                    Spacer()
                }
                if installed.isEmpty {
                    Muted("No packs yet. Setup installs your DAW's starter pack, or get one below.", size: 13)
                }
                if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
                ForEach(Array(installed.enumerated()), id: \.element.id) { i, pack in
                    packRow(pack, divider: i > 0)
                }
            }
            Card {
                SectionTitle("Get packs", art: .outbox)
                PackBrowser(inline: true)
            }
        }
    }

    @ViewBuilder func packRow(_ pack: (id: String, manifest: PackManifest, url: URL), divider: Bool) -> some View {
        let m = pack.manifest
        let commands = model.library.commands.values.filter { if case .pack(let id) = $0.layer { return id == pack.id }; return false }.count
        let entry = model.packIndex?.packs.first { $0.id == pack.id }
        let status = entry.map { PackIndex.status(of: $0, installed: [pack.id: m.version]) }
        Row(divider: divider) {
            AppIcon(bundleID: m.app, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(m.name).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                    Tag("v\(m.version)")
                    if let app = m.app { Tag(AppNames.display(app)) }
                    Tag("\(commands) command\(commands == 1 ? "" : "s")")
                }
                if let d = m.description { Muted(d, size: 13).lineLimit(2) }
                if case .update(let from)? = status, let entry {
                    Text("Version \(entry.version) is out (you have \(from))." + (entry.whatsNew.map { " " + $0.notes.joined(separator: " ") } ?? ""))
                        .font(p.ui(12)).foregroundStyle(p.text).lineLimit(3)
                }
                if let changes = m.changes, !changes.isEmpty {
                    DisclosureGroup("What's changed", isExpanded: Binding(get: { expanded.contains(pack.id) },
                                                                          set: { if $0 { expanded.insert(pack.id) } else { expanded.remove(pack.id) } })) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(changes.prefix(5).enumerated()), id: \.offset) { _, c in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text([c.version, c.date].compactMap { $0 }.joined(separator: " · ")).font(p.mono(11)).foregroundStyle(p.muted)
                                    Text(c.notes.joined(separator: " ")).font(p.ui(12)).foregroundStyle(p.text).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }.padding(.top, 4)
                    }
                    .disclosureGroupStyle(PBDisclosure())
                    .font(p.ui(12)).foregroundStyle(p.muted)
                }
            }
            Spacer()
            if case .update? = status, let entry {
                Button(updating == pack.id ? "Downloading…" : "Update") { update(entry) }.buttonStyle(.pbPrimary).disabled(updating != nil)
            }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([pack.url]) }.buttonStyle(.pb)
        }
    }

    /// Downloads the newer version and opens the usual pack review, which shows what changed before anything is replaced.
    func update(_ entry: PackIndex.Entry) {
        let address = model.prefs.packIndexURL ?? AppInfo.packIndexURL
        let indexURL = address.hasPrefix("/") || address.hasPrefix("~") ? URL(fileURLWithPath: (address as NSString).expandingTildeInPath) : URL(string: address)
        guard let indexURL else { return }
        updating = entry.id; error = nil
        Task {
            do {
                let file = try await PackIndexClient.download(entry, indexURL: indexURL)
                await MainActor.run { updating = nil; model.pendingOpen = file }
            } catch {
                await MainActor.run { self.error = "\(error)"; updating = nil }
            }
        }
    }
}
