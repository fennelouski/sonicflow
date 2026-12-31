import SwiftUI
import Engine

// Light and depth. Everything that sits on a panel is lit from above: a little lighter at its top edge, with a thin
// highlight there and a soft shadow under it. Each screen has a faint wash of its icon's color behind the title. With
// Increase Contrast, colors are flat and edges are drawn instead.

/// The fill behind a card, a button or a selected row.
struct RaisedFill: View {
    enum Lift { case flat, low, high }
    @Environment(\.palette) var p
    let top: Color
    let fill: Color
    let radius: CGFloat
    var lift = Lift.low
    /// The highlight along the top edge; brighter on buttons in the accent.
    var rim: Color?
    /// Light thrown under it, in place of a shadow.
    var glow: Color?
    /// How far down the lighter tone reaches. Nil is all the way.
    var reach: CGFloat?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        ZStack(alignment: .top) {
            if let reach {
                shape.fill(fill)
                LinearGradient(colors: [top, fill], startPoint: .top, endPoint: .bottom).frame(maxHeight: reach)
            } else {
                shape.fill(LinearGradient(colors: [top, fill], startPoint: .top, endPoint: .bottom))
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(stops: [.init(color: rim ?? p.rim, location: 0), .init(color: .clear, location: 0.5)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
        // Flattened first, so the shadow falls from the whole shape and not from each layer in it.
        .compositingGroup()
        .shadow(color: shadow, radius: lift == .high ? 9 : 1.5, y: lift == .high ? 5 : 1)
        .shadow(color: glow ?? .clear, radius: glow == nil ? 0 : 7, y: glow == nil ? 0 : 3)
        .accessibilityHidden(true)
    }

    private var shadow: Color {
        switch lift {
        case .flat: return .clear
        case .low: return .black.opacity(p.isDark ? 0.28 : 0.12)
        case .high: return .black.opacity(p.isDark ? 0.24 : 0.09)
        }
    }
}

extension View {
    /// The block behind what's selected in a list or the sidebar, and a fainter one under the pointer.
    func selectedBlock(_ on: Bool, hovering: Bool = false, radius: CGFloat? = nil) -> some View {
        modifier(SelectedBlock(on: on, hovering: hovering, radius: radius))
    }

    /// A panel's own color with a wash of `hue` across its top.
    func washed(_ hue: SymbolHue?, over color: Color) -> some View {
        background { ZStack(alignment: .top) { color; if let hue { Wash(hue: hue) } }.clipped() }
    }
}

private struct SelectedBlock: ViewModifier {
    @Environment(\.palette) var p
    let on: Bool
    let hovering: Bool
    let radius: CGFloat?
    func body(content: Content) -> some View {
        content.background {
            ZStack {
                if on {
                    RaisedFill(top: p.selectedTop, fill: p.selected, radius: radius ?? p.radius)
                } else if hovering {
                    RoundedRectangle(cornerRadius: radius ?? p.radius).fill(p.selected.opacity(p.isDark ? 0.45 : 0.55))
                }
            }
            .animation(.fade, value: on)
            .animation(.fade, value: hovering)
        }
    }
}

/// Colored light falling on a panel from above, faint enough that text over it keeps its contrast.
struct Wash: View {
    @Environment(\.palette) var p
    let hue: SymbolHue
    var body: some View {
        if !p.flat {
            // Warm light turns a dark slate brown sooner than cool light tints it.
            let warm = [.red, .orange, .amber].contains(hue)
            let strength = p.isDark ? (warm ? 0.11 : 0.17) : 0.13
            let color = Color(hex: hue.top)
            RadialGradient(colors: [color.opacity(strength), color.opacity(strength * 0.4), color.opacity(0)],
                           center: UnitPoint(x: 0.24, y: -0.12), startRadius: 0, endRadius: 430)
                .frame(height: 400)
                // Comes up over the first points, so it doesn't start with an edge under the title bar.
                .mask(LinearGradient(stops: [.init(color: .black.opacity(0.15), location: 0), .init(color: .black, location: 0.16)], startPoint: .top, endPoint: .bottom))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

extension View {
    /// Fades a scrolling list out at its foot, so what's cut there reads as more to come and not as a mistake.
    func fadedFoot(_ height: CGFloat = 22) -> some View {
        mask(VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: height)
        })
    }
}

/// A large icon in a pool of its own light, for a page or list with nothing in it yet.
struct GlowingArt: View {
    @Environment(\.palette) var p
    let art: Art
    var size: CGFloat = 76
    var body: some View {
        ArtIcon(art, size: size)
            .shadow(color: .black.opacity(p.isDark ? 0.35 : 0.18), radius: 10, y: 8)
            .background {
                if !p.flat {
                    let color = Color(hex: art.hue.top)
                    RadialGradient(colors: [color.opacity(p.isDark ? 0.24 : 0.22), color.opacity(0)], center: .center, startRadius: 0, endRadius: size * 1.7)
                        .frame(width: size * 3.4, height: size * 3.4)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// What a screen or a panel says when there's nothing in it: what would be here, and the way to get it.
struct EmptyState<Actions: View>: View {
    @Environment(\.palette) var p
    let art: Art
    let title: String
    let text: String
    @ViewBuilder var actions: Actions
    var body: some View {
        VStack(spacing: 8) {
            GlowingArt(art: art).padding(.bottom, 8)
            Text(title).font(p.ui(18, .semibold)).foregroundStyle(p.text).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Muted(text, size: 13.5).multilineTextAlignment(.center).frame(maxWidth: 440)
            HStack(spacing: 8) { actions }.padding(.top, 8)
        }
        .padding(.vertical, 36).padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(art: Art, title: String, text: String) { self.init(art: art, title: title, text: text) { EmptyView() } }
}

/// One quiet line in place of a list's rows.
struct EmptyRow: View {
    @Environment(\.palette) var p
    let art: Art
    let text: String
    init(_ art: Art, _ text: String) { self.art = art; self.text = text }
    var body: some View {
        HStack(spacing: 14) {
            ArtIcon(art, size: 32)
            Muted(text, size: 13)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(p.isDark ? p.well.opacity(0.45) : p.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: p.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.hairline))
    }
}

/// A page's opening card: a large icon beside what this is and what to do first.
struct HeroCard<Actions: View>: View {
    @Environment(\.palette) var p
    let art: Art
    let title: String
    let text: String
    @ViewBuilder var actions: Actions
    var body: some View {
        Card(padding: 24) {
            HStack(spacing: 26) {
                GlowingArt(art: art).padding(.leading, 6)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(p.ui(19, .semibold)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader)
                    Muted(text, size: 13.5).frame(maxWidth: 560, alignment: .leading)
                    HStack(spacing: 8) { actions }.padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// A checkbox that follows the theme. The Mac's own is grey on grey in dark panels.
struct PBCheckStyle: ToggleStyle {
    @Environment(\.palette) var p
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 9) {
                let side = 17 * max(1, p.textScale)
                ZStack {
                    if configuration.isOn {
                        RaisedFill(top: p.accentTop, fill: p.accentFill, radius: side * Palette.tileCorner, rim: .white.opacity(0.3))
                        Image(systemName: "checkmark").font(.system(size: side * 0.56, weight: .heavy)).foregroundStyle(p.onAccentFill)
                    } else {
                        RoundedRectangle(cornerRadius: side * Palette.tileCorner).fill(p.field)
                        RoundedRectangle(cornerRadius: side * Palette.tileCorner).strokeBorder(p.controlBorder)
                    }
                }
                .frame(width: side, height: side)
                configuration.label.font(p.ui(13)).foregroundStyle(p.text)
            }
            .opacity(enabled ? 1 : 0.55)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pbPlain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

extension ToggleStyle where Self == PBCheckStyle {
    static var pbCheck: PBCheckStyle { PBCheckStyle() }
}

/// A pop-up of choices that looks like the fields around it. `current` is the chosen one's name.
struct PBPicker<T: Hashable, Choices: View>: View {
    @Environment(\.palette) var p
    let title: String
    let current: String
    @Binding var selection: T
    @ViewBuilder var choices: Choices
    init(_ title: String, current: String, selection: Binding<T>, @ViewBuilder choices: () -> Choices) {
        self.title = title; self.current = current; _selection = selection; self.choices = choices()
    }
    var body: some View {
        Menu {
            Picker(title, selection: $selection) { choices }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(current).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(p.muted).accessibilityHidden(true)
            }
        }
        .menuStyle(.button).buttonStyle(.pb).menuIndicator(.hidden)
        .accessibilityLabel(title).accessibilityValue(current)
    }
}

enum ScrollBars {
    /// Scroll bars show while scrolling, as on a trackpad, rather than as grey strips beside every list. Someone who
    /// has asked macOS to always show them keeps them.
    static func setUp() {
        let key = "AppleShowScrollBars"
        let asked = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[key] as? String
        if asked == "Always" { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set("WhenScrolling", forKey: key) }
    }
}
