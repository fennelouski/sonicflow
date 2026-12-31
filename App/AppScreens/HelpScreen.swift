import SwiftUI
import AppKit
import Engine

/// Help articles ship in the app bundle as Markdown (Resources/Docs), the same files as the repository's docs folder.
enum Docs {
    struct Article: Identifiable, Hashable {
        var id: String { file }
        var file: String
        var title: String
        var summary: String
    }

    static let guides: [Article] = [
        Article(file: "user-guide", title: "User guide", summary: "Macros, decks, triggers and surfaces."),
        Article(file: "getting-started-pro-tools", title: "Getting started with Pro Tools", summary: "The settings the starter pack expects, and five commands to try."),
        Article(file: "getting-started-logic", title: "Getting started with Logic Pro", summary: "The settings the starter pack expects, and five commands to try."),
        Article(file: "getting-started-live", title: "Getting started with Ableton Live", summary: "The settings the starter pack expects, AbletonOSC, and five commands to try."),
        Article(file: "known-issues", title: "Requirements and known issues", summary: "What it needs, permissions, and fixes for common problems."),
        Article(file: "compatibility", title: "Compatibility", summary: "Which apps each pack drives, and the renamed labels it knows."),
        Article(file: "migration", title: "Migration guide", summary: "Bring over AppleScripts and rebuild your decks."),
        Article(file: "script-api", title: "Script API reference", summary: "Every action, with examples."),
        Article(file: "soundflow-scripts", title: "SoundFlow scripts", summary: "Run your SoundFlow scripts, and what isn't supported yet."),
        Article(file: "ai-agents", title: "Write commands with an AI agent", summary: "Let Claude Code or Cursor read, write and dry-run your commands."),
        Article(file: "packs", title: "Making packs", summary: "Bundle commands, decks and icons to share."),
        Article(file: "themes", title: "Themes and brand kits", summary: "Restyle the app for yourself or your studio."),
        Article(file: "shortcuts", title: "Keyboard shortcuts", summary: "Palette, panic key and editor shortcuts."),
    ]

    static var folder: URL? {
        if let u = Bundle.main.resourceURL?.appendingPathComponent("Docs"), FileManager.default.fileExists(atPath: u.path) { return u }
        // Running from a source checkout.
        var dir = Bundle.main.bundleURL
        for _ in 0..<6 {
            let d = dir.appendingPathComponent("docs")
            if FileManager.default.fileExists(atPath: d.appendingPathComponent("user-guide.md").path) { return d }
            dir.deleteLastPathComponent()
        }
        return nil
    }

    static func text(_ file: String) -> String? {
        guard let url = folder?.appendingPathComponent(file + ".md") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// Paragraph-level hits for a search, across every article.
    static func search(_ query: String) -> [(Article, String)] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var out: [(Article, String)] = []
        for a in guides {
            guard let t = text(a.file) else { continue }
            for para in t.components(separatedBy: "\n\n") where para.localizedCaseInsensitiveContains(q) {
                out.append((a, para.trimmingCharacters(in: .whitespacesAndNewlines)))
                if out.count > 40 { return out }
            }
        }
        return out
    }
}

