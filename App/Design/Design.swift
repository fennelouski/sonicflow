import SwiftUI
import AppKit
import Engine
import Themes

/// Colors and type from the active theme. Defaults are the Console Amber tokens from the design.
///
/// Depth comes from tone, not outlines: `well` is cut into the panel, `background` is the panel, `surface` sits on
/// it, and `raised` is what you press. Amber (the accent) is kept for what's live, selected or the one main action.
struct Palette: Equatable {
    var background = Color(hex: "#18212A")
    var surface = Color(hex: "#222E39")
    var sidebar = Color(hex: "#10171D")
    var border = Color(hex: "#2C3945")
    /// Buttons, key caps and pills.
    var raised = Color(hex: "#2E3B48")
    /// The selected row in a list or the sidebar.
    var selected = Color(hex: "#2E3B48")
    /// Text fields, segmented controls and the body a deck's keys sit in.
    var well = Color(hex: "#0B1014")
    /// Text fields: cut in like a well in dark themes, and white paper in light ones, where a gray field looks switched off.
    var field = Color(hex: "#0B1014")
    /// Edges of cards and floating panels: drawn in light themes and with Increase Contrast, where tone alone is faint.
    var hairline = Color.clear
    /// Outlines of fields, checkboxes and choices: 3:1 against background and surface (WCAG 1.4.11).
    var controlBorder = Color(hex: "#74828F")
    var text = Color(hex: "#EDF2F5")
    var muted = Color(hex: "#A4B1BC")
    var accent = Color(hex: "#F2A93B")
    var accentHover = Color(hex: "#FFC466")
    var onAccent = Color(hex: "#141517")
    /// The accent as a fill, such as the main button. In light themes the accent itself is darkened to read as text;
    /// a fill keeps the color you chose, with dark or light text on it, whichever reads better.
    var accentFill = Color(hex: "#F2A93B")
    var onAccentFill = Color(hex: "#141517")
    var ok = Color(hex: "#4FD1B5")
    var error = Color(hex: "#FF9B8C")
    var info = Color(hex: "#8CBBFF")
    /// The lighter tone at the top of cards, buttons, selected rows and the accent, as if lit from above.
    var surfaceTop = Color(hex: "#273440")
    var raisedTop = Color(hex: "#394856")
    var selectedTop = Color(hex: "#394856")
    var accentTop = Color(hex: "#F5B95F")
    /// The highlight along a raised thing's top edge.
    var rim = Color.white.opacity(0.1)
    /// No gradients, washes or highlights: with Increase Contrast.
    var flat = false
    /// Corners come in four sizes that grow together with this one, which a team's branding can change: key caps and
    /// small swatches, controls and rows, cards and deck keys, and whole decks. Pills and circles are the exception:
    /// they're always a `Capsule` or a `Circle`, so their ends are true half circles at any size.
    var radius: CGFloat = 8
    var smallCorner: CGFloat { radius * 0.625 }
    var cardCorner: CGFloat { radius * 1.5 }
    var bodyCorner: CGFloat { radius * 3 }
    /// An icon tile's or checkbox's corner, as a part of its side.
    static let tileCorner: CGFloat = 0.28
    var spacing: CGFloat = 1
    var textScale: CGFloat = 1
    var uiFont = "IBM Plex Sans"
    var monoFont = "IBM Plex Mono"
    /// Key legends, group headings and field labels.
    var labelFont = "IBM Plex Sans Condensed"
    /// Height of buttons, fields and segmented controls. Touch themes keep at least 44.
    var controlHeight: CGFloat = 32
    var isDark = true

    init() {}

