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
            if let rounds = Int(ProcessInfo.processInfo.environment["SONICFLOW_FIELD_ROUNDS"] ?? "") {
                try await countWrongFields(model, window, rounds: rounds, folder: folder)
                exit(0)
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

    /// EXPERIMENT: goes through every screen without drawing it, and counts fields whose height isn't their font's.
    @MainActor
    private static func countWrongFields(_ model: AppModel, _ window: NSWindow, rounds: Int, folder: URL) async throws {
        var seen = 0, wrong: [String] = []
        func visit(_ v: NSView, _ name: String) {
            if let f = v as? NSTextField, f.isEditable {
                seen += 1
                if abs(f.bounds.height - f.fittingSize.height) > 2 {
                    wrong.append("\(name) [\(f.stringValue)] font \(f.font?.pointSize ?? 0) given \(f.bounds.height) needs \(f.fittingSize.height)")
                }
            }
            v.subviews.forEach { visit($0, name) }
        }
        for round in 0..<rounds {
            for design in Design.allCases {
                model.prefs.design = design
                for screen in Screen.allCases {
                    model.screen = screen
                    if screen == .library, model.selectedCommandID == nil { model.selectedCommandID = model.library.commands.keys.sorted().first }
                    window.setContentSize(size)
                    try await Task.sleep(nanoseconds: 180_000_000)
                    window.contentView?.layoutSubtreeIfNeeded()
                    if let view = window.contentView { visit(view, "\(round) \(design.rawValue)-\(screen.rawValue)") }
                    let report = ["way \(FieldWay.current.rawValue), round \(round + 1) of \(rounds): \(wrong.count) wrong of \(seen)"] + wrong
                    try report.joined(separator: "\n").write(to: folder.appendingPathComponent("count.txt"), atomically: true, encoding: .utf8)
                }
            }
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
        if ProcessInfo.processInfo.environment["SONICFLOW_SCREENS_FIELDS"] != nil { try await examineFields(in: view, first: png, named: name, folder: folder) }
    }

    /// SONICFLOW_SCREENS_FIELDS=1 looks into text drawn too high in a text field. It writes down how each field is laid
    /// out, then saves two more pictures in `fields`: what the window's layers already hold, which is what a person would see, and the
    /// window drawn again a moment later, if that differs.
    @MainActor
    private static func examineFields(in view: NSView, first: Data, named name: String, folder: URL) async throws {
        let out = folder.appendingPathComponent("fields", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var lines: [String] = []
        func visit(_ v: NSView) {
            if let f = v as? NSTextField, f.isEditable {
                let hint: String = f.placeholderString ?? f.placeholderAttributedString?.string ?? ""
                let title: NSRect = f.cell?.titleRect(forBounds: f.bounds) ?? .zero
                let inside: [String] = f.subviews.map { "\(type(of: $0)) \($0.frame)" }
                var line = "\(name) [\(f.stringValue.isEmpty ? hint : f.stringValue)]"
                line += " window=\(f.convert(f.bounds, to: nil)) bounds=\(f.bounds) fitting=\(f.fittingSize)"
                line += " title=\(title) font=\(f.font?.fontName ?? "-") \(f.font?.pointSize ?? 0)"
                line += " flipped=\(f.isFlipped) editor=\(f.currentEditor() != nil) inside=\(inside)"
                lines.append(line)
            }
            v.subviews.forEach(visit)
        }
        visit(view)
        if let layer = view.layer, let held = view.bitmapImageRepForCachingDisplay(in: view.bounds), let context = NSGraphicsContext(bitmapImageRep: held) {
            layer.render(in: context.cgContext)
            if let png = held.representation(using: .png, properties: [:]) { try png.write(to: out.appendingPathComponent("\(name)-layers.png")) }
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        if let again = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: again)
            if let png = again.representation(using: .png, properties: [:]), png != first {
                lines.append("\(name) DIFFERS when drawn again")
                try png.write(to: out.appendingPathComponent("\(name)-again.png"))
            }
        }
        let log = out.appendingPathComponent("fields.log")
        let before = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        try (before + lines.map { $0 + "\n" }.joined()).write(to: log, atomically: true, encoding: .utf8)
    }
}
