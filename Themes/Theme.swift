import Foundation
import Engine

/// The four interface designs. A design changes layout, density and visual style together.
public enum Design: String, Codable, CaseIterable, Sendable, Identifiable {
    case console, studio, minimal, touch
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
    public var summary: String {
        switch self {
        case .console: return "A hardware feel. Decks up front."
        case .studio: return "Three columns. Built for editing commands."
        case .minimal: return "Menu bar and a search palette. Nothing else."
        case .touch: return "Big controls for touchscreens and tablets."
        }
    }
}

/// Every visual choice in the app, stored in one JSON file so a person or a company can restyle the whole
/// product and share that style as a file.
public struct Theme: Codable, Hashable, Sendable, Identifiable {
    public enum Mode: String, Codable, CaseIterable, Sendable { case light, dark, auto }
    public enum Density: String, Codable, CaseIterable, Sendable { case compact, regular, roomy }
    public enum ButtonShape: String, Codable, CaseIterable, Sendable { case square, rounded, pill }
    public enum LabelPosition: String, Codable, CaseIterable, Sendable { case below, inside, hidden }

    public struct Palette: Codable, Hashable, Sendable {
        public var background: String
        public var surface: String
        public var sidebar: String
        public var border: String
        public var text: String
        public var textMuted: String
        public var accent: String
        public var accentHover: String
        /// Text drawn on top of the accent color.
        public var onAccent: String
        public var success: String
        public var warning: String
        public var error: String
        public var info: String
        /// Outlines of text fields, checkboxes and choices, which WCAG asks to reach 3:1. Themes without one get it worked out from border and text.
        public var controlBorder: String?

        /// The control outline to draw: the theme's own, or border moved toward text until it reaches 3:1 on background and surface.
        public var effectiveControlBorder: String {
            if let c = controlBorder, Contrast.rgb(c) != nil { return c }
            for step in 0...20 {
                let c = Contrast.mix(border, text, Double(step) / 20)
                if (Contrast.ratio(c, background) ?? 0) >= 3, (Contrast.ratio(c, surface) ?? 0) >= 3 { return c }
            }
            return textMuted
        }

        /// The palette with another accent. On a light palette an accent too pale to read is darkened, keeping its hue, until
        /// it reaches 4.5:1 on every panel; text on the accent is black or white where the palette's own falls short.
        public func with(accent hex: String) -> Palette {
            guard Contrast.rgb(hex) != nil else { return self }
            var p = self
            p.accent = hex
            if (Contrast.luminance(background) ?? 0) > 0.4 {
                let panels = [background, surface, sidebar]
                p.accent = (0...50).lazy.map { Contrast.mix(hex, "#000000", Double($0) / 50) }
                    .first { c in panels.allSatisfy { (Contrast.ratio(c, $0) ?? 0) >= 4.5 } } ?? text
                p.accentHover = Contrast.mix(p.accent, "#000000", 0.2)
            }
            if (Contrast.ratio(onAccent, p.accent) ?? 0) < 4.5 {
                p.onAccent = (Contrast.ratio("#FFFFFF", p.accent) ?? 0) >= (Contrast.ratio("#141517", p.accent) ?? 0) ? "#FFFFFF" : "#141517"
            }
            return p
        }

        /// For macOS's Increase Contrast: outlines as strong as controls', muted text closer to text, and control outlines in muted text.
        public func increasedContrast() -> Palette {
            var p = self
            p.border = effectiveControlBorder
            p.controlBorder = textMuted
            p.textMuted = Contrast.mix(textMuted, text, 0.5)
            return p
        }
    }

    public struct Typography: Codable, Hashable, Sendable {
        public var uiFont: String
        public var monoFont: String
        public var labelFont: String
        /// Base text size in points. The Settings slider runs 12–20.
        public var baseSize: Double
        public var scale: Double
        public var weight: String
    }

    public struct Buttons: Codable, Hashable, Sendable {
        public var shape: ButtonShape
        public var cornerRadius: Double
        public var borderWidth: Double
        public var labelPosition: LabelPosition
        public var iconSize: Double
        public var pressedStyle: String
        public var activeStyle: String
    }

    public struct Layout: Codable, Hashable, Sendable {
        public var showSidebarLabels: Bool
        public var hiddenSidebarSections: [String]
        public var sidebarOrder: [String]
        public var toolbarButtons: [String]
        public var switchDecksWithApp: Bool
    }

    public struct Feedback: Codable, Hashable, Sendable {
        public var clickSounds: Bool
        public var haptics: Bool
    }

    public var schemaVersion: Int = 1
    public var id: String
    public var name: String
    public var design: Design
    public var mode: Mode
    public var dark: Palette
    /// Used when mode is light, or auto in light appearance. Defaults to the dark palette.
    public var light: Palette?
    public var typography: Typography
    public var density: Density
    public var buttons: Buttons
    public var layout: Layout
    public var feedback: Feedback
    /// Optional custom CSS for phone and tablet surfaces, relative to the theme's assets folder.
    public var surfaceCSS: String?

    public func palette(darkAppearance: Bool) -> Palette {
        switch mode {
        case .dark: return dark
        case .light: return light ?? dark
        case .auto: return darkAppearance ? dark : (light ?? dark)
        }
    }

    /// Whether the theme has colors of its own for light mode.
    public var hasLight: Bool { light != nil }

    public mutating func setAccent(_ hex: String) {
        dark = dark.with(accent: hex)
        light = light?.with(accent: hex)
    }

