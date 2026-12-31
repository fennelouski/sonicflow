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
        // One of each control the designer has, with rows and presets to choose from.
        var song = SurfaceSnapshot.LayoutItem(id: "song", kind: "list", x: 16, y: 56, width: 358, height: 306, label: "Song", icon: "sf:flag")
        song.rows = ["Intro", "Verse 1", "Chorus 1", "Verse 2", "Bridge", "Last chorus"].enumerated().map { .init(title: $1, selected: $0 == 2 ? true : nil) }
        var bar = SurfaceSnapshot.LayoutItem(id: "bar", kind: "textField", x: 16, y: 378, width: 358, height: 76, label: "Go to bar")
        bar.keyboard = "number"
        var nudge = fader("nudge", 16, "Nudge", 0.5)
        nudge.y = 470; nudge.width = 358; nudge.height = 72; nudge.relative = true; nudge.touch = nil
        func button(_ id: String, _ x: Int, _ label: String, _ icon: String) -> SurfaceSnapshot.LayoutItem {
            .init(id: id, kind: "button", x: x, y: 558, width: 112, height: 90, label: label, icon: icon)
        }
        var session = SurfaceSnapshot.SurfaceView(id: "demo-session", name: "Session", width: 390, height: 664, items: [
            .init(id: "title", kind: "label", x: 16, y: 16, width: 358, height: 32, label: "Markers"), song, bar, nudge,
            button("add", 16, "Marker", "sf:flag"), button("split", 139, "Split", "sf:scissors"), button("loop", 262, "Loop", "sf:repeat"),
        ])
        session.presets = ["Song", "Podcast", "Film"]; session.preset = "Song"
        // The tile colors a Mac sends (SymbolHue).
        let tile = { (a: String, b: String) in [a, b] }
        snapshot = SurfaceSnapshot(
            macName: "Demo", decks: [mixing, vocal], activeDeckID: mixing.id,
            theme: ["background": "#18212A", "surface": "#222E39", "sidebar": "#10171D", "border": "#2C3945", "text": "#EDF2F5", "textMuted": "#A4B1BC",
                    "accent": "#F2A93B", "onAccent": "#141517", "success": "#4FD1B5", "error": "#FF9B8C", "info": "#8CBBFF", "radius": "8px"],
            iconTiles: ["sf:play.fill": tile("#4CC764", "#188038"), "sf:record.circle": tile("#FF6B6B", "#CF2438"), "sf:repeat": tile("#2FC4B2", "#0A7F78"),
                        "sf:speaker.slash.fill": tile("#FF914D", "#D9480F"), "sf:headphones": tile("#4FA5FF", "#1560CC"), "sf:metronome": tile("#2FC4B2", "#0A7F78"),
                        "sf:flag": tile("#F5B32E", "#C97700"), "sf:scissors": tile("#FF7AB0", "#C92574"), "sf:mic.fill": tile("#FF6B6B", "#CF2438"),
                        "sf:plus": tile("#8497A8", "#4D5E6E"), "sf:list.bullet": tile("#8497A8", "#4D5E6E"), "sf:tuningfork": tile("#AC82FF", "#6638D6")],
            surfaces: [faders, session])
        snapshot.transport = true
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
            let hits = snapshot.decks.flatMap { d in
                d.buttons.filter { $0.opensDeck == nil }.map { b in
                    SearchHit(id: "\(d.id) \(b.position)", title: b.label, subtitle: d.name, icon: b.icon, iconTile: b.icon.flatMap { snapshot.iconTiles?[$0] } ?? ["#8497A8", "#4D5E6E"])
                }
            }
            return [.searchResults(query: q, hits: hits.filter { $0.title.localizedCaseInsensitiveContains(q) })]
        case .run(let id): return [.runFinished(.init(name: "Command", failed: false, message: nil, key: KeyID.command(id)))]
        case .transport(let t): return [.runFinished(.init(name: "Transport", failed: false, message: nil, key: KeyID.transport(t.rawValue)))]
        case .pressItem(let s, let i): return done(KeyID.surface(s, i)) + set(s, i) { $0.active = $0.active != true }
        case .text(let s, let i, _): return done(KeyID.surface(s, i))
        case .row(let s, let i, let row):
            return done(KeyID.row(s, i, row)) + set(s, i) { item in item.rows = item.rows?.enumerated().map { .init(title: $1.title, selected: $0 == row ? true : nil) } }
        case .preset(let s, let name):
            guard let i = snapshot.surfaces?.firstIndex(where: { $0.id == s }) else { return [] }
            snapshot.surfaces![i].preset = name
            return [.snapshot(snapshot)]
        default: return []
        }
    }

    private func done(_ key: String) -> [RemoteEvent] { [.runFinished(.init(name: "Command", failed: false, message: nil, key: key))] }

    private mutating func set(_ surfaceID: String, _ itemID: String, _ change: (inout SurfaceSnapshot.LayoutItem) -> Void) -> [RemoteEvent] {
        guard let s = snapshot.surfaces?.firstIndex(where: { $0.id == surfaceID }),
              let i = snapshot.surfaces?[s].items.firstIndex(where: { $0.id == itemID }) else { return [] }
        change(&snapshot.surfaces![s].items[i])
        return [.snapshot(snapshot)]
    }
}