struct HelpScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.openWindow) var openWindow
    @Environment(\.palette) var p
    @State private var query = ""
    @State private var showTour = false

    var body: some View {
        if let topic = model.helpTopic {
            ArticleView(file: topic) { model.helpTopic = nil }
        } else {
            Page(eyebrow: nil, title: "Help", art: .idea, subtitle: Screen.help.purpose) {
                HStack {
                    PBTextField("Search help", text: $query).frame(width: 280)
                }
            } content: {
                if !query.isEmpty { results } else { home }
            }
            .sheet(isPresented: $showTour) {
                VStack { TourStep(done: { showTour = false }) }.padding(28).frame(width: 640).background(p.background)
            }
        }
    }

    var results: some View {
        let hits = Docs.search(query)
        return VStack(alignment: .leading, spacing: 0) {
            if hits.isEmpty { Row { Muted("Nothing found for \u{201C}\(query)\u{201D}. Try fewer words.") } }
            ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in
                Button { model.helpTopic = hit.0.file } label: {
                    Row {
                        VStack(alignment: .leading, spacing: 4) {
                            GroupLabel(hit.0.title)
                            Text(hit.1.replacingOccurrences(of: "#", with: "").prefix(240)).font(p.ui(14)).foregroundStyle(p.text).lineLimit(3)
                        }
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.pbPlain)
            }
        }
    }

    var home: some View {
        VStack(alignment: .leading, spacing: 20) {
            GetStartedCard()
            Card {
                HStack { SectionTitle("Describe what you want to automate", art: .robot); Tag("Later version") }
                Muted("The assistant builds a command from plain language, or finishes a script you started. It runs on this Mac.", size: 13)
                HStack {
                    PBTextField("Describe a workflow", text: .constant("")).disabled(true)
                    Button("Build it") {}.buttonStyle(.pbPrimary).disabled(true)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
                guide("Guided tour", "Build and run your first macro in two minutes.", .compass) { showTour = true }
                ForEach(Docs.guides.filter { $0.file != "shortcuts" }) { a in
                    guide(a.title, a.summary, Self.art(a.file)) { model.helpTopic = a.file }
                }
            }
            HStack(alignment: .top, spacing: 16) {
                Card {
                    SectionTitle("Community", art: .speech)
                    Muted("Ask a question on GitHub Discussions, browse community packs and the compatibility table by DAW version. Links open once the project's public repository is set in the build.", size: 13)
                    if let base = Bundle.main.object(forInfoDictionaryKey: "PBProjectURL") as? String, !base.isEmpty, let url = URL(string: base) {
                        HStack {
                            LinkButton("Discussions") { NSWorkspace.shared.open(url.appendingPathComponent("discussions")) }
                            LinkButton("Community packs") { NSWorkspace.shared.open(url.appendingPathComponent("tree/main/Packs")) }
                        }
                    }
                }
                Card {
                    SectionTitle("Something not working?", art: .toolbox)
                    Muted("Start with the health checks. They catch most permission and connection problems. Or tell us: type it or say it, with screenshots and files.", size: 13)
                    HStack(spacing: 10) {
                        Button("Send feedback") { model.gatherFeedback(); openWindow(id: FeedbackWindow.id) }.buttonStyle(.pbPrimary)
                        Button("Open troubleshooting") { model.screen = .troubleshooting }.buttonStyle(.pb)
                        // Setup again: your DAW, packs, Check my DAW and a first command. Nothing you made is removed.
                        Button("Run setup again") { model.prefs.onboarded = false }.buttonStyle(.pb)
                    }
                }
            }
            HStack {
                LinkButton("Keyboard shortcuts") { model.helpTopic = "shortcuts" }
                Spacer()
                Muted("Version \(AppInfo.version)", size: 13)
            }
        }
    }

    static func art(_ file: String) -> Art {
        switch file {
        case "getting-started-pro-tools": return .fader
        case "getting-started-logic": return .keys
        case "getting-started-live": return .drum
        case "known-issues": return .toolbox
        case "compatibility": return .puzzle
        case "migration": return .truck
        case "script-api": return .memo
        case "soundflow-scripts": return .note
        case "ai-agents": return .robot
        case "packs": return .package
        case "themes": return .palette
        case "shortcuts": return .keyboard
        default: return .book
        }
    }

    func guide(_ title: String, _ summary: String, _ art: Art, _ action: @escaping () -> Void) -> some View {
        Hover { h in
            Button(action: action) {
                HStack(alignment: .top, spacing: 12) {
                    ArtIcon(art, size: 32)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).font(p.ui(15, .semibold)).foregroundStyle(p.text).multilineTextAlignment(.leading)
                        Muted(summary, size: 13).multilineTextAlignment(.leading)
                    }
                }
                .padding(16).frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
                .background(RaisedFill(top: h ? p.raisedTop : p.surfaceTop, fill: h ? p.raised : p.surface, radius: p.cardCorner, lift: .high))
                .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.hairline))
                .contentShape(Rectangle())
            }.buttonStyle(.pbPlain)
        }
    }
}

/// A Markdown article, rendered block by block.
struct ArticleView: View {
    @Environment(\.palette) var p
    let file: String
    var back: () -> Void

