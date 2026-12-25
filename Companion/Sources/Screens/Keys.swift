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
                            RoundedRectangle(cornerRadius: look.radius + 4).fill(look.surface.opacity(0.35)).accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(look.well, in: RoundedRectangle(cornerRadius: 22))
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
    @State private var pulse = false

    var body: some View {
        let own = Color(hex: color)
        let ink = Color(hex: textColor) ?? (active && own == nil ? look.success : look.text)
        let shape = RoundedRectangle(cornerRadius: look.radius + 4)
        GeometryReader { space in
            // Bigger keys, as on an iPad, get a bigger icon and label.
            let side = min(space.size.width, space.size.height)
            let mark = min(max(side * 0.3, 34), 60)
            let hasIcon = !(icon ?? "").isEmpty && !label.isEmpty
            if linesUp && hasIcon && space.size.height > 115 {
                // The icon stays at one height, a little above the middle, and the label hangs under it.
                VStack(spacing: 6) {
                    KeyIcon(name: icon, tile: own == nil, size: mark).frame(height: mark)
                    caption(side).frame(maxHeight: .infinity, alignment: .top)
                }
                .padding(.top, space.size.height * 0.38 - mark / 2)
                .padding([.horizontal, .bottom], 6)
                .frame(width: space.size.width, height: space.size.height)
            } else {
                VStack(spacing: 6) {
                    KeyIcon(name: icon, tile: own == nil, size: mark)
                    if !label.isEmpty { caption(side) }
                }
                .padding(6)
                .frame(width: space.size.width, height: space.size.height)
            }
        }
        .foregroundStyle(ink)
        .background(own ?? look.surface, in: shape)
        .overlay { if let flash { shape.fill((flash ? look.error : look.success).opacity(0.35)) } }
        .overlay {
            shape.strokeBorder(failed ? look.error : active || running ? look.success : .clear, lineWidth: 2)
                .opacity(running && pulse && !still ? 0.25 : 1)
        }
        .overlay(alignment: .topTrailing) { if opens { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(look.muted).padding(8) } }
        .contentShape(shape)
        .onChange(of: running, initial: true) { _, on in
            withAnimation(on ? .easeInOut(duration: 0.6).repeatForever() : .default) { pulse = on }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.isEmpty ? "Key" : label)
        .accessibilityValue(running ? "Running" : failed ? "Failed just now" : active ? "On" : "")
    }

    private func caption(_ side: CGFloat) -> some View {
        Text(label).font(.system(size: min(max(side * 0.11, 15), 22), weight: .semibold))
            .lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.center)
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
                    .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: size * 0.26))
            } else { glyph.resizable().scaledToFit().frame(width: size * 0.75, height: size * 0.75) }
        }
    }

    /// Drawn here when this iOS has the symbol, or else the Mac's picture of it.
    private func image(_ name: String) -> Image? {
        let symbol = String(name.dropFirst(3))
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