    /// Spacing multiplier for the density setting.
    public var spacing: Double {
        switch density { case .compact: return 0.75; case .regular: return 1; case .roomy: return 1.3 }
    }
    public var effectiveCornerRadius: Double {
        switch buttons.shape { case .square: return 0; case .rounded: return buttons.cornerRadius; case .pill: return 999 }
    }
}

// MARK: Contrast

/// WCAG 2.1 contrast. The app warns when a color pair falls below AA.
public enum Contrast {
    public struct Warning: Hashable, Sendable, Identifiable {
        public var id: String { "\(palette)-\(foregroundName)-\(backgroundName)" }
        public var palette: String
        public var foregroundName: String
        public var backgroundName: String
        public var ratio: Double
        public var required: Double
        public var message: String {
            String(format: "%@ on %@ is %.1f:1. It needs %.1f:1 to pass AA.", foregroundName, backgroundName, ratio, required)
        }
    }

    public static func rgb(_ hex: String) -> (Double, Double, Double)? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6 || s.count == 8, let v = UInt64(s.prefix(6), radix: 16) else { return nil }
        return (Double(v >> 16 & 0xFF) / 255, Double(v >> 8 & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    public static func luminance(_ hex: String) -> Double? {
        guard let (r, g, b) = rgb(hex) else { return nil }
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// a moved toward b by t (0 is a, 1 is b), as #RRGGBB.
    public static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        guard let x = rgb(a), let y = rgb(b) else { return a }
        func c(_ u: Double, _ v: Double) -> Int { Int((u + (v - u) * t) * 255 + 0.5) }
        return String(format: "#%02X%02X%02X", c(x.0, y.0), c(x.1, y.1), c(x.2, y.2))
    }

    public static func ratio(_ a: String, _ b: String) -> Double? {
        guard let la = luminance(a), let lb = luminance(b) else { return nil }
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Checks every pair the UI draws text with.
    public static func check(_ p: Theme.Palette, name: String = "palette") -> [Warning] {
        let pairs: [(String, String, String, String, Double)] = [
            ("Text", p.text, "background", p.background, 4.5),
            ("Text", p.text, "surface", p.surface, 4.5),
            ("Text", p.text, "sidebar", p.sidebar, 4.5),
            ("Muted text", p.textMuted, "background", p.background, 4.5),
            ("Muted text", p.textMuted, "surface", p.surface, 4.5),
            ("Muted text", p.textMuted, "sidebar", p.sidebar, 4.5),
            ("Text on accent", p.onAccent, "accent", p.accent, 4.5),
            ("Accent", p.accent, "background", p.background, 4.5),
            ("Success", p.success, "surface", p.surface, 4.5),
            ("Warning", p.warning, "surface", p.surface, 4.5),
            ("Error", p.error, "surface", p.surface, 4.5),
            ("Info", p.info, "surface", p.surface, 4.5),
            ("Border", p.border, "surface", p.surface, 1.0),
            // WCAG 1.4.11: the outline that shows where a control is.
            ("Control border", p.effectiveControlBorder, "background", p.background, 3.0),
            ("Control border", p.effectiveControlBorder, "surface", p.surface, 3.0),
        ]
        return pairs.compactMap { fgName, fg, bgName, bg, need in
            guard let r = ratio(fg, bg) else {
                return Warning(palette: name, foregroundName: fgName, backgroundName: bgName, ratio: 0, required: need)
            }
            return r + 0.0001 < need ? Warning(palette: name, foregroundName: fgName, backgroundName: bgName, ratio: r, required: need) : nil
        }
    }

    public static func check(_ theme: Theme) -> [Warning] {
        check(theme.dark, name: "Dark") + (theme.light.map { check($0, name: "Light") } ?? [])
    }
}

// MARK: Store

/// Built-in themes plus any in the library's themes folder. Themes import and export as single JSON files.
public final class ThemeStore {
    public let userDirectory: URL
    public private(set) var themes: [Theme] = []

    public init(userDirectory: URL) {
        self.userDirectory = userDirectory
        reload()
    }

    public static var builtins: [Theme] {
        guard let dir = ThemeResources.bundle.url(forResource: "Builtin", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { try? JSONDecoder().decode(Theme.self, from: Data(contentsOf: $0)) }
    }

    public static var defaultTheme: Theme { builtins.first { $0.id == "console-amber" } ?? builtins[0] }

    public func reload() {
        var all = Self.builtins
        let files = (try? FileManager.default.contentsOfDirectory(at: userDirectory, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.pathExtension == "json" {
            if let t = try? JSONDecoder().decode(Theme.self, from: Data(contentsOf: f)) {
                all.removeAll { $0.id == t.id }
                all.append(t)
            }
        }
        themes = all
    }

    public func theme(_ id: String) -> Theme? { themes.first { $0.id == id } }

    @discardableResult
    public func importTheme(from url: URL) throws -> Theme {
        let t = try JSONDecoder().decode(Theme.self, from: Data(contentsOf: url))
        try save(t)
        let assets = url.deletingPathExtension().appendingPathExtension("assets")
        if FileManager.default.fileExists(atPath: assets.path) {
            let dest = userDirectory.appendingPathComponent("\(t.id).assets")
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: assets, to: dest)
        }
        return t
    }

    public func save(_ theme: Theme) throws {
        try FileManager.default.createDirectory(at: userDirectory, withIntermediateDirectories: true)
        try Library.encoder.encode(theme).write(to: userDirectory.appendingPathComponent("\(theme.id).json"), options: .atomic)
        reload()
    }

    public func export(_ theme: Theme, to url: URL) throws {
        try Library.encoder.encode(theme).write(to: url, options: .atomic)
    }
}