    init(theme: Theme, darkAppearance: Bool, textScale: CGFloat = 1, increasedContrast: Bool = false) {
        let own = theme.palette(darkAppearance: darkAppearance)
        let p = increasedContrast ? own.increasedContrast() : own
        controlBorder = Color(hex: p.effectiveControlBorder)
        background = Color(hex: p.background); surface = Color(hex: p.surface); sidebar = Color(hex: p.sidebar)
        border = Color(hex: p.border); text = Color(hex: p.text); muted = Color(hex: p.textMuted)
        accent = Color(hex: p.accent); accentHover = Color(hex: p.accentHover); onAccent = Color(hex: p.onAccent)
        let fill = increasedContrast ? p.accent : theme.dark.accent
        accentFill = Color(hex: fill)
        onAccentFill = Color(hex: increasedContrast ? p.onAccent : (Contrast.ratio("#141517", fill) ?? 1) >= (Contrast.ratio("#FFFFFF", fill) ?? 0) ? "#141517" : "#FFFFFF")
        ok = Color(hex: p.success); error = Color(hex: p.error); info = Color(hex: p.info)
        let dark = (Contrast.luminance(p.background) ?? 0) < 0.4
        isDark = dark
        raised = Color(hex: dark ? Contrast.mix(p.surface, p.text, 0.07) : Contrast.mix(p.sidebar, p.text, 0.055))
        selected = dark ? raised : surface
        well = Color(hex: dark ? Contrast.mix(p.sidebar, "#000000", 0.3) : p.sidebar)
        field = dark ? well : surface
        hairline = dark && !increasedContrast ? .clear : border
        flat = increasedContrast
        let raisedHex = dark ? Contrast.mix(p.surface, p.text, 0.07) : Contrast.mix(p.sidebar, p.text, 0.055)
        surfaceTop = flat || !dark ? surface : Color(hex: Contrast.mix(p.surface, "#FFFFFF", 0.035))
        raisedTop = flat ? raised : Color(hex: Contrast.mix(raisedHex, "#FFFFFF", dark ? 0.07 : 0.6))
        selectedTop = dark ? raisedTop : selected
        // White text on a light theme's dark accent needs the accent to stay dark.
        accentTop = flat ? accentFill : Color(hex: Contrast.mix(fill, "#FFFFFF", (Contrast.luminance(fill) ?? 1) < 0.2 ? 0.09 : 0.22))
        rim = flat || !dark ? .clear : .white.opacity(0.1)
        radius = CGFloat(min(theme.effectiveCornerRadius, 22))
        spacing = CGFloat(theme.spacing)
        self.textScale = textScale * CGFloat(theme.typography.baseSize / 14)
        uiFont = theme.typography.uiFont
        monoFont = theme.typography.monoFont
        labelFont = theme.typography.labelFont
        let base: CGFloat
        switch theme.density { case .compact: base = 28; case .regular: base = 32; case .roomy: base = 38 }
        controlHeight = (theme.design == .touch ? max(base, 44) : base) * max(1, self.textScale)
    }

    /// A color as a quiet fill behind text or an icon in that same color.
    func tint(_ c: Color) -> Color { c.opacity(isDark ? 0.18 : 0.13) }

    func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let s = size * textScale
        return Fonts.available(uiFont) ? .custom(uiFont, size: s).weight(weight) : .system(size: s, weight: weight)
    }

    /// Condensed, like the legends on a console, so long command names still fit a key.
    func label(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        let s = size * textScale
        return Fonts.available(labelFont) ? .custom(labelFont, size: s).weight(weight) : .system(size: s, weight: weight).width(.condensed)
    }

    func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let s = size * textScale
        return Fonts.available(monoFont) ? .custom(monoFont, size: s).weight(weight) : .system(size: s, weight: weight, design: .monospaced)
    }
}

extension Palette {
    /// The text font as an AppKit font, for text fields.
    func nsUI(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let s = size * textScale
        guard Fonts.available(uiFont) else { return .systemFont(ofSize: s, weight: weight) }
        let traits: [NSFontDescriptor.TraitKey: Any] = [.weight: weight.rawValue]
        return NSFont(descriptor: NSFontDescriptor(fontAttributes: [.family: uiFont, .traits: traits]), size: s) ?? .systemFont(ofSize: s, weight: weight)
    }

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

/// A quiet heading over a group, a column or a list.
struct GroupLabel: View {
    @Environment(\.palette) var p
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(p.label(12)).foregroundStyle(p.muted)
    }
}

