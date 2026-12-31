import Accessibility
import Actions
import AppKit
import SwiftUI

// How the app answers what you do. There are three answers, and every action gets at least one:
//
// 1. The press: every control lights where it was clicked (`answersPress`, `onPress`), in full however short the click was.
// 2. The result: `model.did("Saved Print stems")` shows a small note that names what changed, then goes by itself.
// 3. The hardware: the light for shortcuts, MIDI, Stream Deck or phones along the bottom blinks as input arrives.
//
// `Tests/App/replies.test.js` fails when a new button, copy or save has none. With Reduce Motion, lights still fade but
// nothing moves.

/// A short note that something you did has happened.
struct Reply: Equatable, Identifiable {
    enum Kind {
        case done, added, removed, copied, undone, looking, stopped, off

        var symbol: String {
            switch self {
            case .done: return "checkmark"
            case .added: return "plus"
            case .removed: return "trash"
            case .copied: return "doc.on.doc"
            case .undone: return "arrow.uturn.backward"
            case .looking: return "magnifyingglass"
            case .stopped: return "stop.fill"
            case .off: return "power"
            }
        }
    }

    /// Counts up, so the same words twice in a row are two replies.
    let id: Int
    let text: String
    let kind: Kind
    /// Given while another app was in front, as for the panic key: shown over that app, not in SonicFlow's windows.
    let away: Bool

    /// Long enough to read, and no longer.
    var seconds: Double { min(4, 1.4 + Double(text.count) * 0.03) }
}

/// An input whose light blinks along the bottom of the window.
enum InputLight {
    case shortcuts, streamDeck, midi, phone
    var symbol: String {
        switch self {
        case .shortcuts: return "keyboard"
        case .streamDeck: return "square.grid.3x2.fill"
        case .midi: return "pianokeys"
        case .phone: return "iphone"
        }
    }
}

extension AppModel {
    /// Says that something the person did has happened, such as "Saved Print stems". For what went wrong, or needs
    /// reading, set `toast`, which stays longer.
    func did(_ text: String, _ kind: Reply.Kind = .done) {
        settingsReply?.cancel()
        let last = reply?.id ?? lastReplyID
        lastReplyID = last + 1
        let new = Reply(id: last + 1, text: text, kind: kind, away: !NSApp.isActive && !ScreenTour.isOn)
        reply = new
        AccessibilityNotification.Announcement(text).post()
        // Cleared here and not by a view, so a window opened later doesn't show an old one.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(new.seconds * 1_000_000_000))
            if self?.reply?.id == new.id { self?.reply = nil }
        }
    }

    /// Puts text on the clipboard and says so. `type` adds the same text under a type of the app's own.
    func copy(_ text: String, saying: String = "Copied", type: NSPasteboard.PasteboardType? = nil) {
        NSPasteboard.general.clearContents()
        if let type { NSPasteboard.general.setString(text, forType: type) }
        if NSPasteboard.general.setString(text, forType: .string) { did(saying, .copied) } else { toast = "Couldn't copy that. Try again." }
    }

    /// Asks macOS for a permission and says so, since macOS shows its question only the first time.
    func ask(for permission: Permission) {
        permission.request()
        did("Asked macOS for \(permission.title)", .looking)
    }

    /// Blinks an input's light. A fader sends hundreds of messages a second, so at most eight blinks are.
    func saw(_ light: InputLight) {
        let now = Date()
        if let last = lastBlink[light], now.timeIntervalSince(last) < 0.12 { return }
        lastBlink[light] = now
        blinks[light, default: 0] += 1
    }

    /// Settings you type are saved with each letter: says so once, when the typing stops.
    func settingTyped() {
        settingsReply?.cancel()
        settingsReply = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000)
            if !Task.isCancelled { self?.did("Setting saved") }
        }
    }
}

/// Light that comes on at once each time `trigger` changes, then fades. It plays in full even when the change that set
/// it off was over in a few milliseconds.
struct Flare<T: Equatable>: View {
    let trigger: T
    var color: Color?
    var radius: CGFloat?
    var strength = 0.2
    /// How long it stays lit, and then takes to fade.
    var hold = 0.07, fade = 0.35
    @Environment(\.palette) var p