    var body: some View {
        let article = Docs.guides.first { $0.file == file }
        Page(eyebrow: "Help", title: article?.title ?? file) {
            Button("Back") { back() }.buttonStyle(.pb)
        } content: {
            if let text = Docs.text(file) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(blocks(text).enumerated()), id: \.offset) { _, b in block(b) }
                }.frame(maxWidth: 760, alignment: .leading).textSelection(.enabled)
            } else {
                Muted("This article isn't in this build.")
            }
        }
    }

    enum Block { case heading(Int, String), code(String), para(String) }

    func blocks(_ text: String) -> [Block] {
        var out: [Block] = []
        var para: [String] = []
        var code: [String]? = nil
        func flush() { if !para.isEmpty { out.append(.para(para.joined(separator: "\n"))); para = [] } }
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("```") {
                if let c = code { out.append(.code(c.joined(separator: "\n"))); code = nil } else { flush(); code = [] }
                continue
            }
            if code != nil { code!.append(line); continue }
            if line.hasPrefix("#") {
                flush()
                let level = line.prefix { $0 == "#" }.count
                if level > 1 || !out.isEmpty { out.append(.heading(level, line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces))) }
            } else if line.trimmingCharacters(in: .whitespaces).isEmpty { flush() } else { para.append(line) }
        }
        flush()
        if let c = code { out.append(.code(c.joined(separator: "\n"))) }
        return out
    }

    @ViewBuilder func block(_ b: Block) -> some View {
        switch b {
        case .heading(let level, let t):
            Text(t).font(p.ui(level <= 2 ? 20 : 16, .semibold)).foregroundStyle(p.text).padding(.top, 8)
        case .code(let c):
            Text(c).font(p.mono(12)).foregroundStyle(p.text).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(p.surface, in: RoundedRectangle(cornerRadius: p.radius))
        case .para(let t):
            Text((try? AttributedString(markdown: t, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(t))
                .font(p.ui(14)).foregroundStyle(p.text).tint(p.accent)
        }
    }
}

/// Six first steps, and three more first for someone coming from SoundFlow, that tick themselves as you do them. Hidden once they're all done, or when you hide it.
struct GetStartedCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        let items = GetStarted.items(model.getStartedFacts)
        let done = items.filter(\.done).count
        if !model.prefs.getStartedHidden && done < items.count {
            Card {
                HStack {
                    SectionTitle("Get started", art: .rocket)
                    Tag("\(done) of \(items.count) done", done > 0 ? .ok : .plain)
                    Spacer()
                    Button("Hide") { model.prefs.getStartedHidden = true }.buttonStyle(.pbSmall)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    Row(divider: i > 0) {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.done ? p.ok : p.muted)
                            .accessibilityLabel(item.done ? "Done" : "Not done")
                        ArtIcon(art(for: item.id), size: 28).saturation(item.done ? 0.3 : 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(p.ui(14, .semibold)).foregroundStyle(item.done ? p.muted : p.text)
                            Muted(item.detail, size: 13)
                        }
                        Spacer()
                        if !item.done, let screen = screen(for: item.id) {
                            Button(item.id == "soundflow-scripts" ? "Paste scripts" : "Open") {
                                if item.id == "soundflow-scripts" { model.pendingSoundFlowImport = true }
                                model.screen = screen
                            }.buttonStyle(.pbSmall)
                        }
                    }
                }
            }
        }
    }

    func art(for id: String) -> Art {
        switch id {
        case "run": return .rocket
        case "command": return .wand
        case "soundflow-scripts": return .truck
        case "device", "soundflow-deck": return .decks
        case "shortcut", "soundflow-keys": return .keyboard
        case "daw": return .search
        case "surface": return .phone
        default: return .flag
        }
    }

    func screen(for id: String) -> Screen? {
        switch id {
        case "run", "command", "soundflow-scripts": return .library
        case "device", "soundflow-deck": return .connections
        case "shortcut", "soundflow-keys": return .triggers
        case "daw": return .troubleshooting
        case "surface": return .surfaces
        default: return nil
        }
    }
}