struct PageTitle: View {
    @Environment(\.palette) var p
    let eyebrow: String?
    let title: String
    var art: Art?
    /// What the screen is for, for VoiceOver and under the pointer. The screen itself should show it.
    var subtitle: String?
    /// At the head of a page, with room around it.
    var large = false
    var body: some View {
        HStack(spacing: large ? 14 : 10) {
            if let art { ArtIcon(art, size: (large ? 40 : 30) * p.textScale) }
            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow { GroupLabel(eyebrow) }
                Text(title).font(p.ui(large ? 25 : 22, large ? .bold : .semibold)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader)
                    // A screen's own name gets smaller type in a narrow column, not a break inside the word.
                    .lineLimit(eyebrow == nil ? 1 : nil).minimumScaleFactor(eyebrow == nil ? 0.6 : 1)
                    .accessibilityHint(subtitle ?? "")
            }
        }
        .help(subtitle ?? "")
    }
}

struct SectionTitle: View {
    @Environment(\.palette) var p
    let text: String
    var art: Art?
    init(_ text: String, art: Art? = nil) { self.text = text; self.art = art }
    var body: some View {
        HStack(spacing: 8) {
            if let art { ArtIcon(art, size: 22 * p.textScale) }
            Text(text).font(p.ui(15, .semibold)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader)
        }
    }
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

/// A small pill: plain facts are grey, states take their color.
struct Tag: View {
    @Environment(\.palette) var p
    let text: String
    var kind: TagKind = .plain
    /// A shape beside the color, so a state shows without reading it or telling colors apart.
    var symbol: String?
    init(_ text: String, _ kind: TagKind = .plain, symbol: String? = nil) {
        self.text = text; self.kind = kind
        self.symbol = symbol ?? (kind == .ok ? "checkmark" : kind == .error ? "xmark" : nil)
    }
    init(_ status: RunRecord.Status, dry: Bool = false) { self.init(statusText(status, dry: dry), statusKind(status), symbol: statusSymbol(status, dry: dry)) }
    var color: Color {
        switch kind { case .plain: return p.muted; case .ok: return p.ok; case .error: return p.error; case .accent: return p.accent }
    }
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 8 * p.textScale, weight: .heavy)).accessibilityHidden(true) }
            Text(text).font(p.ui(12, .medium)).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(kind == .plain ? p.raised : p.tint(color), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// A status light. Lit ones glow, like the lamps on an outboard unit.
struct Lamp: View {
    @Environment(\.palette) var p
    /// Nil is off.
    var color: Color?
    var size: CGFloat = 7
    /// Blinks each time this changes.
    var blink = 0
    var body: some View {
        Circle().fill(color ?? p.controlBorder).frame(width: size, height: size)
            .shadow(color: color ?? .clear, radius: color == nil ? 0 : size * 0.6)
            // A halo in the accent, wider than the lamp, so a lamp that's already lit still shows it.
            .background(Flare(trigger: blink, color: p.accent, radius: size, strength: 0.9, hold: 0.09, fade: 0.25).padding(-size * 0.55))
            .accessibilityHidden(true)
    }
}

/// A key or shortcut, as printed on a keyboard.
struct KeyCap: View {
    @Environment(\.palette) var p
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(p.mono(11)).foregroundStyle(p.muted).lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RaisedFill(top: p.raisedTop, fill: p.raised, radius: p.smallCorner))
    }
}

/// A symbol on a small bright tile, in the color its SymbolHue gives it: a command in a list, a deck key, or a step on
/// its signal line.
struct IconTile: View {
    @Environment(\.palette) var p
    let symbol: String
    var size: CGFloat = 28
    /// A state's color, over a tint of itself, in place of the symbol's own.
    var color: Color?
    /// Filled with the color, and glowing: happening now.
    var live = false
    var body: some View {
        Image(systemName: SFSymbols.drawn(symbol)).font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(live ? p.onAccent : color ?? .white)
            .frame(width: size, height: size)
            .background {
                let shape = RoundedRectangle(cornerRadius: size * Palette.tileCorner)
                // An opaque base, so the signal line behind doesn't show through a tint.
                shape.fill(p.surface)
                if let color {
                    shape.fill(live ? color : p.tint(color))
                } else {
                    shape.fill(SymbolHue.of(symbol).gradient)
                    // Light catching the top edge.
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                }
            }
            // Flattened first, so the light falls from the tile and not from the symbol on it as well.
            .compositingGroup()
            // A tile throws a little of its own color, as a lit key does.
            .shadow(color: live ? (color ?? .clear).opacity(0.45) : color == nil ? Color(hex: SymbolHue.of(symbol).bottom).opacity(p.flat ? 0 : p.isDark ? 0.5 : 0.28) : .clear,
                    radius: live ? 9 : size * (p.isDark ? 0.1 : 0.05), y: live ? 0 : size * 0.06)
            .accessibilityHidden(true)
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
            .background(highlight.map { p.flat ? .clear : $0.opacity(0.07) } ?? .clear, in: RoundedRectangle(cornerRadius: p.cardCorner))
            .background(RaisedFill(top: p.surfaceTop, fill: p.surface, radius: p.cardCorner, lift: .high, reach: 90))
            .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(highlight ?? p.hairline, lineWidth: highlight == nil ? 1 : 1.5))
    }
}

