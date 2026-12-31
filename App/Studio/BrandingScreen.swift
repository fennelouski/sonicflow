import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Engine
import Themes
import Core

/// A brand kit is a folder: brand.json, a logo and a theme. It lives in the team library when there is one,
/// so every Mac picks it up, or next to the personal library otherwise.
enum BrandKits {
    static func folder(_ model: AppModel) -> URL {
        if let team = model.library.teams.first { return model.library.url(for: .team(team.name)).appendingPathComponent("brand", isDirectory: true) }
        return model.library.root.appendingPathComponent("brand", isDirectory: true)
    }

    static func load(_ model: AppModel) -> BrandKit? {
        try? JSONDecoder().decode(BrandKit.self, from: Data(contentsOf: folder(model).appendingPathComponent("brand.json")))
    }

    static func save(_ kit: BrandKit, theme: Theme?, model: AppModel) throws {
        let dir = folder(model)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONEncoder.pretty.encode(kit).write(to: dir.appendingPathComponent("brand.json"), options: .atomic)
        if let theme {
            try JSONEncoder.pretty.encode(theme).write(to: dir.appendingPathComponent("theme.json"), options: .atomic)
            try model.workspace.themes.save(theme)
            model.workspace.themes.reload()
        }
    }

    static func logoURL(_ kit: BrandKit?, _ model: AppModel) -> URL? {
        guard let rel = kit?.logo else { return nil }
        let u = folder(model).appendingPathComponent(rel)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    /// Copies a kit folder in. The kit's theme is imported so it shows up in Settings.
    static func importKit(from dir: URL, model: AppModel) throws {
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("brand.json").path) else {
            throw FormatError.invalid("That folder has no brand.json, so it isn't a brand kit.")
        }
        let dest = folder(model)
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: dir, to: dest)
        let themeURL = dest.appendingPathComponent("theme.json")
        if FileManager.default.fileExists(atPath: themeURL.path) { _ = try model.workspace.themes.importTheme(from: themeURL) }
        model.applyBrandKit()
    }

    static func exportKit(to url: URL, model: AppModel) throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        try FileManager.default.copyItem(at: folder(model), to: url)
    }
}

extension AppModel {
    var brandKit: BrandKit? { BrandKits.load(self) }

    /// Applies a kit's locked theme. Called at launch, after sync, and when a kit is imported.
    func applyBrandKit() {
        guard let kit = brandKit, let id = kit.themeID, workspace.themes.theme(id) != nil else { return }
        if kit.lockTheme || prefs.themeID == ThemeStore.defaultTheme.id { prefs.themeID = id }
    }

    func isLocked(_ key: String) -> Bool { brandKit?.isLocked(key) ?? false && library.teams.first?.role != .admin }
}

