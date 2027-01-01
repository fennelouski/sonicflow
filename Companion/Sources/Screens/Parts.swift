import SwiftUI
import SurfaceWire

/// The color icons in third_party/art, the same ones as on the Mac and the phone page. They name places and things.
enum Art: String, CaseIterable {
    case antenna, decks, gear, laptop, lock, phone, search

    /// The light it throws around it.
    var light: Color {
        switch self {
        case .phone: Hue.purple.top
        case .lock: Hue.amber.top
        default: Hue.blue.top
        }
    }
}

struct ArtIcon: View {
    let art: Art
    var size: CGFloat = 24
    init(_ art: Art, size: CGFloat = 24) { self.art = art; self.size = size }
    var body: some View {
        Image(decorative: "Art/\(art.rawValue)").resizable().interpolation(.high).scaledToFit().frame(width: size, height: size)
            .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
    }
}

/// The colors symbols have on their tiles, as the Mac's SymbolHue sends them for keys.
enum Hue {
    case red, orange, amber, green, teal, blue, purple, slate
    var top: Color { Color(hex: hex.0)! }
    var bottom: Color { Color(hex: hex.1)! }
    private var hex: (String, String) {
        switch self {
        case .red: ("#FF6B6B", "#CF2438")
        case .orange: ("#FF914D", "#D9480F")
        case .amber: ("#F5B32E", "#C97700")
        case .green: ("#4CC764", "#188038")
        case .teal: ("#2FC4B2", "#0A7F78")
        case .blue: ("#4FA5FF", "#1560CC")
        case .purple: ("#AC82FF", "#6638D6")
        case .slate: ("#8497A8", "#4D5E6E")
        }
    }
}

/// A white symbol on a small bright tile.
struct SymbolTile: View {
    let symbol: String
    let hue: Hue
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).modifier(TileBack(colors: [hue.top, hue.bottom], size: size))
            .accessibilityHidden(true)
    }
}

/// The tile itself, with light catching its top edge.
struct TileBack: ViewModifier {
    let colors: [Color]
    let size: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * Look.tileCorner)
        content.background {
            shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
        }
    }
}

extension View {
    /// A block lit from above: a card, a control. `up` is for what's open or chosen, and for controls on a card.
    func lit(_ shape: some InsettableShape, up: Bool = false) -> some View { modifier(Lit(shape: shape, up: up)) }
}