/// A list row with a line above it. The selected one is a filled, rounded block.
struct Row<Content: View>: View {
    @Environment(\.palette) var p
    var divider = true
    var selected = false
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(p.border).frame(height: 1) }
            HStack(spacing: 12) { content }
                .padding(.vertical, 11 * p.spacing)
                .padding(.horizontal, selected ? 10 : 0)
                .selectedBlock(selected)
                .padding(.horizontal, selected ? -10 : 0)
        }
    }
}

// MARK: Buttons

/// Buttons are raised fills without outlines. One primary, in the accent, per view.
struct PBButtonStyle: ButtonStyle {
    @Environment(\.palette) var p
    @Environment(\.isEnabled) var enabled
    var primary = false
    var compact = false
    /// No fill until the pointer is over it: tools that sit beside a title.
    var quiet = false
    func makeBody(configuration: Configuration) -> some View {
        Hover { hovering in
            configuration.label
                .font(p.ui(13, primary ? .semibold : .medium))
                .lineLimit(1)
                .padding(.horizontal, quiet ? 8 : compact ? 11 : 14)
                .frame(minHeight: compact ? p.controlHeight - 4 : p.controlHeight)
                .foregroundStyle(primary ? p.onAccentFill : quiet && !hovering ? p.muted : p.text)
                .background {
                    if quiet {
                        RoundedRectangle(cornerRadius: p.radius).fill(hovering || configuration.isPressed ? p.raised : .clear)
                    } else {
                        let lit = hovering || configuration.isPressed
                        RaisedFill(top: primary ? p.accentTop : lit ? p.border : p.raisedTop,
                                   fill: primary ? (lit ? p.accentTop : p.accentFill) : lit ? p.border : p.raised, radius: p.radius,
                                   lift: enabled ? .low : .flat, rim: primary && !p.flat ? .white.opacity(p.isDark ? 0.35 : 0.2) : nil,
                                   glow: primary && enabled && !p.flat ? p.accentFill.opacity(p.isDark ? 0.28 : 0.22) : nil)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.hairline, lineWidth: primary || quiet ? 0 : 1))
                .opacity(enabled ? 1 : p.isDark ? 0.45 : 0.6)
                .answersPress(configuration.isPressed, radius: p.radius)
                .contentShape(Rectangle())
        }
    }
}

extension ButtonStyle where Self == PBButtonStyle {
    static var pb: PBButtonStyle { PBButtonStyle() }
    static var pbPrimary: PBButtonStyle { PBButtonStyle(primary: true) }
    static var pbSmall: PBButtonStyle { PBButtonStyle(compact: true) }
    static var pbQuiet: PBButtonStyle { PBButtonStyle(quiet: true) }
}

extension View {
    /// A Menu that looks like the buttons beside it. Give it a MenuLabel, which draws the arrow.
    func pbMenu(_ style: PBButtonStyle = PBButtonStyle()) -> some View {
        menuStyle(.button).buttonStyle(style).menuIndicator(.hidden).fixedSize()
    }

    /// The edge and shadow of a panel that floats over other apps.
    func floatingPanel(_ p: Palette, radius: CGFloat = 14, edge: Color? = nil) -> some View {
        background(p.background, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(edge ?? p.border, lineWidth: 1))
    }
}

struct MenuLabel: View {
    let title: String
    var icon: String?
    init(_ title: String, icon: String? = nil) { self.title = title; self.icon = icon }
    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
            Text(title)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
        }
    }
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
            Button(action: action) { Text(title).font(p.ui(13)).foregroundStyle(h ? p.accentHover : p.accent) }.buttonStyle(.pbPlain)
        }
    }
}

