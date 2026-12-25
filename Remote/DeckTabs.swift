import Foundation
import SurfaceWire

/// This device's own choices. They change nothing on the Mac or on other devices.
public struct DevicePreferences: Codable, Equatable, Sendable {
    /// Decks and surfaces kept out of the tabs, by tab ID. They stay under More.
    public var hidden: Set<String> = []
    /// Tab IDs in the order wanted. Ones not listed follow, in the Mac's order.
    public var order: [String] = []
    public var leftHanded = false
    public var haptics = true
    public var keepAwake = true
    public init() {}
}

/// A deck or designed surface to choose from. A surface's ID starts with "surface:", as the Mac spells it.
public struct SurfaceTab: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var appName: String?
    public var isSurface: Bool { id.hasPrefix(KeyID.surfacePrefix) }
}

public enum DeckTabs {
    /// Every top-level deck and surface, in this device's order.
    public static func all(_ s: SurfaceSnapshot, _ prefs: DevicePreferences) -> [SurfaceTab] {
        let tabs = s.decks.filter { $0.parentID == nil }.map { SurfaceTab(id: $0.id, name: $0.name, appName: $0.appName ?? $0.app) }
            + (s.surfaces ?? []).map { SurfaceTab(id: KeyID.surfacePrefix + $0.id, name: $0.name) }
        let place = Dictionary(prefs.order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return tabs.enumerated().sorted {
            (place[$0.element.id] ?? .max, $0.offset) < (place[$1.element.id] ?? .max, $1.offset)
        }.map(\.element)
    }

    /// Tabs to show, and the rest for More. While an app with decks is in use, other apps' decks wait under More, as
    /// on the browser page. The one on screen is always a tab.
    public static func split(_ s: SurfaceSnapshot, _ prefs: DevicePreferences, selected: String?) -> (tabs: [SurfaceTab], more: [SurfaceTab]) {
        let everything = all(s, prefs)
        let apps = Dictionary(s.decks.map { ($0.id, $0.app) }, uniquingKeysWith: { a, _ in a })
        let working = s.workingApp.flatMap { w in s.decks.contains { $0.parentID == nil && $0.app == w } ? w : nil }
        func shown(_ t: SurfaceTab) -> Bool {
            if t.id == selected { return true }
            if prefs.hidden.contains(t.id) { return false }
            guard let working, let app = apps[t.id] ?? nil else { return true }
            return app == working
        }
        return (everything.filter(shown), everything.filter { !shown($0) })
    }
}
