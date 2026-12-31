import SwiftUI
import Engine

/// Where each part of the editor the tour points at is on screen.
struct TourSpotKey: PreferenceKey {
    static let defaultValue: [EditorTour.Spot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [EditorTour.Spot: Anchor<CGRect>], nextValue: () -> [EditorTour.Spot: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks a part of the editor the tour can point at.
    func tourSpot(_ spot: EditorTour.Spot) -> some View {
        anchorPreference(key: TourSpotKey.self, value: .bounds) { [spot: $0] }
    }

    /// Draws the tour over the editor while it's open: a ring round the part it's about and a card beside it.
    func editorTourOverlay() -> some View {
        overlayPreferenceValue(TourSpotKey.self) { anchors in
            GeometryReader { geo in EditorTourOverlay(anchors: anchors, proxy: geo) }
        }
    }
}

struct EditorTourOverlay: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    let anchors: [EditorTour.Spot: Anchor<CGRect>]
    let proxy: GeometryProxy

    let cardWidth: CGFloat = 320

    var body: some View {
        if let tour = model.editorTour, let stop = tour.current {
            let rect = anchors[stop.spot].map { proxy[$0] }
            ZStack(alignment: .topLeading) {
                if let rect {
                    RoundedRectangle(cornerRadius: p.radius + 3)
                        .strokeBorder(p.accent, lineWidth: 2)
                        .shadow(color: p.accent.opacity(0.5), radius: 8)
                        .frame(width: rect.width + 8, height: rect.height + 8)
                        .offset(x: rect.minX - 4, y: rect.minY - 4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                card(tour, stop, anchored: rect != nil)
                    .offset(cardOffset(rect))
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .animation(calm ? .fade : .move, value: tour.index)
        }
    }

    /// Below the spot when there's room, else above it, else beside it; centred when the spot isn't on screen.
    func cardOffset(_ rect: CGRect?) -> CGSize {
        let size = proxy.size, cardHeight: CGFloat = 210
        guard let rect else { return CGSize(width: (size.width - cardWidth) / 2, height: max(24, (size.height - cardHeight) / 2)) }
        let x = min(max(12, rect.midX - cardWidth / 2), size.width - cardWidth - 12)
        if rect.maxY + 12 + cardHeight < size.height { return CGSize(width: x, height: rect.maxY + 12) }
        if rect.minY - 12 - cardHeight > 0 { return CGSize(width: x, height: rect.minY - 12 - cardHeight) }
        let side = rect.maxX + 12 + cardWidth < size.width ? rect.maxX + 12 : max(12, rect.minX - 12 - cardWidth)
        return CGSize(width: side, height: min(max(12, rect.minY), size.height - cardHeight - 12))
    }

    func card(_ tour: EditorTour, _ stop: EditorTour.Stop, anchored: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                GroupLabel("Editor tour · \(tour.progress)")
                Spacer()
                Button { model.endEditorTour() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)) }
                    .buttonStyle(.pbPlain).foregroundStyle(p.muted).help("End the tour").accessibilityLabel("End the tour")
            }
            Text(stop.title).font(p.ui(16, .semibold)).foregroundStyle(p.text)
            Text(stop.body).font(p.ui(13)).foregroundStyle(p.text).fixedSize(horizontal: false, vertical: true)
            if !anchored, stop.waitsFor != nil {
                Muted("This part of the editor isn't showing, so you can skip this stop.", size: 12)
            }
            HStack {
                if tour.index > 0 { Button("Back") { model.tour(.back) }.buttonStyle(.pbSmall) }
                Spacer()
                if let hint = stop.hint {
                    Text(hint).font(p.ui(12)).foregroundStyle(p.muted)
                    Button("Skip") { model.skipTourStop() }.buttonStyle(.pbSmall)
                } else {
                    Button(tour.isLast ? "Finish" : "Next") { model.tour(.next) }
                        .buttonStyle(.pbPrimary).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(16)
        .frame(width: cardWidth, alignment: .leading)
        .background(p.surface, in: RoundedRectangle(cornerRadius: p.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.accent.opacity(0.6)))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Editor tour, \(tour.progress): \(stop.title)")
    }
}

/// Offers the tour the first time you open a new macro or script of your own.
struct EditorTourOffer: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var kind: EditorTour.Kind = .macro

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(p.accent)
            Text(kind == .script ? "New to scripts? A one-minute tour writes, checks and tries a first script with you."
                                 : "New to the editor? A one-minute tour builds a first macro with you.").font(p.ui(13)).foregroundStyle(p.text)
            Spacer()
            Button("No thanks") { model.prefs.editorTourDone = true }.buttonStyle(.pbSmall)
            Button("Take the tour") { model.startEditorTour() }.buttonStyle(.pbPrimary)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(p.surface, in: RoundedRectangle(cornerRadius: p.radius))
        .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.border))
    }
}