/// A text field cut into the panel. Its outline turns to the accent while you type in it.
struct PBTextField: View {
    @Environment(\.palette) var p
    let placeholder: String
    @Binding var text: String
    var mono = false
    /// An SF Symbol inside the field, such as a magnifying glass.
    var icon: String?
    /// Follows the field's focus, and moves it into the field when set to true.
    var focused: Binding<Bool>?
    /// Runs on Return.
    var onSubmit: (() -> Void)?
    /// What VoiceOver calls it. The placeholder, unless that's only an example.
    private var name: String?
    func named(_ name: String) -> PBTextField { var f = self; f.name = name; return f }
    @State private var editing = false
    init(_ placeholder: String, text: Binding<String>, mono: Bool = false, icon: String? = nil, focused: Binding<Bool>? = nil, onSubmit: (() -> Void)? = nil) {
        self.placeholder = placeholder; _text = text; self.mono = mono; self.icon = icon; self.focused = focused; self.onSubmit = onSubmit
    }
    private var isEditing: Bool { focused?.wrappedValue ?? editing }
    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).font(.system(size: 12, weight: .medium)).foregroundStyle(p.muted).accessibilityHidden(true) }
            ThemedField(placeholder, text: $text, size: mono ? 12.5 : 13, mono: mono, focused: focused ?? $editing, onSubmit: onSubmit).named(name ?? placeholder)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: p.controlHeight)
        .background(p.field, in: RoundedRectangle(cornerRadius: p.radius))
        .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(isEditing ? p.accent : p.controlBorder, lineWidth: isEditing ? 1.5 : 1))
    }
}

/// A disclosure row whose arrow follows the theme; the Mac's own is too pale on light panels.
struct PBDisclosure: DisclosureGroupStyle {
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.move.unless(calm)) { configuration.isExpanded.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0)).accessibilityHidden(true)
                    configuration.label
                }
                .foregroundStyle(p.muted).contentShape(Rectangle())
            }
            .buttonStyle(.pbPlain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded { configuration.content }
        }
    }
}

/// A slider set in a well, so its white handle shows on white cards too. Values snap to `step`, without the Mac's row of marks.
struct PBSlider: View {
    @Environment(\.palette) var p
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) {
        self.title = title; _value = value; self.range = range; self.step = step
    }
    var body: some View {
        Slider(value: Binding(get: { value }, set: { value = min(range.upperBound, max(range.lowerBound, ($0 / step).rounded() * step)) }), in: range)
            .labelsHidden().tint(p.accent)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(p.isDark ? p.well : p.raised, in: Capsule())
            .accessibilityLabel(title)
    }
}

/// One of a few choices, side by side in a well, with the chosen one raised.
struct ChoiceRow<T: Hashable>: View {
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    @Namespace private var chosen
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    var disabled = false
    /// Stretch to the width given, with equal segments.
    var fills = false
    /// What the choice is about, which VoiceOver says before the options.
    var name = ""

