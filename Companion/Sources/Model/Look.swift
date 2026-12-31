import SwiftUI

/// The Mac's theme, which it sends with every snapshot.
struct Look: Equatable {
    var background, surface, well, border, text, muted, accent, onAccent, success, error: Color
    var radius: CGFloat
    /// The Mac app's corner sizes: small parts, controls, cards and keys, and whole decks. Pills are capsules.
    var smallCorner: CGFloat { radius * 0.625 }
    var cardCorner: CGFloat { radius * 1.5 }
    var bodyCorner: CGFloat { radius * 3 }
    /// An icon's tile, by its size.
    static let tileCorner: CGFloat = 0.28

    static let standard = Look(theme: [:])

    init(theme t: [String: String]) {
        func c(_ key: String, _ fallback: String) -> Color { Color(hex: t[key]) ?? Color(hex: fallback)! }
        background = c("background", "#18212A"); surface = c("surface", "#222E39"); well = c("sidebar", "#10171D"); border = c("border", "#2C3945")
        text = c("text", "#EDF2F5"); muted = c("textMuted", "#A4B1BC"); accent = c("accent", "#F2A93B"); onAccent = c("onAccent", "#141517")
        success = c("success", "#4FD1B5"); error = c("error", "#FF9B8C")
        radius = t["radius"].flatMap { Double($0.replacingOccurrences(of: "px", with: "")) }.map { CGFloat($0) } ?? 8
    }
}

extension Color {
    /// "#RGB", "#RRGGBB" or "#RRGGBBAA".
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), s.hasPrefix("#") else { return nil }
        s.removeFirst()
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        if s.count == 6 { s += "FF" }
        guard s.count == 8, let v = UInt32(s, radix: 16) else { return nil }
        self.init(.sRGB, red: Double(v >> 24 & 255) / 255, green: Double(v >> 16 & 255) / 255, blue: Double(v >> 8 & 255) / 255, opacity: Double(v & 255) / 255)
    }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look.standard }
extension EnvironmentValues { var look: Look { get { self[LookKey.self] } set { self[LookKey.self] = newValue } } }

/// The same three ways to move as the Mac app (App/Design/Motion.swift).
extension Animation {
    static let press = Animation.spring(response: 0.25, dampingFraction: 0.6)
    static let move = Animation.spring(response: 0.34, dampingFraction: 0.74)
    static let fade = Animation.easeInOut(duration: 0.2)
    /// Waiting for something, slowly in and out.
    static let breathe = Animation.easeInOut(duration: 0.9).repeatForever(autoreverses: true)

    /// Nothing travels or grows when the device is asked to reduce motion.
    func unless(_ calm: Bool) -> Animation? { calm ? nil : self }
}

/// The app's main button.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var on
    @Environment(\.accessibilityReduceMotion) private var still
    var quiet = false
    /// Gray until there's something to act on. A press still answers: it shows what's missing.
    var ready = true
    func makeBody(configuration: Configuration) -> some View {
        let quiet = quiet || !ready
        return configuration.label.fontWeight(.semibold)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(!ready ? look.text.opacity(0.8) : quiet ? look.text : look.onAccent)
            .background {
                let shape = RoundedRectangle(cornerRadius: look.radius)
                shape.fill(quiet ? look.surface : look.accent)
                if quiet { shape.fill(look.text.opacity(0.13)) }
                shape.fill(LinearGradient(colors: [.white.opacity(quiet ? 0.08 : 0.18), .clear], startPoint: .top, endPoint: .bottom))
            }
            .opacity(on ? 1 : 0.7)
            .animation(.fade, value: ready)
            .brightness(configuration.isPressed ? 0.12 : 0)
            .scaleEffect(configuration.isPressed && !still ? 0.96 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}
