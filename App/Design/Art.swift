import AppKit
import SwiftUI
import Actions
import Engine

/// The color icons in third_party/art, from Microsoft's Fluent Emoji (MIT). They name places and things: a screen, a
/// card, an empty list. Commands and steps get an IconTile instead, since they come in hundreds.
enum Art: String, CaseIterable {
    case antenna, bolt, book, clapper, clock, cloud, compass, decks, disc, drum, fader, flag, folder, gear, handshake, headphones, history
    case idea, key, keyboard, keys, laptop, library, lock, megaphone, memo, microphone, note, outbox, package, palette, phone, plug, puzzle
    case robot, rocket, scissors, score, search, shoe, speech, stethoscope, stop, sync, target, toolbox, tools, truck, wand

    @MainActor private static var cache: [Art: NSImage] = [:]

    static let location: URL? = {
        if let u = Bundle.main.resourceURL?.appendingPathComponent("Art"), FileManager.default.fileExists(atPath: u.path) { return u }
        // Running from a source checkout.
        var dir = Bundle.main.bundleURL
        for _ in 0..<6 {
            let u = dir.appendingPathComponent("third_party/art")
            if FileManager.default.fileExists(atPath: u.path) { return u }
            dir.deleteLastPathComponent()
        }
        return nil
    }()

    @MainActor var image: NSImage? {
        if let hit = Self.cache[self] { return hit }
        guard let url = Self.location?.appendingPathComponent("\(rawValue).png"), let image = NSImage(contentsOf: url) else { return nil }
        Self.cache[self] = image
        return image
    }

    /// Icons that didn't come along in the app.
    @MainActor static var missing: [String] { allCases.filter { $0.image == nil }.map(\.rawValue) }

    /// For an app that isn't on this Mac, and for its packs.
    static func forApp(_ bundleID: String?) -> Art {
        switch bundleID.map(AppFamily.canonical) {
        case "com.avid.ProTools"?: return .fader
        case "com.apple.logic10"?: return .keys
        case "com.ableton.live"?: return .drum
        case "com.izotope.RX"?: return .wand
        case "com.steinberg.cubase"?: return .score
        case "com.steinberg.nuendo"?: return .clapper
        case nil: return .package
        default: return .laptop
        }
    }
}

/// One of the color icons. It says nothing by itself, so screen readers skip it: the words beside it name the thing.
struct ArtIcon: View {
    @Environment(\.palette) var p
    let art: Art
    var size: CGFloat = 20
    init(_ art: Art, size: CGFloat = 20) { self.art = art; self.size = size }
    var body: some View {
        Group {
            if let image = art.image { Image(nsImage: image).resizable().interpolation(.high).scaledToFit() } else { Color.clear }
        }
        .frame(width: size, height: size)
        // Some are pale: a thin shadow draws their edge on light panels.
        .shadow(color: .black.opacity(p.isDark ? 0.25 : 0.4), radius: size < 24 ? 0.5 : 1.5, y: size < 24 ? 0.5 : 1)
        .accessibilityHidden(true)
    }
}

/// An app's own icon, from this Mac. An app that isn't installed gets a color icon that suits it, faded where `fades` is set.
struct AppIcon: View {
    let bundleID: String?
    var size: CGFloat = 32
    var fades = false
    /// Apps that aren't on this Mac are kept as nil, so lists don't look for them again and again.
    @MainActor private static var cache: [String: NSImage?] = [:]

    @MainActor static func image(_ bundleID: String) -> NSImage? {
        if let hit = cache[bundleID] { return hit }
        let image = MacActions.installedURL(bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
        cache.updateValue(image, forKey: bundleID)
        return image
    }

    var body: some View {
        if let bundleID, let image = Self.image(bundleID) {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
        } else {
            ArtIcon(Art.forApp(bundleID), size: size * 0.86).frame(width: size, height: size)
                .saturation(fades ? 0.35 : 1).opacity(fades ? 0.7 : 1)
        }
    }
}

extension Screen {
    var art: Art {
        switch self {
        case .library: return .library
        case .packs: return .package
        case .decks: return .decks
        case .surfaces: return .phone
        case .triggers: return .bolt
        case .team: return .handshake
        case .branding: return .palette
        case .sync: return .sync
        case .connections: return .keys
        case .settings: return .gear
        case .troubleshooting: return .stethoscope
        case .help: return .idea
        }
    }
}

extension SymbolHue {
    var gradient: LinearGradient { LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom) }
}
