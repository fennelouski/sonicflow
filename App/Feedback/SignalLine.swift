import SwiftUI
import Engine

/// One line across the feedback window, in three states: the session so far, with a light for each thing that
/// happened; the voice while recording, like an oscilloscope; and, on Send, drawn together into one small bar that
/// fills as the report goes.
struct SignalLine: View {
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    let timeline: SessionTimeline
    @Binding var picked: SessionLog.Event?
    let recorder: FeedbackRecorder
    /// Nil while it's being written.
    let delivery: FeedbackDraft.Delivery?
    let sentAt: Date?
    let endLabel: String
    @State private var hovered: SessionLog.Event?

    static let height: CGFloat = 210
    private static let y: CGFloat = 92, inset: CGFloat = 44
    /// How many levels fit across the line: about eleven seconds.
    private static let shown = 140

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .topLeading) {
                // With Reduce Motion it still follows the voice, but nothing drifts, pulses or shrinks.
                TimelineView(.animation(minimumInterval: calm ? 0.1 : 1.0 / 60, paused: calm && !recorder.isRecording)) { now in
                    Canvas { ctx, size in draw(&ctx, size: size, at: now.date) }
                }
                .accessibilityHidden(true)
                if delivery == nil {
                    if recorder.isRecording {
                        Text(FeedbackRecorder.time(recorder.seconds)).font(p.mono(20)).foregroundStyle(p.text)
                            .frame(width: w).offset(y: 168).accessibilityLabel("Recording, \(FeedbackRecorder.time(recorder.seconds))")
                    } else {
                        moments(width: w)
                    }
                }
            }
        }
        .frame(height: Self.height)
    }

    // MARK: Moments

    private func x(_ mark: SessionTimeline.Mark, _ width: CGFloat) -> CGFloat { Self.inset + CGFloat(mark.x) * (width - 2 * Self.inset) }

    @ViewBuilder private func moments(width w: CGFloat) -> some View {
        ForEach(timeline.marks, id: \.self) { mark in
            let on = mark.event == picked, ago = SessionTimeline.ago(mark.event.date, from: timeline.end)
            Button { picked = on ? nil : mark.event } label: { Circle().fill(Color.clear).frame(width: 40, height: 40).contentShape(Circle()) }
                .buttonStyle(PBPlainStyle(radius: 20))
                .onHover { over in if over { hovered = mark.event } else if hovered == mark.event { hovered = nil } }
                .accessibilityLabel("\(mark.event.text), \(ago). It happened here")
                .accessibilityAddTraits(on ? .isSelected : [])
                .position(x: x(mark, w), y: Self.y)
        }
        let shown = timeline.marks.first { $0.event == (hovered ?? picked) }
        let ago = shown.map { SessionTimeline.ago($0.event.date, from: timeline.end) }
        if !timeline.marks.isEmpty {
            VStack(spacing: 2) {
                Text(shown?.event.text ?? "When did it happen?").font(p.ui(14, .semibold)).foregroundStyle(p.text).lineLimit(1).truncationMode(.tail)
                Muted(shown == nil ? "Click the moment on the line" : (shown?.event == picked ? "It happened here. " : "") + (ago ?? ""), size: 12.5)
            }
            .frame(width: 320)
            .position(x: min(max(shown.map { x($0, w) } ?? w / 2, 172), max(172, w - 172)), y: 34)
            .allowsHitTesting(false)
            HStack {
                Muted(SessionTimeline.ago(timeline.start, from: timeline.end), size: 12.5)
                Spacer()
                Muted(endLabel, size: 12.5)
            }
            .padding(.horizontal, Self.inset).frame(width: w).offset(y: 128)
        }
    }

    // MARK: Drawing

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, at now: Date) {
        let t = calm ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
        let mid = size.width / 2
        // 0 is the whole line, 1 is the small bar it becomes.
        var pinch = 0.0
        if delivery != nil {
            let s = calm ? 1 : min(1, max(0, now.timeIntervalSince(sentAt ?? .distantPast) / 0.7))
            pinch = 1 - pow(1 - s, 3)
        }
        // After Stop the voice settles back into the line.
        let settle = recorder.isRecording ? 1 : recorder.stopped.map { exp(-max(0, now.timeIntervalSince($0)) * 5) } ?? 0
        let voice = settle > 0.01
        let levels = voice ? Array(recorder.levels.suffix(Self.shown)) : []
        let slip = recorder.isRecording ? min(1, max(0, now.timeIntervalSince(recorder.lastLevel) / 0.08)) : 0

        func level(_ x: Double) -> Double {
            guard voice else { return 0 }
            // The newest level is at the right edge, and the line slides left between levels.
            let i = x / size.width * Double(Self.shown - 1) - Double(Self.shown - levels.count) + slip
            let lo = Int(i.rounded(.down)), part = i - i.rounded(.down)
            let a = levels.indices.contains(lo) ? levels[lo] : 0, b = levels.indices.contains(lo + 1) ? levels[lo + 1] : a
            return (a + (b - a) * part) * settle * min(1, (size.width - x) / 50)
        }
        var line = Path()
        for step in stride(from: 0.0, through: Double(size.width), by: 2) {
            let wave = sin(step * 0.21 + t * 9) * cos(step * 0.043 - t * 3) * level(step) * 84
            let drift = calm ? 0 : sin(step * 0.011 + t * 1.1) * 1.6
            let at = CGPoint(x: mid + (step - mid) * (1 - pinch * 0.93), y: Self.y + (wave + drift) * (1 - pinch))
            if step == 0 { line.move(to: at) } else { line.addLine(to: at) }
        }
        let lit = voice || pinch > 0
        let color = lit ? p.accent : p.controlBorder
        // The bar is dim where the report hasn't gone yet.
        var gone = 1.0
        if case .sending(let done) = delivery { gone = done } else if case .failed = delivery { gone = 0 }
        for (width, opacity) in [(18 + pinch * 22, 0.05), (8 + pinch * 14, 0.12), (2.2 + pinch * 5, delivery == nil ? 1 : 1 - pinch * 0.7)] {
            ctx.stroke(line, with: .color(color.opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        if delivery != nil, gone > 0 {
            ctx.stroke(line.trimmedPath(from: 0, to: gone), with: .color(color.opacity(pinch)), style: StrokeStyle(lineWidth: 2.2 + pinch * 5, lineCap: .round, lineJoin: .round))
        }
        guard !lit else { return }

        // A pulse travels from the start of the session to now.
        if !calm {
            let at = (t * 0.16).truncatingRemainder(dividingBy: 1) * (size.width + 180) - 90
            var pulse = Path()
            pulse.move(to: CGPoint(x: at - 90, y: Self.y)); pulse.addLine(to: CGPoint(x: at + 90, y: Self.y))
            ctx.stroke(pulse, with: .linearGradient(Gradient(colors: [p.text.opacity(0), p.text.opacity(0.7), p.text.opacity(0)]),
                                                    startPoint: CGPoint(x: at - 90, y: Self.y), endPoint: CGPoint(x: at + 90, y: Self.y)), style: StrokeStyle(lineWidth: 2.4))
        }
        for mark in timeline.marks {
            let on = mark.event == picked, over = mark.event == hovered
            let run = mark.event.kind == .failed || mark.event.kind == .passed
            let color = on ? p.accent : mark.event.kind == .failed ? p.error : run ? p.ok : p.controlBorder
            let r: CGFloat = on ? 8 : over ? 7 : run ? 5 : 3.5
            let at = CGPoint(x: x(mark, size.width), y: Self.y)
            func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2)) }
            ctx.fill(disc(r + 5), with: .color(p.well))
            if on || run {
                for (extra, opacity) in [(9.0, 0.08), (5.0, 0.16)] { ctx.fill(disc(r + extra), with: .color(color.opacity(opacity))) }
            }
            ctx.fill(disc(r), with: .color(color))
            if on {
                let k = calm ? 0.3 : (t * 0.7).truncatingRemainder(dividingBy: 1)
                ctx.stroke(disc(12 + k * 22), with: .color(color.opacity(0.6 * (1 - k))), style: StrokeStyle(lineWidth: 1.5))
            }
        }
    }
}