private struct Lit<S: InsettableShape>: ViewModifier {
    @Environment(\.look) private var look
    let shape: S
    let up: Bool
    func body(content: Content) -> some View {
        content.background {
            shape.fill(look.surface)
            if up { shape.fill(look.text.opacity(0.13)) }
            shape.fill(LinearGradient(colors: [.white.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom))
        }
    }
}

/// A large icon in its own light. It breathes while the app is waiting for something.
struct Hero: View {
    @Environment(\.accessibilityReduceMotion) private var still
    let art: Art
    var waiting = false
    @State private var out = false
    var body: some View {
        ArtIcon(art, size: 84)
            .background {
                Circle().fill(RadialGradient(colors: [art.light.opacity(0.28), art.light.opacity(0)], center: .center, startRadius: 0, endRadius: 115))
                    .frame(width: 230, height: 230).scaleEffect(out ? 0.72 : 1)
            }
            .onAppear { if waiting && !still { withAnimation(.breathe) { out = true } } }
            .accessibilityHidden(true)
    }
}

/// A screen with nothing on it yet: what it is, and what to do.
struct EmptyScreen<More: View>: View {
    @Environment(\.look) private var look
    let art: Art, title: String, text: String
    var waiting = false
    @ViewBuilder var more: More
    var body: some View {
        ViewThatFits(in: .vertical) { stack; ScrollView { stack } }
    }
    private var stack: some View {
        VStack(spacing: 12) {
            Hero(art: art, waiting: waiting).padding(.bottom, 8)
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(text).foregroundStyle(look.muted)
            more
        }
        .multilineTextAlignment(.center).padding(32).frame(maxWidth: 420).frame(maxWidth: .infinity)
    }
}
extension EmptyScreen where More == EmptyView {
    init(art: Art, title: String, text: String, waiting: Bool = false) { self.init(art: art, title: title, text: text, waiting: waiting) { EmptyView() } }
}

/// What a color means, with its shape: a check for done, a cross for failed, a triangle for now, an i for a note.
enum Tone {
    case done, failed, now, note
    var symbol: String {
        switch self { case .done: "checkmark"; case .failed: "xmark"; case .now: "play.fill"; case .note: "info" }
    }
    func color(_ look: Look) -> Color {
        switch self { case .done: look.success; case .failed: look.error; case .now: look.accent; case .note: Hue.blue.top }
    }
}

struct ToneMark: View {
    @Environment(\.look) private var look
    let tone: Tone
    var size: CGFloat = 26
    var body: some View {
        Image(systemName: tone.symbol).font(.system(size: size * 0.46, weight: .heavy)).foregroundStyle(look.well)
            .frame(width: size, height: size).background(tone.color(look), in: Circle())
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}

/// A fixed size on a deck or a designed surface, which follows the text size chosen in Settings as far as there's room.
private struct Sized: ViewModifier {
    @ScaledMetric(relativeTo: .headline) private var grow = 1.0
    let size: CGFloat, weight: Font.Weight
    func body(content: Content) -> some View { content.font(.system(size: size * min(grow, 1.5), weight: weight)) }
}

/// Out of reach of the Mac, keys and controls go gray, but can still be read. One that's pressed lights up to show its cross.
private struct Dims: ViewModifier {
    @Environment(RemoteStore.self) private var store
    let flash: Bool?
    func body(content: Content) -> some View {
        let away = !store.isConnected && flash == nil
        content.saturation(away ? 0.15 : 1).opacity(away ? 0.85 : 1).animation(.fade, value: away)
    }
}

/// How a command ended, over whatever started it: a check or a cross that springs in, and a shake when it failed.
struct EndedOver: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.look) private var look
    /// Just finished: false for worked, true for failed.
    let flash: Bool?
    let size: CGFloat
    func body(content: Content) -> some View {
        content.overlay {
            if let flash {
                ToneMark(tone: flash ? .failed : .done, size: size)
                    // A dark rim, so it stands off a key of any color.
                    .background(Circle().fill(look.well).padding(-2))
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
                    .transition(still ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
            }
        }
    }
}

/// Shakes its head each time `count` goes up. It stands still with Reduce Motion on.
struct Shake: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    let count: Int
    func body(content: Content) -> some View {
        let still = still
        content.keyframeAnimator(initialValue: 0.0, trigger: count) { view, x in
            view.offset(x: still ? 0 : x)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(7, duration: 0.07); CubicKeyframe(-6, duration: 0.09); CubicKeyframe(4, duration: 0.09)
                SpringKeyframe(0, duration: 0.3, spring: Spring(response: 0.25, dampingRatio: 0.5))
            }
        }
    }
}

extension View {
    func sized(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> some View { modifier(Sized(size: size, weight: weight)) }
    func dims(_ flash: Bool? = nil) -> some View { modifier(Dims(flash: flash)) }
    func ended(_ flash: Bool?, size: CGFloat) -> some View { modifier(EndedOver(flash: flash, size: size)) }
    /// Shakes when a run started here fails.
    func shakes(_ flash: Bool?) -> some View { modifier(ShakesOnFailure(flash: flash)) }
}

private struct ShakesOnFailure: ViewModifier {
    let flash: Bool?
    @State private var count = 0
    func body(content: Content) -> some View {
        content.modifier(Shake(count: count)).onChange(of: flash) { _, now in if now == true { count += 1 } }
    }
}

extension AnyTransition {
    /// A deck or a screen comes in from the side and springs into place; the old one fades.
    static func arriving(_ still: Bool) -> AnyTransition {
        still ? .opacity : .asymmetric(insertion: .offset(x: 28).combined(with: .opacity), removal: .opacity)
    }
}