struct BrandingScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var kit = BrandKit(displayName: "")
    @State private var accent = ""
    @State private var background = ""
    @State private var text = ""
    @State private var font = "IBM Plex Sans"
    @State private var loaded = false
    @State private var dirty = false

    var canEdit: Bool { model.library.teams.first.map { $0.role == .admin } ?? true }

    /// The theme the kit would ship: the current theme with this kit's colors and font.
    var draftTheme: Theme {
        var t = model.theme
        t.id = "brand-" + slug(kit.displayName.isEmpty ? "studio" : kit.displayName)
        t.name = kit.displayName.isEmpty ? "Studio brand" : kit.displayName
        if Contrast.rgb(accent) != nil { t.dark.accent = norm(accent); t.dark.accentHover = norm(accent) }
        if Contrast.rgb(background) != nil { t.dark.background = norm(background) }
        if Contrast.rgb(text) != nil { t.dark.text = norm(text) }
        t.typography.uiFont = font
        t.mode = .dark
        return t
    }

    var body: some View {
        Page(eyebrow: nil, title: "Branding", art: .palette, subtitle: Screen.branding.purpose) {
            Button("Import kit") { importKit() }.buttonStyle(.pb)
            Button("Export brand kit") { exportKit() }.buttonStyle(.pbPrimary).disabled(BrandKits.load(model) == nil && !dirty)
        } content: {
            if !canEdit { Muted("Only a team admin can change the brand kit.") }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 16) {
                    identity
                    colors
                }.frame(maxWidth: .infinity)
                VStack(spacing: 16) {
                    preview
                    defaults
                }.frame(maxWidth: .infinity)
            }
            .disabled(!canEdit)
            HStack {
                Muted("A kit is a folder. Share it by file, team library or MDM. No rebuild needed.", size: 13)
                Spacer()
                if dirty { Button("Save brand kit") { save() }.buttonStyle(.pbPrimary) }
            }
        }
        .onAppear(perform: load)
        .onChange(of: kit) { if loaded { dirty = true } }
        .onChange(of: accent) { if loaded { dirty = true } }
        .onChange(of: background) { if loaded { dirty = true } }
        .onChange(of: text) { if loaded { dirty = true } }
        .onChange(of: font) { if loaded { dirty = true } }
    }

    var identity: some View {
        Card {
            SectionTitle("Identity", art: .microphone)
            FieldLabel("Display name")
            PBTextField("[STUDIO NAME]", text: $kit.displayName).named("Display name")
            FieldLabel("Logo")
            HStack(spacing: 12) {
                logoView.frame(width: 44, height: 44)
                Button("Choose file") { chooseLogo() }.buttonStyle(.pb)
            }
            Muted("SVG or PNG. Used in the menu bar, windows and surfaces.", size: 13)
            FieldLabel("Welcome message")
            PBTextField("Shown to new members first", text: Binding(get: { kit.welcomeText ?? "" }, set: { kit.welcomeText = $0.isEmpty ? nil : $0 })).named("Welcome message")
            FieldLabel("Support contact")
            PBTextField("Name or email for help", text: Binding(get: { kit.supportContact ?? "" }, set: { kit.supportContact = $0.isEmpty ? nil : $0 })).named("Support contact")
        }
    }

    @ViewBuilder var logoView: some View {
        if let url = BrandKits.logoURL(kit, model), let img = NSImage(contentsOf: url) {
            Image(nsImage: img).resizable().scaledToFit()
        } else {
            RoundedRectangle(cornerRadius: p.radius).fill(p.background).overlay(Image(systemName: "photo").font(.system(size: 14)).foregroundStyle(p.muted).accessibilityLabel("No logo"))
        }
    }

    var colors: some View {
        let warnings = Contrast.check(draftTheme.dark, name: "dark")
        return Card {
            SectionTitle("Colors and type", art: .palette)
            colorField("Accent", $accent)
            colorField("Background", $background)
            colorField("Text", $text)
            FieldLabel("Typeface")
            ChoiceRow(options: ["IBM Plex Sans", "System"], selection: $font) { $0 == "System" ? "System font" : $0 }
            Button("Upload a font") { uploadFont() }.buttonStyle(.pbSmall)
            HStack {
                FieldLabel("Contrast")
                if warnings.isEmpty { Tag("AA pass", .ok) } else { Tag("\(warnings.count) below AA", .error) }
                Muted("Checked on every color pair", size: 13)
            }
            ForEach(warnings) { w in Text(w.message).font(p.ui(13)).foregroundStyle(p.error) }
        }
    }

    func colorField(_ label: String, _ value: Binding<String>) -> some View {
        HStack(spacing: 10) {
            FieldLabel(label).frame(width: 90, alignment: .leading)
            ColorDot(label, color: Binding(get: { Color(hex: norm(value.wrappedValue)) }, set: { value.wrappedValue = hex($0) }))
            PBTextField("F2A93B", text: Binding(get: { value.wrappedValue.replacingOccurrences(of: "#", with: "") }, set: { value.wrappedValue = $0 }), mono: true).named(label)
                .frame(width: 130)
        }
    }

    static let previewKeys = [(label: "Record", icon: "record.circle"), (label: "Bounce", icon: "waveform"), (label: "Print", icon: "doc.on.doc"),
                              (label: "Upload", icon: "square.and.arrow.up"), (label: "Mix", icon: "slider.vertical.3"),
                              (label: "Stems", icon: "square.stack.3d.up"), (label: "Notes", icon: "pencil"), (label: "Save", icon: "square.and.arrow.down")]

    var preview: some View {
        let theme = draftTheme
        let pal = Palette(theme: theme, darkAppearance: true)
        return Card {
            HStack { SectionTitle("Live preview", art: .decks); Spacer(); Tag("\(model.prefs.design.title) design") }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    logoView.frame(width: 22, height: 22)
                    Text("\(kit.displayName.isEmpty ? "[STUDIO NAME]" : kit.displayName) Control").font(pal.ui(14, .bold)).foregroundStyle(pal.text)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(Self.previewKeys, id: \.label) { l, icon in
                        VStack(spacing: 5) {
                            // As on a deck: a key with a color of its own has a plain icon.
                            if l == "Record" { Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(height: 26) } else { IconTile(symbol: icon, size: 26) }
                            Text(l).font(pal.ui(12, .semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 66)
                            .foregroundStyle(l == "Record" ? pal.onAccent : pal.text)
                            .background(KeyCapFill(color: l == "Record" ? pal.accent : nil, icon: "sf:" + icon, radius: pal.radius))
                            .overlay(RoundedRectangle(cornerRadius: pal.radius).strokeBorder(pal.isDark ? .clear : pal.border))
                    }
                }
            }
            .padding(16).background(pal.background, in: RoundedRectangle(cornerRadius: p.cardCorner))
            .environment(\.palette, pal)
        }
    }

    var defaults: some View {
        Card {
            SectionTitle("Defaults and locks", art: .lock)
            CheckRow("Install company decks on first run", isOn: $kit.installDecksOnFirstRun)
            CheckRow("Lock theme so members can't change it", isOn: $kit.lockTheme)
            CheckRow("Lock team triggers", isOn: lockBinding("triggers.team"))
            CheckRow("Hide the community pack index", isOn: $kit.hideCommunityIndex)
            FieldLabel("Address for phones and tablets")
            PBTextField("control.local", text: Binding(get: { kit.surfaceHost ?? "" }, set: { kit.surfaceHost = $0.isEmpty ? nil : $0 }), mono: true).named("Address for phones and tablets")
        }
    }

    func lockBinding(_ key: String) -> Binding<Bool> {
        Binding(get: { kit.locks.contains(key) }, set: { on in
            kit.locks.removeAll { $0 == key }
            if on { kit.locks.append(key) }
        })
    }

    // MARK: Actions

    func load() {
        let t = model.theme
        if let k = BrandKits.load(model) { kit = k } else { kit = BrandKit(displayName: model.library.teams.first?.name ?? "") }
        accent = t.dark.accent; background = t.dark.background; text = t.dark.text; font = t.typography.uiFont == "System" ? "System" : "IBM Plex Sans"
        DispatchQueue.main.async { loaded = true; dirty = false }
    }

    func save() {
        let theme = draftTheme
        kit.themeID = theme.id
        do {
            try BrandKits.save(kit, theme: theme, model: model)
            model.prefs.themeID = theme.id
            dirty = false
            model.did("Saved the brand kit")
        } catch { model.toast = "Couldn't save the brand kit: \(error.localizedDescription)" }
    }

    func chooseLogo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.svg, .png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let dir = BrandKits.folder(model)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = "logo." + url.pathExtension.lowercased()
        let dest = dir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.copyItem(at: url, to: dest); kit.logo = name; model.did("Added the logo", .added) } catch { model.toast = "Couldn't copy the logo." }
    }

    func uploadFont() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.font]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let dir = BrandKits.folder(model).appendingPathComponent("fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.copyItem(at: url, to: dest) } catch { model.toast = "Couldn't copy the font: \(error.localizedDescription)"; return }
        CTFontManagerRegisterFontsForURL(dest as CFURL, .process, nil)
        if let descs = CTFontManagerCreateFontDescriptorsFromURL(dest as CFURL) as? [CTFontDescriptor],
           let family = descs.first.flatMap({ CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }) {
            font = family
            model.did("Added \(family)", .added)
        } else {
            model.toast = "Couldn't read a font in \(url.lastPathComponent)."
        }
    }

    func importKit() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.message = "Choose a brand kit folder."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try BrandKits.importKit(from: url, model: model); load(); model.did("Imported the brand kit", .added) }
        catch { model.toast = (error as? LocalizedError)?.errorDescription ?? "\(error)" }
    }

    func exportKit() {
        if dirty { save() }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(kit.displayName.isEmpty ? "Studio" : kit.displayName) brand kit"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try BrandKits.exportKit(to: url, model: model); model.did("Exported the brand kit") }
        catch { model.toast = "Couldn't export: \(error.localizedDescription)" }
    }

    // MARK: Helpers

    func norm(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces).uppercased()
        return t.hasPrefix("#") ? t : "#" + t
    }

    func hex(_ c: Color) -> String {
        let ns = NSColor(c).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int(ns.redComponent * 255), Int(ns.greenComponent * 255), Int(ns.blueComponent * 255))
    }

    func slug(_ s: String) -> String {
        s.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { $0.append($1) }
    }
}
