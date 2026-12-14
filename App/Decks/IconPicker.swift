import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Engine

/// A key's icon: type a name, or choose a symbol, an emoji, or a picture pasted, taken from an app or chosen from a file.
/// Pictures are kept in the library's personal/icons folder, so they sync with it and phones can show them.
struct IconField: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var icon: String?
    var placeholder = "sf:mic, an emoji, or a file path"
    @State private var open = false

    var body: some View {
        HStack(spacing: 6) {
            Button { open = true } label: {
                Group {
                    if let icon, !icon.isEmpty { DeckIcon(name: icon, base: model.library.root, size: 20).foregroundStyle(p.text) }
                    else { Image(systemName: "photo").foregroundStyle(p.muted) }
                }
                .frame(width: 40, height: 40)
                .background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
                .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.border))
            }
            .buttonStyle(.plain).help("Choose an icon").accessibilityLabel("Choose an icon")
            .popover(isPresented: $open) { IconPicker(icon: $icon, done: { open = false }) }
            PBTextField(placeholder, text: Binding(get: { icon ?? "" }, set: { icon = $0.isEmpty ? nil : $0 }), mono: true)
        }
    }
}

struct IconPicker: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var icon: String?
    var done: () -> Void
    @State private var tab: Tab = .symbols
    @State private var query = ""
    @State private var problem: String?

    enum Tab: String, CaseIterable { case symbols = "Symbols", emoji = "Emoji", picture = "Picture" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Kind", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden()
            switch tab {
            case .symbols: symbols
            case .emoji: grid(SFSymbols.emoji.map { Pick(value: $0, help: $0) })
            case .picture: picture
            }
            if let problem { Text(problem).font(p.ui(12)).foregroundStyle(p.error).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if icon != nil { Button("No icon") { icon = nil; done() }.buttonStyle(.pbSmall) }
                Spacer()
                Button("Done") { done() }.buttonStyle(.pbSmall)
            }
        }
        .padding(12).frame(width: 360).background(p.background)
    }

    var symbols: some View {
        VStack(alignment: .leading, spacing: 8) {
            PBTextField("Search symbols", text: $query)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if query.isEmpty {
                        ForEach(SFSymbols.groups, id: \.name) { g in
                            MonoLabel(g.name)
                            grid(g.symbols.map { Pick(value: "sf:" + $0, help: $0) }, scrolls: false)
                        }
                    } else {
                        let q = query.lowercased().replacingOccurrences(of: " ", with: ".")
                        let hits = SFSymbols.known.filter { $0.contains(q) }.sorted()
                        if hits.isEmpty {
                            Muted("No symbol has \u{201C}\(query)\u{201D} in its name. Any SF Symbol works: type sf: and its name in the field.", size: 12)
                        } else { grid(hits.map { Pick(value: "sf:" + $0, help: $0) }, scrolls: false) }
                    }
                }
            }.frame(height: 280)
        }
    }

    /// An icon to pick: the key's icon value, and its name for help and VoiceOver.
    struct Pick: Hashable { var value: String; var help: String }

    func grid(_ items: [Pick], scrolls: Bool = true) -> some View {
        let g = LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 6), count: 7), spacing: 6) {
            ForEach(items, id: \.value) { item in
                let value = item.value, help = item.help
                Button { icon = value; problem = nil; done() } label: {
                    DeckIcon(name: value, base: nil, size: 20).foregroundStyle(p.text)
                        .frame(width: 40, height: 40)
                        .background(icon == value ? p.accent.opacity(0.18) : p.surface, in: RoundedRectangle(cornerRadius: p.radius))
                        .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(icon == value ? p.accent : p.border))
                }
                .buttonStyle(.plain).help(help).accessibilityLabel(help)
            }
        }
        return Group { if scrolls { ScrollView { g }.frame(height: 280) } else { g } }
    }

    var picture: some View {
        VStack(alignment: .leading, spacing: 8) {
            Muted("Pictures are made 144 pixels square and kept in your library's personal/icons folder, so phones show them too.", size: 12)
            Button { use(NSImage(pasteboard: .general), name: "pasted") } label: { Label("Paste picture", systemImage: "doc.on.clipboard") }
                .buttonStyle(.pb).disabled(!NSImage.canInit(with: .general))
            Button { fromApp() } label: { Label("Icon of an app\u{2026}", systemImage: "app") }.buttonStyle(.pb)
            Button { fromFile() } label: { Label("Picture file\u{2026}", systemImage: "photo") }.buttonStyle(.pb)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func fromApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.message = "Choose an app to use its icon."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(NSWorkspace.shared.icon(forFile: url.path), name: url.deletingPathExtension().lastPathComponent)
    }

    func fromFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a picture for the key."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(NSImage(contentsOf: url), name: url.deletingPathExtension().lastPathComponent)
    }

    func use(_ image: NSImage?, name: String) {
        guard let image, let png = Self.png(image, side: 144) else { problem = "That isn't a picture SonicFlow can read."; return }
        do { icon = try model.library.addIcon(png, name: name); problem = nil; done() }
        catch { problem = error.localizedDescription }
    }

    /// The image drawn into a square of `side` pixels, keeping its shape, as PNG.
    static func png(_ image: NSImage, side: Int) -> Data? {
        guard image.size.width > 0, image.size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        rep.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let s = CGFloat(side), scale = min(s / image.size.width, s / image.size.height)
        let w = image.size.width * scale, h = image.size.height * scale
        image.draw(in: NSRect(x: (s - w) / 2, y: (s - h) / 2, width: w, height: h), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