    var body: some View {
        RoundedRectangle(cornerRadius: radius ?? p.radius).fill(color ?? p.text)
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { light, lit in
                light.opacity(lit * strength)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(1.0, duration: 0.01)
                    LinearKeyframe(1.0, duration: hold)
                    CubicKeyframe(0.0, duration: fade)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PressAnswer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) var calm
    let pressed: Bool
    let radius: CGFloat?
    let outset: CGFloat
    @State private var presses = 0
    func body(content: Content) -> some View {
        content
            .overlay(Flare(trigger: presses, radius: radius).padding(-outset))
            .scaleEffect(pressed && !calm ? 0.97 : 1)
            .animation(.press.unless(calm), value: pressed)
            .onChange(of: pressed) { _, down in if down { presses += 1 } }
    }
}

private struct TapAnswer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) var calm
    let radius: CGFloat?
    let action: () -> Void
    @State private var presses = 0
    func body(content: Content) -> some View {
        let calm = calm
        return content
            .overlay(Flare(trigger: presses, radius: radius))
            // A click is over before a dip could follow it, so it dips and springs back on its own.
            .keyframeAnimator(initialValue: 1.0, trigger: presses) { view, size in
                view.scaleEffect(calm ? 1 : size)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(0.96, duration: 0.07)
                    SpringKeyframe(1.0, duration: 0.4, spring: Spring(response: 0.25, dampingRatio: 0.5))
                }
            }
            .onTapGesture { presses += 1; action() }
            // VoiceOver and Voice Control see a button.
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }
}

extension View {
    /// Lights and dips as it's pressed. Every button style ends with this.
    func answersPress(_ pressed: Bool, radius: CGFloat? = nil, outset: CGFloat = 0) -> some View {
        modifier(PressAnswer(pressed: pressed, radius: radius, outset: outset))
    }

    /// A click on something that isn't a button, such as a key in the deck designer, answered the same way.
    func onPress(radius: CGFloat? = nil, _ action: @escaping () -> Void) -> some View {
        modifier(TapAnswer(radius: radius, action: action))
    }

    /// Shows replies along the bottom of a window or popover of its own.
    func showsReplies() -> some View {
        overlay(alignment: .bottom) { ReplyNote().shadow(color: .black.opacity(0.25), radius: 12, y: 5).padding(.horizontal, 20).padding(.bottom, 16) }
    }
}

/// A button drawn only by its label, such as a row, a picture or a small icon.
struct PBPlainStyle: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    var radius: CGFloat?
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? 1 : 0.5)
            .answersPress(configuration.isPressed, radius: radius, outset: 3)
    }
}

extension ButtonStyle where Self == PBPlainStyle {
    static var pbPlain: PBPlainStyle { PBPlainStyle() }
}

/// The latest reply, in a small capsule that rises, stays a moment and goes. It never takes a click.
struct ReplyNote: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    @Environment(\.controlActiveState) var window
    /// Half circles: the smoother default corners leave a short straight line at each end of something this low.
    private let ends = Capsule(style: .circular)

    var body: some View {
        let reply = window == .inactive && !ScreenTour.isOn ? nil : model.reply.flatMap { $0.away ? nil : $0 }
        ZStack {
            if let reply {
                HStack(spacing: 8) {
                    ReplyMark(reply: reply)
                    Text(reply.text).font(p.ui(13, .medium)).foregroundStyle(p.text).lineLimit(1).truncationMode(.middle)
                }
                .padding(.leading, 6).padding(.trailing, 14).padding(.vertical, 4)
                .background(p.background, in: ends)
                .overlay(ends.strokeBorder(p.border, lineWidth: 1))
                .overlay(Flare(trigger: reply.id, color: reply.color(p), radius: 0).clipShape(ends))
                .transition(calm ? .opacity : .offset(y: 14).combined(with: .opacity))
            }
        }
        .animation(calm ? .fade : .move, value: reply == nil)
        .allowsHitTesting(false)
        // Announced when it was given.
        .accessibilityHidden(true)
    }
}

/// The reply's symbol, which bounces for each new one, so a second save in a row is seen too.
struct ReplyMark: View {
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    let reply: Reply
    var body: some View {
        Image(systemName: reply.kind.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(reply.color(p))
            .symbolEffect(.bounce, value: calm ? 0 : reply.id)
            .frame(width: 20, height: 20).background(p.tint(reply.color(p)), in: Circle())
    }
}

extension Reply {
    func color(_ p: Palette) -> Color {
        switch kind {
        case .done, .added: return p.ok
        case .removed, .stopped, .off: return p.muted
        case .copied, .looking, .undone: return p.info
        }
    }
}
