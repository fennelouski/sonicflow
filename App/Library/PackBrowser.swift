import SwiftUI
import Engine
import Core

/// Library > Browse packs: reads a pack index, downloads a pack, checks it against the index and opens the usual pack review.
struct PackBrowser: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    @State private var address = ""
    @State private var index: PackIndex?
    @State private var loadedFrom: URL?
    @State private var error: String?
    @State private var loading = false
    @State private var query = ""
    @State private var tag: String?
    @State private var downloading: String?
    @State private var otherIndex = false
    /// Shown inside the Packs screen rather than as a sheet: no title, no Close, and any width.
    var inline = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !inline { PageTitle(eyebrow: "Packs", title: "Browse packs") }
            Muted("\(AppInfo.displayName) downloads the pack you pick, checks it matches the index, and shows you what's inside before anything is installed.", size: 13)
            // Most people use the website's index; another address is one click away.
            DisclosureGroup("Use another index", isExpanded: $otherIndex) {
                Muted("A pack index is one file anyone can publish: a studio's, a school's, or a folder on this Mac.", size: 12)
                HStack {
                    PBTextField("Index address", text: $address, mono: true).named("Pack index address")
                    Button(loading ? "Loading…" : "Load") { load(asked: true) }.buttonStyle(.pb).disabled(loading)
                    if address != AppInfo.packIndexURL { Button("Back to the website's") { address = AppInfo.packIndexURL; load(asked: true) }.buttonStyle(.pb) }
                }
            }
            .disclosureGroupStyle(PBDisclosure())
            .font(p.ui(13)).foregroundStyle(p.muted)
            if let error { Text(error).font(p.ui(13)).foregroundStyle(p.error) }
            if loading, index == nil { Muted("Loading the list of packs…", size: 13) }
            if let index {
                PBTextField("Search packs", text: $query)
                if !index.tags.isEmpty {
                    // Tags as filters: one at a time, click again to clear.
                    FlowRows(spacing: 6) {
                        ForEach(index.tags.prefix(16), id: \.tag) { t in
                            Button { tag = tag == t.tag ? nil : t.tag } label: {
                                Tag("\(t.tag) \(t.count)", tag == t.tag ? .accent : .plain)
                            }
                            .buttonStyle(.pbPlain)
                            .help(tag == t.tag ? "Show every pack" : "Only packs tagged \(t.tag)")
                        }
                    }
                }
                let installed = model.library.packs.mapValues(\.manifest.version)
                let hits = index.search(query, tag: tag)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(hits) { e in row(e, status: PackIndex.status(of: e, installed: installed)) }
                        if hits.isEmpty { Muted("No packs match.", size: 13).padding(.vertical, 16) }
                    }
                }
                .frame(minHeight: 220, maxHeight: inline ? .infinity : 360)
            }
            if !inline { HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(.pb) } }
        }
        .padding(inline ? 0 : 28).frame(width: inline ? nil : 640).background(inline ? .clear : p.background)
        .onAppear {
            address = model.prefs.packIndexURL ?? AppInfo.packIndexURL
            otherIndex = address != AppInfo.packIndexURL
            load()
        }
    }

    func row(_ e: PackIndex.Entry, status: PackIndex.Status) -> some View {
        Row {
            AppIcon(bundleID: e.app, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.name).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                if let d = e.description { Text(d).font(p.ui(13)).foregroundStyle(p.muted).lineLimit(2) }
                if case .update(let from) = status, let n = e.whatsNew {
                    Text("New in \(n.version) (you have \(from)): " + n.notes.joined(separator: " ")).font(p.ui(12)).foregroundStyle(p.text).lineLimit(3)
                }
                HStack(spacing: 6) {
                    Tag("v\(e.version)")
                    if let a = e.author { Tag(a) }
                    if let app = e.app { Tag(AppNames.display(app)) }
                    Tag("\(e.commands) command\(e.commands == 1 ? "" : "s")")
                    ForEach(e.permissions, id: \.self) { Tag($0, .accent) }
                    if let tags = e.tags, !tags.isEmpty {
                        Text(tags.prefix(4).map { "#" + $0 }.joined(separator: " ")).font(p.mono(11)).foregroundStyle(p.muted).lineLimit(1)
                    }
                }
            }
            Spacer()
            switch status {
            case .installed: Tag("Installed", .ok)
            case .notInstalled, .update:
                Button(downloading == e.id ? "Downloading…" : (status == .notInstalled ? "Get" : "Update")) { get(e) }
                    .buttonStyle(.pbPrimary).disabled(downloading != nil)
            }
        }
    }

    var indexURL: URL? {
        let a = address.trimmingCharacters(in: .whitespaces)
        if a.hasPrefix("/") || a.hasPrefix("~") { return URL(fileURLWithPath: (a as NSString).expandingTildeInPath) }
        return URL(string: a)
    }

    /// `asked` when a person pressed Load: the list can come back the same, so it says that it did.
    func load(asked: Bool = false) {
        guard let url = indexURL else { error = "That isn't an address."; return }
        loading = true; error = nil
        Task {
            do {
                let i = try await PackIndexClient.fetch(url)
                await MainActor.run {
                    index = i; loadedFrom = url; loading = false; model.packIndex = i
                    model.prefs.packIndexURL = address == AppInfo.packIndexURL ? nil : address
                    if asked { model.did("Loaded \(i.packs.count) pack\(i.packs.count == 1 ? "" : "s")") }
                }
            } catch {
                await MainActor.run { self.error = "\(error)"; index = nil; loading = false }
            }
        }
    }

    func get(_ e: PackIndex.Entry) {
        guard let url = loadedFrom else { return }
        downloading = e.id; error = nil
        Task {
            do {
                let file = try await PackIndexClient.download(e, indexURL: url)
                await MainActor.run {
                    downloading = nil
                    if inline {
                        model.pendingOpen = file
                    } else {
                        dismiss()
                        // Opens the pack review once this sheet has closed.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.pendingOpen = file }
                    }
                }
            } catch {
                await MainActor.run { self.error = "\(error)"; downloading = nil }
            }
        }
    }
}
