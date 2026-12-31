import SwiftUI
import Engine

/// Along the bottom of the window: what's running or what ran last, and which inputs are live. Each light opens
/// the screen where that input is set up. Between them, what you just did is said, where it covers nothing.
struct TransportBar: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        HStack(spacing: 16) {
            // Lights as each run ends, since a quick one is over before its progress shows.
            status.background(Flare(trigger: model.runs.first?.id, color: model.runs.first.map { RunMark.color($0.status, p) }, strength: 0.35, fade: 0.6)
                .padding(.horizontal, -8).padding(.vertical, -5))
            Spacer(minLength: 0)
            ReplyNote().layoutPriority(1)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                light("Shortcuts", .shortcuts, on: model.hotkeysActive && !model.shortcutsPaused, screen: .triggers,
                      help: model.shortcutsPaused ? "Keyboard shortcuts are paused" : model.hotkeysActive ? "Keyboard shortcuts work from any app" : "Keyboard shortcuts need Input Monitoring")
                light("Stream Deck", .streamDeck, on: !model.streamDecks.isEmpty, screen: .connections,
                      help: model.streamDecks.isEmpty ? "No Stream Deck connected" : model.streamDecks.map { model.name(of: $0) }.joined(separator: ", "))
                light("MIDI", .midi, on: !model.midiDevices.isEmpty, screen: .connections,
                      help: model.midiDevices.isEmpty ? "No MIDI device connected" : model.midiDevices.joined(separator: ", "))
                light("Phone", .phone, on: !model.connectedSurfaces.isEmpty, screen: .connections,
                      help: model.connectedSurfaces.isEmpty ? "No phone or tablet connected" : model.connectedSurfaces.map(\.name).joined(separator: ", "))
            }
            .fixedSize()
        }
        .padding(.leading, 16).padding(.trailing, 8)
        .frame(height: p.controlHeight + 8)
        .background(p.sidebar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Status")
    }

    @ViewBuilder var status: some View {
        if let run = model.running.first {
            let done = run.steps.filter { $0.status != .running && $0.status != .pending }.count
            let total = max(run.totalSteps, 1)
            HStack(spacing: 10) {
                Lamp(color: p.accent)
                Text(run.commandName).font(p.ui(12.5, .semibold)).foregroundStyle(p.text).lineLimit(1)
                Text("Step \(min(done + 1, total)) of \(total)").font(p.ui(12.5)).foregroundStyle(p.muted).monospacedDigit().fixedSize()
                ProgressLine(value: Double(done) / Double(total)).frame(width: 120)
                if model.running.count > 1 { Tag("\(model.running.count - 1) more", .accent) }
                Button("Stop") { model.engine.cancel(runID: run.id) }.buttonStyle(.pbSmall)
            }
        } else if let run = model.runs.first {
            Button {
                model.pendingRunID = run.id
                model.screen = .troubleshooting
            } label: {
                HStack(spacing: 8) {
                    RunMark(status: run.status)
                    Text(run.commandName).font(p.ui(12.5, .semibold)).foregroundStyle(p.text).lineLimit(1)
                    Text(run.status == .passed ? "\(run.headline) in \(Self.time(run.durationMs))" : run.headline).font(p.ui(12.5)).foregroundStyle(p.muted).lineLimit(1)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.pbPlain).help("Show this run's log")
        } else {
            Text("Nothing has run yet").font(p.ui(12.5)).foregroundStyle(p.muted)
        }
    }

    static func time(_ ms: Int) -> String {
        ms < 1000 ? "\(ms) ms" : ms < 60_000 ? String(format: "%.1f s", Double(ms) / 1000) : "\(ms / 60_000) min \(ms / 1000 % 60) s"
    }

    func light(_ title: String, _ input: InputLight, on: Bool, screen: Screen, help: String) -> some View {
        Button { model.screen = screen } label: {
            HStack(spacing: 7) {
                // The device itself, lit green with a lamp on it while it's connected.
                Image(systemName: input.symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(on ? p.ok : p.muted.opacity(0.8))
                    .frame(width: 17)
                    .background(Flare(trigger: model.blinks[input] ?? 0, color: p.accent, radius: 6, strength: 0.6, hold: 0.09, fade: 0.25).padding(-3))
                    .overlay(alignment: .topTrailing) { if on { Lamp(color: p.ok, size: 5).offset(x: 3, y: -2) } }
                    .accessibilityHidden(true)
                Text(title).font(p.ui(12)).foregroundStyle(on ? p.text : p.muted)
            }
            .padding(.horizontal, 7).frame(minHeight: p.controlHeight - 4).contentShape(Rectangle())
        }
        .buttonStyle(.pbPlain).help(help)
        .accessibilityLabel("\(title), \(on ? "on" : "off"). \(help)")
    }
}

/// How far a run has got, as a thin lit line.
struct ProgressLine: View {
    @Environment(\.palette) var p
    var value: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(p.raised)
                Capsule().fill(p.accent).frame(width: geo.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// How a run ended: a shape as well as a color, so pass and fail read without color.
struct RunMark: View {
    @Environment(\.palette) var p
    let status: RunRecord.Status
    var body: some View {
        Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(Self.color(status, p))
            .accessibilityLabel(statusText(status))
    }

    private var symbol: String {
        switch status {
        case .passed: return "checkmark"
        case .passedWithErrors: return "exclamationmark"
        case .failed: return "xmark"
        case .running, .queued: return "ellipsis"
        case .stopped, .cancelled: return "stop.fill"
        }
    }

    static func color(_ status: RunRecord.Status, _ p: Palette) -> Color {
        switch status {
        case .passed: return p.ok
        case .passedWithErrors, .running, .queued: return p.accent
        case .failed: return p.error
        case .stopped, .cancelled: return p.muted
        }
    }
}
