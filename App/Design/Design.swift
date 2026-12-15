import SwiftUI
import AppKit
import Themes

/// Colors and type from the active theme. Defaults are the Console Amber tokens from the design.
struct Palette: Equatable {
    var background = Color(hex: "#141517")
    var surface = Color(hex: "#22252A")
    var sidebar = Color(hex: "#1B1D20")
    var border = Color(hex: "#33373D")
    /// Outlines of fields, checkboxes and choices: 3:1 against background and surface (WCAG 1.4.11).
    var controlBorder = Color(hex: "#6B7178")
    var text = Color(hex: "#F2F3F4")
    var muted = Color(hex: "#A9AFB6")
    var accent = Color(hex: "#F2A93B")
    var accentHover = Color(hex: "#FFC466")
    var onAccent = Color(hex: "#141517")
    var ok = Color(hex: "#4FD1B5")
    var error = Color(hex: "#FF9B8C")
    var info = Color(hex: "#7FB2FF")
    var radius: CGFloat = 8
    var spacing: CGFloat = 1
    var textScale: CGFloat = 1
    var uiFont = "IBM Plex Sans"
    var monoFont = "IBM Plex Mono"
    var isDark = true

    init() {}

    init(theme: Theme, darkAppearance: Bool, textScale: CGFloat = 1, increasedContrast: Bool = false) {
        let base = theme.palette(darkAppearance: darkAppearance)
        let p = increasedContrast ? base.increasedContrast() : base
        controlBorder = Color(hex: p.effectiveControlBorder)
        background = Color(hex: p.background); surface = Color(hex: p.surface); sidebar = Color(hex: p.sidebar)
        border = Color(hex: p.border); text = Color(hex: p.text); muted = Color(hex: p.textMuted)
        accent = Color(hex: p.accent); accentHover = Color(hex: p.accentHover); onAccent = Color(hex: p.onAccent)
        ok = Color(hex: p.success); error = Color(hex: p.error); info = Color(hex: p.info)
        radius = CGFloat(min(theme.effectiveCornerRadius, 22))
        spacing = CGFloat(theme.spacing)
        self.textScale = textScale * CGFloat(theme.typography.baseSize / 14)
        uiFont = theme.typography.uiFont
        monoFont = theme.typography.monoFont
        isDark = (Contrast.luminance(p.background) ?? 0) < 0.4
    }

    func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let s = size * textScale
        return Fonts.available(uiFont) ? .custom(uiFont, size: s).weight(weight) : .system(size: s, weight: weight)
    }

    func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let s = size * textScale
        return Fonts.available(monoFont) ? .custom(monoFont, size: s).weight(weight) : .system(size: s, weight: weight, design: .monospaced)
    }
}

extension Palette {
    /// The mono font as an AppKit font, for text views.
    func nsMono(_ size: CGFloat) -> NSFont {
        let s = size * textScale
        return (Fonts.available(monoFont) ? NSFont(name: monoFont, size: s) : nil) ?? .monospacedSystemFont(ofSize: s, weight: .regular)
    }
}

enum Fonts {
    /// Registers fonts shipped in the bundle and in the brand kit, for this process only.
    static func registerBundled(extra: [URL] = []) {
        var dirs = extra
        if let r = Bundle.main.resourceURL { dirs.append(r.appendingPathComponent("Fonts")) }
        for dir in dirs {
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for f in files where ["ttf", "otf"].contains(f.pathExtension.lowercased()) {
                CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil)
            }
        }
        cache = [:]
    }

    private static var cache: [String: Bool] = [:]
    static func available(_ family: String) -> Bool {
        if let c = cache[family] { return c }
        let ok = NSFontManager.shared.availableFontFamilies.contains(family)
        cache[family] = ok
        return ok
    }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette() }
extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt64(s.prefix(6), radix: 16) ?? 0
        self.init(.sRGB, red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1)
    }
}

// MARK: Text styles

/// The design's mono uppercase label (.m).
struct MonoLabel: View {
    @Environment(\.palette) var p
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(p.mono(11)).tracking(0.9).foregroundStyle(p.muted)
    }
}

struct PageTitle: View {
    @Environment(\.palette) var p
    let eyebrow: String?
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let eyebrow { MonoLabel(eyebrow) }
            Text(title).font(p.ui(28, .bold)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader)
        }
    }
}

struct SectionTitle: View {
    @Environment(\.palette) var p
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(p.ui(16, .semibold)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader) }
}

struct Muted: View {
    @Environment(\.palette) var p
    let text: String
    var size: CGFloat = 14
    init(_ text: String, size: CGFloat = 14) { self.text = text; self.size = size }
    var body: some View { Text(text).font(p.ui(size)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true) }
}

// MARK: Tags

enum TagKind { case plain, ok, error, accent }

/// The design's pill tag (.t, .ok, .er, .am).
struct Tag: View {
    @Environment(\.palette) var p
    let text: String
    var kind: TagKind = .plain
    init(_ text: String, _ kind: TagKind = .plain) { self.text = text; self.kind = kind }
    var color: Color {
        switch kind { case .plain: return p.muted; case .ok: return p.ok; case .error: return p.error; case .accent: return p.accent }
    }
    var body: some View {
        Text(text).font(p.mono(11)).foregroundStyle(color).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .overlay(Capsule().strokeBorder(kind == .plain ? p.border : color, lineWidth: 1))
    }
}