    init(options: [T], selection: Binding<T>, disabled: Bool = false, fills: Bool = false, name: String = "", label: @escaping (T) -> String) {
        self.options = options; _selection = selection; self.disabled = disabled; self.fills = fills; self.name = name; self.label = label
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { o in
                let on = o == selection
                Hover { hovering in
                    Button { selection = o } label: {
                        Text(label(o)).font(p.ui(12.5, on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(fills ? 0.7 : 1)
                            .foregroundStyle(on || hovering ? p.text : p.muted)
                            .padding(.horizontal, fills ? 4 : 12)
                            .frame(maxWidth: fills ? .infinity : nil, minHeight: p.controlHeight - 6)
                            .background {
                                // One raised block that slides from the old choice to the new one.
                                if on {
                                    RaisedFill(top: p.selectedTop, fill: p.selected, radius: max(0, p.radius - 2))
                                        .matchedGeometryEffect(id: "chosen", in: chosen)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pbPlain)
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(.move.unless(calm), value: selection)
        .padding(3)
        .background(p.well, in: RoundedRectangle(cornerRadius: p.radius))
        .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.hairline))
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}

/// Lays its views out in rows, starting a new row when the next one doesn't fit.
struct FlowRows: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let placed = place(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: placed.map(\.maxX).max() ?? 0, height: placed.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, place(subviews, in: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    /// Each view's frame. Views in a row share a centre line, and one wider than the space is held to it.
    private func place(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = [], row = 0, x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        func centre() { for i in row..<frames.count { frames[i].origin.y = y + (height - frames[i].height) / 2 } }
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            // Half a point of slack, as rounding can hand back slightly less than was asked for.
            if x > 0, x + size.width > width + 0.5 {
                centre()
                y += height + spacing; x = 0; height = 0; row = frames.count
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            height = max(height, size.height)
        }
        centre()
        return frames
    }
}

/// A round color well. The Mac's own is a plain box that doesn't match any theme, so it sits unseen on top and takes the click.
struct ColorDot: View {
    @Environment(\.palette) var p
    let title: String
    @Binding var color: Color
    var size: CGFloat = 26
    /// Shows every color instead of the one it has: no custom color is chosen yet.
    var isOpen = false
    init(_ title: String, color: Binding<Color>, size: CGFloat = 26, isOpen: Bool = false) { self.title = title; _color = color; self.size = size; self.isOpen = isOpen }
    var body: some View {
        Circle().fill(isOpen ? AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red], center: .center)) : AnyShapeStyle(color)).frame(width: size, height: size)
            .overlay(Circle().strokeBorder(p.controlBorder))
            .overlay(ColorPicker(title, selection: $color, supportsOpacity: false).labelsHidden().opacity(0.02))
            .clipShape(Circle())
            .help(title)
    }
}

/// Tabs over a page or editor: words on a line, the open one underlined in the accent.
struct TabStrip<T: Hashable>: View {
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    @Namespace private var open
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    var body: some View {
        HStack(spacing: 22) {
            ForEach(options, id: \.self) { o in
                let on = o == selection
                Hover { hovering in
                    Button { selection = o } label: {
                        Text(label(o)).font(p.ui(13, on ? .semibold : .regular)).foregroundStyle(on || hovering ? p.text : p.muted)
                            .frame(minHeight: p.controlHeight)
                            .overlay(alignment: .bottom) {
                                if on { Rectangle().fill(p.accent).frame(height: 2).matchedGeometryEffect(id: "open", in: open) }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pbPlain)
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .animation(.move.unless(calm), value: selection)
        .background(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
    }
}

/// Chips and picture choices: several can be on, so each carries its own mark.
struct SelectableStyle: ButtonStyle {
    @Environment(\.palette) var p
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(p.ui(13, .medium))
            .padding(.horizontal, 14).frame(minHeight: p.controlHeight + 4)
            .foregroundStyle(p.text)
            .background(selected ? p.tint(p.accent) : .clear, in: RoundedRectangle(cornerRadius: p.radius))
            .background(RaisedFill(top: p.surfaceTop, fill: p.surface, radius: p.radius))
            .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(selected ? p.accent : p.hairline, lineWidth: selected ? 1.5 : 1))
            .answersPress(configuration.isPressed, radius: p.radius)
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
                Text(title).font(p.ui(13)).foregroundStyle(p.text)
                if locked { Tag("Locked") }
            }
        }
        .toggleStyle(.pbCheck)
        .disabled(locked)
        .frame(minHeight: 26)
        // Also when it's switched from elsewhere, such as a menu.
        .background(Flare(trigger: isOn, color: p.accent, radius: p.smallCorner).padding(.horizontal, -6))
    }
}

/// Page scaffold: title row with actions, then content, scrollable.
struct Page<Actions: View, Content: View>: View {
    @Environment(\.palette) var p
    let eyebrow: String?
    let title: String
    var art: Art?
    var subtitle: String?
    @ViewBuilder var actions: Actions
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20 * p.spacing) {
                HStack(alignment: .center, spacing: 8) {
                    PageTitle(eyebrow: eyebrow, title: title, art: art, subtitle: subtitle, large: true)
                    Spacer(minLength: 12)
                    actions
                }
                content
            }
            .padding(.horizontal, 32).padding(.top, 14).padding(.bottom, 32)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fadedFoot()
        .washed(art?.hue, over: p.background)
    }
}

extension Page where Actions == EmptyView {
    init(eyebrow: String?, title: String, art: Art? = nil, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(eyebrow: eyebrow, title: title, art: art, subtitle: subtitle, actions: { EmptyView() }, content: content)
    }
}
