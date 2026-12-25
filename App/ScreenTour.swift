import AppKit
import SwiftUI
import Core
import Engine
import Themes

/// Opens every screen in every design and saves a picture of each, then quits. For checking a build, not for people:
///   SONICFLOW_SCREENS=/tmp/screens build/SonicFlow.app/Contents/MacOS/SonicFlow
/// It works on an empty library inside that folder, never reads or saves settings, and leaves the keyboard, MIDI and
/// Stream Decks alone, so it can run beside a SonicFlow in use. `scripts/smoke-app.sh` runs it and checks the result.
enum ScreenTour {
    /// Where the pictures go, or nil when the app was opened normally.
    static let folder: URL? = ProcessInfo.processInfo.environment["SONICFLOW_SCREENS"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }

    static var isOn: Bool { folder != nil }

    /// Every screen has to work at this size.
    /// SONICFLOW_SCREENS_SIZE=900x640 draws them at another size.
    static let size: NSSize = {
        let parts = (ProcessInfo.processInfo.environment["SONICFLOW_SCREENS_SIZE"] ?? "").split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2, parts.allSatisfy({ $0 >= 200 && $0 <= 5000 }) else { return NSSize(width: 1280, height: 720) }
        return NSSize(width: parts[0], height: parts[1])
    }()

    /// SONICFLOW_SCREENS_MODE=light draws them in light colors.
    static let mode: Theme.Mode? = ProcessInfo.processInfo.environment["SONICFLOW_SCREENS_MODE"].flatMap(Theme.Mode.init(rawValue:))

    @MainActor
    static func run(_ model: AppModel) async {
        guard let folder else { return }
        // Written before each screen opens, so after a crash the last line names the screen that did it.
        var log = ""
        func note(_ line: String) {
            log += line + "\n"
            try? log.write(to: folder.appendingPathComponent("tour.log"), atomically: true, encoding: .utf8)
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            note("waiting for the main window")
            let window = try await mainWindow()
            if !Art.missing.isEmpty { throw Problem(message: "Icons missing from the app: \(Art.missing.joined(separator: ", "))") }
            window.setContentSize(size)
            if let mode { model.prefs.mode = mode }

            note("setup")
            try await picture(of: window, named: "setup", in: folder)

            note("installing the Pro Tools pack")
            guard let pack = model.bundledPacks().first(where: { $0.lastPathComponent.contains("pro-tools") }) else {
                throw Problem(message: "No Pro Tools pack in the app bundle.")
            }
            try PackIO.install(try await PackIO.preview(pack, library: model.library), into: model.library)
            model.reload()

            model.prefs.onboarded = true
            if let rounds = Int(ProcessInfo.processInfo.environment["SONICFLOW_SCREENS_ROUNDS"] ?? "") {
                note("counting text fields with the wrong height")
                let wrong = try await countWrongFields(model, window, rounds: rounds, folder: folder)
                note(wrong == 0 ? "done" : "failed: \(wrong) text fields kept the wrong height, listed in fields.txt")
                exit(wrong == 0 ? 0 : 1)
            }
            for design in Design.allCases {
                model.prefs.design = design
                for screen in Screen.allCases {
                    let name = "\(design.rawValue)-\(screen.rawValue)"
                    note(name)
                    model.screen = screen
                    if screen == .library, model.selectedCommandID == nil {
                        model.selectedCommandID = model.library.commands.keys.sorted().first
                    }
                    window.setContentSize(size)
                    // The pack list comes from the website: give it a few seconds, or draw what an offline Mac shows.
                    if screen == .packs {
                        for _ in 0..<20 where model.packIndex == nil { try await Task.sleep(nanoseconds: 250_000_000) }
                    }
                    try await picture(of: window, named: name, in: folder)
                    if design == .console, screen == .library {
                        note("library-dragged")
                        try await dragLibraryLine(in: window)
                        try await picture(of: window, named: "library-dragged", in: folder)
                    }
                }
            }
            note("replies")
            model.prefs.design = .console
            model.screen = .library
            try await checkReplies(model, window, in: folder)
            note("feedback")
            model.gatherFeedback()
            let feedback = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
            feedback.isReleasedWhenClosed = false
            feedback.contentView = NSHostingView(rootView: Themed { FeedbackWindow() }.environment(model))
            feedback.makeKeyAndOrderFront(nil)
            // Its stack trace takes a second to gather.
            try await Task.sleep(nanoseconds: 2_000_000_000)
            try await picture(of: feedback, named: "feedback", in: folder)
            note("done")
            exit(0)
        } catch {
            note("failed: \((error as? Problem)?.message ?? error.localizedDescription)")
            exit(1)
        }
    }

