import SwiftUI
import Remote
import SurfaceWire

/// A deck's keys, filling the screen as they fill a Stream Deck.
struct DeckGrid: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    let deck: SurfaceSnapshot.DeckView

    var body: some View {
        let keys = Dictionary(deck.buttons.map { ($0.position, $0) }, uniquingKeysWith: { a, _ in a })
        VStack(spacing: 10) {
            ForEach(0..<max(1, deck.rows), id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(0..<max(1, deck.columns), id: \.self) { column in
                        let position = row * deck.columns + column
                        if let b = keys[position] { key(b) } else {
                            RoundedRectangle(cornerRadius: look.cardCorner).fill(look.surface.opacity(0.35)).accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(look.well, in: RoundedRectangle(cornerRadius: look.bodyCorner))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func key(_ b: SurfaceSnapshot.Button) -> some View {
        Button {
            if let sub = b.opensDeck { store.select(sub) } else { store.tick(); store.send(.press(deckID: deck.id, position: b.position)) }
        } label: {
            KeyFace(label: b.label, icon: b.icon, color: b.color, textColor: b.textColor, active: b.active, failed: b.failed ?? false,
                    running: b.running ?? false, opens: b.opensDeck != nil, linesUp: true, flash: store.flashes[KeyID.deck(deck.id, b.position)])
        }
        .buttonStyle(PressStyle())
    }
}

/// How a key looks, on a deck or a designed surface.
struct KeyFace: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    var label: String, icon: String?, color: String?, textColor: String?
    var active = false, failed = false, running = false, opens = false
    /// Keeps the icons of a row level, whatever the length of their labels.
    var linesUp = false
    /// Just finished: false for worked, true for failed.
    var flash: Bool?
    @State private var shakes = 0
    @Environment(RemoteStore.self) private var store

    /// The color of the icon's tile.
    private var glow: Color? { icon.flatMap { store.remote.snapshot?.iconTiles?[$0]?.first }.flatMap { Color(hex: $0) } }

    var body: some View {
        let still = still
        let own = Color(hex: color)
        let ink = Color(hex: textColor) ?? (active && own == nil ? look.success : look.text)
        let shape = RoundedRectangle(cornerRadius: look.cardCorner)
        GeometryReader { space in
            // Bigger keys, as on an iPad, get a bigger icon and label.
            let side = min(space.size.width, space.size.height)
            let mark = min(max(side * 0.3, 34), 60)
            let hasIcon = !(icon ?? "").isEmpty && !label.isEmpty
            if linesUp && hasIcon && space.size.height > 115 {
                // The icon stays at one height, a little above the middle, and the label hangs under it.
                VStack(spacing: 6) {
                    badge(mark, own: own != nil).frame(height: mark)
                    caption(side).frame(maxHeight: .infinity, alignment: .top)
                }
                .padding(.top, space.size.height * 0.38 - mark / 2)
                .padding([.horizontal, .bottom], 6)
                .frame(width: space.size.width, height: space.size.height)
            } else if hasIcon && space.size.height < 80 {
                // A low key on a designed surface: a small icon over one line, or beside the label when it's lower still.
                let stacked = space.size.height >= 54
                let layout = stacked ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 7))
                layout {
                    badge(stacked ? 24 : 26, own: own != nil)
                    Text(label).font(.system(size: stacked ? 13 : 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 6)
                .frame(width: space.size.width, height: space.size.height)
            } else {
                VStack(spacing: 6) {
                    badge(mark, own: own != nil)
                    if !label.isEmpty { caption(side) }
                }
                .padding(6)
                .frame(width: space.size.width, height: space.size.height)
            }
        }
        .foregroundStyle(ink)
        .background {
            // Lit from above, and from within by the icon's color, as on the Mac.
            shape.fill(own ?? look.surface)
            if own == nil, let glow { shape.fill(EllipticalGradient(colors: [glow.opacity(0.3), glow.opacity(0)], center: UnitPoint(x: 0.5, y: 0.3), startRadiusFraction: 0, endRadiusFraction: 0.75)) }
            shape.fill(LinearGradient(colors: [.white.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom))
        }
        .overlay { if !running { shape.strokeBorder(failed ? look.error : active ? look.success : .clear, lineWidth: 2) } }
        .overlay { if running { RunningRing(corner: look.cardCorner).transition(.opacity) } }
        .overlay(alignment: .topTrailing) { if (icon ?? "").isEmpty { mark(26).padding(6) } }
        .animation(.fade, value: running)
        .overlay(alignment: .topTrailing) { if opens { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(look.muted).padding(8) } }
        .contentShape(shape)
        .keyframeAnimator(initialValue: 0.0, trigger: shakes) { key, x in
            key.offset(x: still ? 0 : x)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(7, duration: 0.07); CubicKeyframe(-6, duration: 0.09); CubicKeyframe(4, duration: 0.09)
                SpringKeyframe(0, duration: 0.3, spring: Spring(response: 0.25, dampingRatio: 0.5))
            }
        }
        .onChange(of: flash) { _, now in if now == true { shakes += 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.isEmpty ? "Key" : label)
        .accessibilityValue(running ? "Running" : failed ? "Failed just now" : active ? "On" : "")
    }

    /// The icon, and over it how the command ended, so the label can still be read.
    private func badge(_ size: CGFloat, own: Bool) -> some View {
        KeyIcon(name: icon, tile: !own, size: size).overlay { if !(icon ?? "").isEmpty { mark(size * 0.92) } }
    }

    @ViewBuilder private func mark(_ size: CGFloat) -> some View {
        if let flash { EndMark(failed: flash, size: size).transition(still ? .opacity : .scale(scale: 0.4).combined(with: .opacity)) }
    }

    private func caption(_ side: CGFloat) -> some View {
        Text(label).font(.system(size: min(max(side * 0.11, 15), 22), weight: .semibold))
            .lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.center)
    }
}

/// The light that goes round a key while its command runs, as on a Stream Deck. It stands still with Reduce Motion on.
private struct RunningRing: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    let corner: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner)
        TimelineView(.animation(paused: still)) { now in
            let turn = still ? 0 : (now.date.timeIntervalSinceReferenceDate / 1.2).truncatingRemainder(dividingBy: 1)
            // A dark track under the light, so amber shows on an amber key too.
            shape.strokeBorder(look.well.opacity(0.75), lineWidth: 4)
            if still { shape.strokeBorder(look.accent, lineWidth: 3) }
            if !still {
                shape.strokeBorder(AngularGradient(stops: [.init(color: look.accent.opacity(0), location: 0.5), .init(color: look.accent, location: 1)],
                                                   center: .center, angle: .degrees(turn * 360)), lineWidth: 3)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// How the command ended: a green check or a red cross, over the key for a moment.
private struct EndMark: View {
    @Environment(\.look) private var look
    let failed: Bool
    let size: CGFloat
    var body: some View {
        Image(systemName: failed ? "xmark" : "checkmark").font(.system(size: size * 0.46, weight: .heavy)).foregroundStyle(look.well)
            .frame(width: size, height: size).background(failed ? look.error : look.success, in: Circle())
            // A dark rim, so it stands off a key of any color.
            .background(Circle().fill(look.well).padding(-2))
            .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
            .accessibilityHidden(true)
    }
}

/// An SF Symbol on its color tile, a picture from the Mac's library, or an emoji.
struct KeyIcon: View {
    @Environment(RemoteStore.self) private var store
    var name: String?
    var tile: Bool
    var size: CGFloat = 34
    /// The most room a picture gets. Symbols keep to their tile.
    var picture: CGFloat?

    var body: some View {
        if let name, !name.isEmpty {
            if name.hasPrefix("sf:") { symbol(name) }
            else if let image = KeyPictures.image(store.remote.snapshot?.icons?[name]) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: picture ?? size * 1.3, maxHeight: picture ?? size * 1.3)
            } else if !name.contains("/") && !name.contains(".") { Text(name).font(.system(size: size * 0.75)) }
        }
    }

    @ViewBuilder private func symbol(_ name: String) -> some View {
        let glyph = image(name)
        let colors = store.remote.snapshot?.iconTiles?[name]?.compactMap { Color(hex: $0) } ?? []
        if let glyph {
            if tile && colors.count == 2 {
                glyph.resizable().scaledToFit().padding(size * 0.22).frame(width: size, height: size).foregroundStyle(.white)
                    .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: size * 0.28))
            } else { glyph.resizable().scaledToFit().frame(width: size * 0.75, height: size * 0.75) }
        }
    }

    /// Drawn here when this iOS has the symbol, or else the Mac's picture of it.
    private func image(_ name: String) -> Image? {
        // The metronome looks like a warning sign when it's small, so a row of beats stands in for it, as on the Mac.
        let symbol = name == "sf:metronome" ? "music.quarternote.3" : String(name.dropFirst(3))
        if UIImage(systemName: symbol) != nil { return Image(systemName: symbol) }
        return KeyPictures.image(store.remote.snapshot?.icons?[name]).map { Image(uiImage: $0).renderingMode(.template) }
    }
}

/// Pictures the Mac sends as data: URLs, decoded once.
@MainActor enum KeyPictures {
    private static let cache = NSCache<NSString, UIImage>()
    static func image(_ dataURL: String?) -> UIImage? {
        guard let dataURL, dataURL.hasPrefix("data:image/"), let comma = dataURL.firstIndex(of: ",") else { return nil }
        let key = dataURL as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let d = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])), let image = UIImage(data: d) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}
