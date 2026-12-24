import XCTest
import Engine
@testable import Themes

final class ThemesTests: XCTestCase {
    func testSixBuiltinsTwoPerDesign() {
        let b = ThemeStore.builtins
        XCTAssertEqual(b.count, 6)
        for d in [Design.console, .studio, .touch] { XCTAssertEqual(b.filter { $0.design == d }.count, 2, d.rawValue) }
        XCTAssertEqual(ThemeStore.defaultTheme.id, "console-amber")
    }

    func testBuiltinsPassAA() {
        for t in ThemeStore.builtins {
            let w = Contrast.check(t)
            XCTAssertTrue(w.isEmpty, "\(t.name): " + w.map(\.message).joined(separator: "; "))
        }
    }

    func testConsoleAmberMatchesTheDesign() {
        let t = ThemeStore.builtins.first { $0.id == "console-amber" }!
        XCTAssertEqual(t.dark.background, "#18212A")
        XCTAssertEqual(t.dark.surface, "#222E39")
        XCTAssertEqual(t.dark.accent, "#F2A93B")
        XCTAssertEqual(t.dark.success, "#4FD1B5")
        XCTAssertEqual(t.dark.error, "#FF9B8C")
    }

    func testControlOutlinesReachThreeToOne() {
        let amber = ThemeStore.defaultTheme.dark
        XCTAssertEqual(amber.effectiveControlBorder, "#74828F", "Console Amber's own control outline")
        XCTAssertGreaterThanOrEqual(Contrast.ratio(amber.effectiveControlBorder, amber.background)!, 3)
        // A theme without one gets an outline worked out from border and text, which passes too.
        var p = amber; p.controlBorder = nil
        XCTAssertGreaterThanOrEqual(Contrast.ratio(p.effectiveControlBorder, p.surface)!, 3)
        XCTAssertGreaterThanOrEqual(Contrast.ratio(p.effectiveControlBorder, p.background)!, 3)
        // A theme's own outline that's too faint is flagged.
        p.controlBorder = "#33373D"
        XCTAssertTrue(Contrast.check(p).contains { $0.foregroundName == "Control border" })
        let high = amber.increasedContrast()
        XCTAssertEqual(high.border, "#74828F")
        XCTAssertGreaterThan(Contrast.ratio(high.textMuted, high.surface)!, Contrast.ratio(amber.textMuted, amber.surface)!)
        XCTAssertEqual(Contrast.mix("#000000", "#FFFFFF", 0.5), "#808080")
    }

    func testContrastMath() {
        XCTAssertEqual(Contrast.ratio("#000000", "#FFFFFF")!, 21, accuracy: 0.01)
        XCTAssertEqual(Contrast.ratio("#FFF", "#FFFFFF")!, 1, accuracy: 0.01)
        var p = ThemeStore.defaultTheme.dark
        p.textMuted = "#44474C"
        let w = Contrast.check(p)
        XCTAssertTrue(w.contains { $0.foregroundName == "Muted text" && $0.backgroundName == "surface" })
        XCTAssertTrue(w.first!.message.contains("needs 4.5:1"))
    }

    func testImportExportRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = ThemeStore(userDirectory: dir)
        var t = ThemeStore.defaultTheme
        t.id = "sunset-brand"; t.name = "Sunset brand"; t.dark.accent = "#FF7A59"
        let file = dir.deletingLastPathComponent().appendingPathComponent("sunset-\(UUID().uuidString).json")
        try store.export(t, to: file)
        let imported = try store.importTheme(from: file)
        XCTAssertEqual(imported, t)
        XCTAssertEqual(store.theme("sunset-brand")?.dark.accent, "#FF7A59")
        XCTAssertEqual(store.themes.count, 7)
    }

    func testPickedAccentsReadInLightMode() {
        for theme in ThemeStore.builtins where theme.hasLight {
            for accent in ["#F2A93B", "#4FD1B5", "#7FB2FF", "#FF9B8C", "#C9A2FF", "#FFFFFF", "#000000"] {
                var t = theme
                t.setAccent(accent)
                XCTAssertTrue(Contrast.check(t.light!).isEmpty, "\(theme.name) with \(accent)")
                XCTAssertGreaterThanOrEqual(Contrast.ratio(t.light!.accent, t.light!.sidebar)!, 4.5)
                XCTAssertEqual(t.dark.accent, accent, "Dark mode keeps the color as picked")
                XCTAssertGreaterThanOrEqual(Contrast.ratio(t.dark.onAccent, t.dark.accent)!, 4.5)
            }
        }
        // One that already reads is left alone, and so is a theme given something that isn't a color.
        var t = ThemeStore.defaultTheme
        t.setAccent("#1D5BB8")
        XCTAssertEqual(t.light?.accent, "#1D5BB8")
        t.setAccent("nonsense")
        XCTAssertEqual(t.light?.accent, "#1D5BB8")
    }

    func testDefaultThemeHasLightColors() {
        var t = ThemeStore.defaultTheme
        t.mode = .light
        XCTAssertEqual(t.palette(darkAppearance: true).background, "#F2F5F7")
    }

    func testPaletteForMode() {
        let studio = ThemeStore.builtins.first { $0.id == "studio-light" }!
        XCTAssertEqual(studio.mode, .auto)
        XCTAssertEqual(studio.palette(darkAppearance: false).background, "#F2F5F7")
        XCTAssertEqual(studio.palette(darkAppearance: true).background, "#18212A")
    }
}