    /// Drags the line between the Library's list and editor left as a person would, with events sent to the window itself.
    @MainActor
    private static func dragLibraryLine(in window: NSWindow) async throws {
        let sidebar: CGFloat = size.width < 1100 ? 92 : 200
        let x = sidebar + LibraryColumns.ideal(in: size.width - sidebar) + 0.5
        let moves: [(NSEvent.EventType, CGFloat)] = [(.leftMouseDown, 0), (.leftMouseDragged, -10), (.leftMouseDragged, -30), (.leftMouseDragged, -60), (.leftMouseUp, -60)]
        // A window that isn't in front takes the first click only to come forward, and this one may be behind others.
        window.makeKey()
        for (type, dx) in moves {
            guard let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: x + dx, y: size.height / 2), modifierFlags: [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1) else { continue }
            NSApp.postEvent(e, atStart: false)
            try await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    /// Clicks the open screen's name in the sidebar, 20 times and as briefly as a click can be, and looks for the light
    /// each click has to give. Then saves pictures of a click and of a reply as they fade: press-0.png on, reply-0.png on, reply-end-0.png on.
    @MainActor
    private static func checkReplies(_ model: AppModel, _ window: NSWindow, in folder: URL) async throws {
        try await Task.sleep(nanoseconds: 1_500_000_000)
        guard let view = window.contentView else { throw Problem(message: "The window has no content.") }
        window.makeKey()
        // The Library, first in the sidebar, under the title bar's height.
        let spot = NSPoint(x: view.bounds.width < 1100 ? 46 : 100, y: view.bounds.height - 54)
        func click() {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let e = NSEvent.mouseEvent(with: type, location: spot, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                                 pressure: type == .leftMouseDown ? 1 : 0) else { continue }
                NSApp.postEvent(e, atStart: false)
            }
        }
        func shot() throws -> NSBitmapImageRep {
            guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw Problem(message: "Couldn't draw a reply.") }
            view.cacheDisplay(in: view.bounds, to: image)
            return image
        }
        /// How bright the sidebar is around the click, on a line across it.
        func light(_ image: NSBitmapImageRep) -> CGFloat {
            let scale = CGFloat(image.pixelsWide) / view.bounds.width
            return stride(from: CGFloat(12), to: spot.x * 2 - 12, by: 4).reduce(0) { sum, x in
                sum + (image.colorAt(x: Int(x * scale), y: Int((view.bounds.height - spot.y) * scale))?.usingColorSpace(.deviceRGB)?.brightnessComponent ?? 0)
            }
        }
        let dark = light(try shot())
        var lit = 0
        for _ in 0..<20 {
            click()
            try await Task.sleep(nanoseconds: 60_000_000)
            if abs(light(try shot()) - dark) > 0.3 { lit += 1 }
            try await Task.sleep(nanoseconds: 700_000_000)
        }
        try "\(lit) of 20 quick clicks lit".write(to: folder.appendingPathComponent("replies.txt"), atomically: true, encoding: .utf8)
        func film(_ name: String, frames: Int) async throws {
            for i in 0..<frames {
                let png = try shot().representation(using: .png, properties: [:])
                try png?.write(to: folder.appendingPathComponent("\(name)-\(i).png"))
                try await Task.sleep(nanoseconds: 40_000_000)
            }
        }
        click()
        try await film("press", frames: 10)
        model.did("Saved New vocal track")
        try await film("reply", frames: 12)
        let given = Date()
        while model.reply != nil {
            if Date().timeIntervalSince(given) > 6 { throw Problem(message: "The reply never went away.") }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try await film("reply-end", frames: 8)
        if lit < 20 { throw Problem(message: "Only \(lit) of 20 quick clicks on the sidebar lit it.") }
    }

