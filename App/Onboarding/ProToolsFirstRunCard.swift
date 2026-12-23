import SwiftUI
import Engine
import Actions

/// The setup tour's first run for Pro Tools: solo one of your own tracks, then take the solo off again. Shown only
/// once Pro Tools has answered over its scripting interface with a session open; otherwise the tour is as it was.
struct ProToolsFirstRunCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var offer: ProToolsFirstRun.Offer?
    @State private var track = ""
    @State private var made: Command?
    @State private var running = false
    @State private var result: String?
    @State private var failed = false
    @State private var addingShortcut = false
    @State private var shortcutNote: String?

    var body: some View {
        // A stack rather than a Group: a Group with nothing in it never starts its task.
        VStack(spacing: 0) {
            if let offer { card(offer) }
        }
        .task { await ask() }
    }

    func card(_ offer: ProToolsFirstRun.Offer) -> some View {
        Card {
            SectionTitle(offer.headline)
            Muted("Pick a track to solo. SonicFlow asks Pro Tools directly, so nothing is clicked, and running it again takes the solo off.", size: 13)
            HStack(spacing: 10) {
                Picker("Track", selection: Binding(get: { track }, set: { track = $0; made = nil; result = nil; shortcutNote = nil })) {
                    ForEach(offer.tracks, id: \.self) { Text($0).tag($0) }
                }
                .frame(maxWidth: 320)
                .disabled(running)
                Button(made == nil ? "Save and solo" : "Run again") { run() }.buttonStyle(.pbPrimary).disabled(running)
                Spacer()
            }
            if let result { Text(result).font(p.ui(13)).foregroundStyle(failed ? p.error : p.text).fixedSize(horizontal: false, vertical: true) }
            if let made {
                HStack(spacing: 10) {
                    Button("Give it a shortcut") { addingShortcut = true }.buttonStyle(.pb)
                    Muted(shortcutNote ?? "\u{201C}\(made.name)\u{201D} is in your library. Press keys to run it while Pro Tools is in front.", size: 13)
                }
                .sheet(isPresented: $addingShortcut) {
                    AddShortcutSheet(command: made) { note in
                        if let note { shortcutNote = note }
                        addingShortcut = false
                    }
                }
            }
        }
    }

    /// Off the main thread, since Pro Tools can take a few seconds to answer.
    func ask() async {
        guard offer == nil else { return }
        let found = await Task.detached { ProToolsFirstRun.offer(send: { try PTSLClient.shared.send($0, body: $1) }) }.value
        guard let found else { return }
        track = found.suggested
        offer = found
    }

    func run() {
        let command = made ?? ProToolsFirstRun.make(track: track)
        if made == nil {
            model.save(command)
            made = command
        }
        let engine = model.engine
        let name = track
        running = true
        Task {
            let record = await engine.run(commandID: command.id, options: RunOptions(trigger: "Tour"))
            let now = await Task.detached { ProToolsFirstRun.result(track: name, send: { try PTSLClient.shared.send($0, body: $1) }) }.value
            failed = record.status == .failed
            result = failed ? (record.failure?.message ?? "It didn't run. Troubleshooting says why.") : now
            running = false
        }
    }
}