// MARK: Cards and rows

struct Card<Content: View>: View {
    @Environment(\.palette) var p
    var padding: CGFloat = 16
    var highlight: Color?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12 * p.spacing) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(highlight ?? p.border, lineWidth: 1))
    }
}

/// A list row with a top divider (.row).
struct Row<Content: View>: View {
    @Environment(\.palette) var p
    var divider = true
    var selected = false
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(p.border).frame(height: 1) }
            HStack(spacing: 12) { content }
                .padding(.vertical, 12 * p.spacing)
                .padding(.horizontal, selected ? 16 : 0)
                .background(selected ? p.sidebar : .clear)
                .padding(.horizontal, selected ? -16 : 0)
        }
    }
}

// MARK: Buttons

/// Secondary (.b) and primary (.p) buttons. 44pt tall, per the design's touch-friendly minimum.
struct PBButtonStyle: ButtonStyle {
    @Environment(\.palette) var p
    @Environment(\.isEnabled) var enabled
    var primary = false
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        Hover { hovering in
            configuration.label
                .font(p.ui(14, .semibold))
                .lineLimit(1)
                .padding(.horizontal, compact ? 12 : 18)
                .frame(minHeight: compact ? 32 : 44)
                .foregroundStyle(primary ? p.onAccent : p.text)
                .background(primary ? (hovering || configuration.isPressed ? p.accentHover : p.accent) : p.surface,
                            in: RoundedRectangle(cornerRadius: p.radius))
                .overlay(RoundedRectangle(cornerRadius: p.radius)
                    .strokeBorder(primary ? .clear : (hovering ? p.muted : p.controlBorder), lineWidth: 1))
                .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .contentShape(Rectangle())
        }
    }
}

extension ButtonStyle where Self == PBButtonStyle {
    static var pb: PBButtonStyle { PBButtonStyle() }
    static var pbPrimary: PBButtonStyle { PBButtonStyle(primary: true) }
    static var pbSmall: PBButtonStyle { PBButtonStyle(compact: true) }
}

struct Hover<Content: View>: View {
    @State private var hovering = false
    @ViewBuilder var content: (Bool) -> Content
    var body: some View { content(hovering).onHover { hovering = $0 } }
}

/// Text link in the accent color.
struct LinkButton: View {
    @Environment(\.palette) var p
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Hover { h in
            Button(action: action) { Text(title).font(p.ui(14)).foregroundStyle(h ? p.accentHover : p.accent) }.buttonStyle(.plain)
        }
    }
}

/// The design's text input (.i).
struct PBTextField: View {
    @Environment(\.palette) var p
    let placeholder: String
    @Binding var text: String
    var mono = false
    init(_ placeholder: String, text: Binding<String>, mono: Bool = false) { self.placeholder = placeholder; _text = text; self.mono = mono }
    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(mono ? p.mono(14) : p.ui(14))
            .foregroundStyle(p.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
            .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.controlBorder, lineWidth: 1))
    }
}

/// Segmented choice drawn with the design's selected border (.sel).
struct ChoiceRow<T: Hashable>: View {
    @Environment(\.palette) var p
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    var disabled = false
    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: { Text(label(o)) }
                    .buttonStyle(SelectableStyle(selected: o == selection))
                    .accessibilityAddTraits(o == selection ? .isSelected : [])
            }
        }
        .disabled(disabled)
    }
}

struct SelectableStyle: ButtonStyle {
    @Environment(\.palette) var p
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(p.ui(14, .semibold))
            .padding(.horizontal, 16).frame(minHeight: 44)
            .foregroundStyle(p.text)
            .background(p.surface, in: RoundedRectangle(cornerRadius: p.radius))
            .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(selected ? p.accent : p.controlBorder, lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
    }
}

/// A checkbox row in the design's style.
struct CheckRow: View {
    @Environment(\.palette) var p
    let title: String
    @Binding var isOn: Bool
    var locked = false
    init(_ title: String, isOn: Binding<Bool>, locked: Bool = false) { self.title = title; _isOn = isOn; self.locked = locked }
    var body: some View {
        Toggle(isOn: $isOn) {
            HStack {
                Text(title).font(p.ui(14)).foregroundStyle(p.text)
                if locked { Tag("Locked") }
            }
        }
        .toggleStyle(.checkbox)
        .tint(p.accent)
        .disabled(locked)
        .frame(minHeight: 32)
    }
}

/// Page scaffold: title row with actions, then content, scrollable.
struct Page<Actions: View, Content: View>: View {
    @Environment(\.palette) var p
    let eyebrow: String?
    let title: String
    @ViewBuilder var actions: Actions
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20 * p.spacing) {
                HStack(alignment: .bottom, spacing: 12) {
                    PageTitle(eyebrow: eyebrow, title: title)
                    Spacer(minLength: 12)
                    actions
                }
                content
            }
            .padding(.horizontal, 36).padding(.vertical, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(p.background)
    }
}

extension Page where Actions == EmptyView {
    init(eyebrow: String?, title: String, @ViewBuilder content: () -> Content) {
        self.init(eyebrow: eyebrow, title: title, actions: { EmptyView() }, content: content)
    }
}