    /// SONICFLOW_SCREENS_ROUNDS=12 goes through every screen that many times without drawing it, and counts text fields
    /// with another height than their font needs, soon after the screen opens and a second later. The fault it looks for
    /// hits about one field in a hundred, so one tour can miss it.
    @MainActor
    private static func countWrongFields(_ model: AppModel, _ window: NSWindow, rounds: Int, folder: URL) async throws -> Int {
        var soon = 0, seen = 0, lasting: [String] = []
        for round in 1...max(rounds, 1) {
            for design in Design.allCases {
                model.prefs.design = design
                for screen in Screen.allCases {
                    model.screen = screen
                    if screen == .library, model.selectedCommandID == nil { model.selectedCommandID = model.library.commands.keys.sorted().first }
                    window.setContentSize(size)
                    try await Task.sleep(nanoseconds: 180_000_000)
                    window.contentView?.layoutSubtreeIfNeeded()
                    seen += fields(in: window.contentView).count
                    let now = wrongFields(in: window.contentView)
                    if !now.isEmpty {
                        soon += now.count
                        try await Task.sleep(nanoseconds: 1_000_000_000)
                        lasting += wrongFields(in: window.contentView).map { "\(round) \(design.rawValue)-\(screen.rawValue) \($0)" }
                    }
                    let report = ["Round \(round) of \(rounds): of \(seen) fields, \(soon) wrong at first and \(lasting.count) a second later"] + lasting
                    try report.joined(separator: "\n").write(to: folder.appendingPathComponent("fields.txt"), atomically: true, encoding: .utf8)
                }
            }
        }
        return lasting.count
    }

    @MainActor
    private static func fields(in view: NSView?) -> [NSTextField] {
        guard let view else { return [] }
        if let f = view as? NSTextField { return f.isEditable ? [f] : [] }
        return view.subviews.flatMap { fields(in: $0) }
    }

    @MainActor
    private static func wrongFields(in view: NSView?) -> [String] {
        fields(in: view).filter { abs($0.bounds.height - $0.fittingSize.height) > 2 }.map { f in
            let hint: String = f.stringValue
            return "[\(hint)] font \(f.font?.pointSize ?? 0), height \(f.bounds.height), needs \(f.fittingSize.height)"
        }
    }

    private struct Problem: Error { let message: String }

    @MainActor
    private static func mainWindow() async throws -> NSWindow {
        for _ in 0..<60 {
            if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true && $0.contentView != nil }) { return w }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        throw Problem(message: "The main window didn't open within 15 seconds. Windows: \(NSApp.windows.map { $0.identifier?.rawValue ?? "unnamed" })")
    }

    /// Draws the window's own views, which needs no Screen Recording permission.
    @MainActor
    private static func picture(of window: NSWindow, named name: String, in folder: URL) async throws {
        try await Task.sleep(nanoseconds: 700_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
        guard let view = window.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw Problem(message: "Couldn't draw \(name).")
        }
        view.cacheDisplay(in: view.bounds, to: image)
        guard let png = image.representation(using: .png, properties: [:]) else { throw Problem(message: "Couldn't save \(name).") }
        try png.write(to: folder.appendingPathComponent("\(name).png"))
        let wrong = wrongFields(in: view)
        if !wrong.isEmpty { throw Problem(message: "A text field has the wrong height for its font in \(name): \(wrong.joined(separator: "; "))") }
    }
}
