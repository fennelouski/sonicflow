import SwiftUI
import Engine

/// Along the bottom of the window: what's running or what ran last, and which inputs are live. Each light opens
/// the screen where that input is set up.
struct TransportBar: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        HStack(spacing: 16) {
            status
            Spacer(minLength: 12)
            HStack(spacing: 4) {
                light("Shortcuts", on: model.hotkeysActive && !model.shortcutsPaused, screen: .triggers,
                      help: model.shortcutsPaused ? "Keyboard shortcuts are paused" : model.hotkeysActive ? "Keyboard shortcuts work from any app" : "Keyboard shortcuts need Input Monitoring")
                light("Stream Deck", on: !model.streamDecks.isEmpty, screen: .connections,
                      help: model.streamDecks.isEmpty ? "No Stream Deck connected" : model.streamDecks.map { model.name(of: $0) }.joined(separator: ", "))
                light("MIDI", on: !model.midiDevices.isEmpty, screen: .connections,
                      help: model.midiDevices.isEmpty ? "No MIDI device connected" : model.midiDevices.joined(separator: ", "))
                light("Phone", on: !model.connectedSurfaces.isEmpty, screen: .connections,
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
            .buttonStyle(.plain).help("Show this run's log")
        } else {
            Text("Nothing has run yet").font(p.ui(12.5)).foregroundStyle(p.muted)
        }
    }

    static func time(_ ms: Int) -> String {
        ms < 1000 ? "\(ms) ms" : ms < 60_000 ? String(format: "%.1f s", Double(ms) / 1000) : "\(ms / 60_000) min \(ms / 1000 % 60) s"
    }

    func light(_ title: String, on: Bool, screen: Screen, help: String) -> some View {
        Button { model.screen = screen } label: {
            HStack(spacing: 7) {
                Lamp(color: on ? p.ok : nil)
                Text(title).font(p.ui(12)).foregroundStyle(on ? p.text : p.muted)
            }
            .padding(.horizontal, 7).frame(minHeight: p.controlHeight - 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help)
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
        Image(systemName: look.0).font(.system(size: 10, weight: .bold)).foregroundStyle(look.1)
            .accessibilityLabel(statusText(status))
    }

    private var look: (String, Color) {
        switch status {
        case .passed: return ("checkmark", p.ok)
        case .passedWithErrors: return ("exclamationmark", p.accent)
        case .failed: return ("xmark", p.error)
        case .running, .queued: return ("ellipsis", p.accent)
        case .stopped, .cancelled: return ("stop.fill", p.muted)
        }
    }
}
