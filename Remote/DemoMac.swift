import Foundation
import SurfaceWire

/// A made-up Mac, to look around the app before pairing with a real one. It answers requests the way a Mac would, and
/// runs nothing.
public struct DemoMac: Sendable {
    public private(set) var snapshot: SurfaceSnapshot

    public init() {
        typealias B = SurfaceSnapshot.Button
        let mixing = SurfaceSnapshot.DeckView(id: "demo-mix", name: "Mixing", rows: 4, columns: 3, buttons: [
            B(position: 0, label: "Play", icon: "sf:play.fill"), B(position: 1, label: "Record", icon: "sf:record.circle"),
            B(position: 2, label: "Loop", icon: "sf:repeat"), B(position: 3, label: "Mute", icon: "sf:speaker.slash.fill"),
            B(position: 4, label: "Solo", icon: "sf:headphones"), B(position: 5, label: "Click", icon: "sf:metronome"),
            B(position: 6, label: "Marker", icon: "sf:flag"), B(position: 7, label: "Split", icon: "sf:scissors"),
            B(position: 8, label: "Print mix", color: "#F2A93B", textColor: "#141517", icon: "sf:waveform"),
            B(position: 9, label: "Vocal keys", icon: "sf:mic.fill", opensDeck: "demo-vocal"),
        ])
        let vocal = SurfaceSnapshot.DeckView(id: "demo-vocal", name: "Vocal keys", rows: 2, columns: 2, parentID: "demo-mix", buttons: [
            B(position: 0, label: "New take", icon: "sf:plus"), B(position: 1, label: "Comp", icon: "sf:list.bullet"),
            B(position: 2, label: "Tune", icon: "sf:tuningfork"),
        ])
        func fader(_ id: String, _ x: Int, _ label: String, _ v: Double) -> SurfaceSnapshot.LayoutItem {
            var i = SurfaceSnapshot.LayoutItem(id: id, kind: "fader", x: x, y: 16, width: 80, height: 400, label: label, value: v)
            i.format = "decibels"; i.touch = "drag"
            return i
        }
        var pad = SurfaceSnapshot.LayoutItem(id: "xy", kind: "xyPad", x: 16, y: 432, width: 358, height: 200, label: "Pan and width", value: 0.5)
        pad.valueY = 0.6
        let faders = SurfaceSnapshot.SurfaceView(id: "demo-faders", name: "Faders", width: 390, height: 648, items: [
            fader("f1", 16, "Drums", 0.75), fader("f2", 108, "Bass", 0.7), fader("f3", 200, "Keys", 0.6), fader("f4", 294, "Vocal", 0.8), pad,
        ])
        let tile = { (a: String, b: String) in [a, b] }
        snapshot = SurfaceSnapshot(
            macName: "Demo", decks: [mixing, vocal], activeDeckID: mixing.id,
            theme: ["background": "#18212A", "surface": "#222E39", "sidebar": "#10171D", "border": "#2C3945", "text": "#EDF2F5", "textMuted": "#A4B1BC",
                    "accent": "#F2A93B", "onAccent": "#141517", "success": "#4FD1B5", "error": "#FF9B8C", "info": "#8CBBFF", "radius": "8px"],
            iconTiles: ["sf:play.fill": tile("#4ADE80", "#15803D"), "sf:record.circle": tile("#F87171", "#B91C1C"), "sf:repeat": tile("#60A5FA", "#1D4ED8"),
                        "sf:speaker.slash.fill": tile("#FBBF24", "#B45309"), "sf:headphones": tile("#FBBF24", "#B45309"), "sf:metronome": tile("#A78BFA", "#6D28D9"),
                        "sf:flag": tile("#FB923C", "#C2410C"), "sf:scissors": tile("#F472B6", "#BE185D"), "sf:mic.fill": tile("#F87171", "#B91C1C"),
                        "sf:plus": tile("#4ADE80", "#15803D"), "sf:list.bullet": tile("#60A5FA", "#1D4ED8"), "sf:tuningfork": tile("#A78BFA", "#6D28D9")],
            surfaces: [faders])
    }

    /// What the Mac would send back.
    public mutating func answer(_ request: RemoteRequest) -> [RemoteEvent] {
        switch request {
        case .press(let deckID, let position):
            guard let d = snapshot.decks.firstIndex(where: { $0.id == deckID }),
                  let b = snapshot.decks[d].buttons.firstIndex(where: { $0.position == position }) else { return [] }
            snapshot.decks[d].buttons[b].active.toggle()
            return [.runFinished(.init(name: snapshot.decks[d].buttons[b].label, failed: false, message: nil, key: KeyID.deck(deckID, position))), .snapshot(snapshot)]
        case .fader(let s, let i, let v): return set(s, i) { $0.value = v }
        case .xy(let s, let i, let x, let y): return set(s, i) { $0.value = x; $0.valueY = y }
        case .search(let q):
            let hits = snapshot.decks.flatMap { d in d.buttons.filter { $0.opensDeck == nil }.map { SearchHit(id: "\(d.id) \($0.position)", title: $0.label, subtitle: d.name) } }
            return [.searchResults(query: q, hits: hits.filter { $0.title.localizedCaseInsensitiveContains(q) })]
        default: return []
        }
    }

    private mutating func set(_ surfaceID: String, _ itemID: String, _ change: (inout SurfaceSnapshot.LayoutItem) -> Void) -> [RemoteEvent] {
        guard let s = snapshot.surfaces?.firstIndex(where: { $0.id == surfaceID }),
              let i = snapshot.surfaces?[s].items.firstIndex(where: { $0.id == itemID }) else { return [] }
        change(&snapshot.surfaces![s].items[i])
        return [.snapshot(snapshot)]
    }
}
