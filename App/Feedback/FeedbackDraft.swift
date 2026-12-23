import AppKit
import Observation
import UniformTypeIdentifiers
import Actions
import Core
import Engine

/// The feedback being written: what the person says, the files they add and the text the app gathers for them.
/// Used from the main thread. Closing the window keeps it; sending or starting over clears it. Nothing here
/// goes anywhere on its own: `pack` makes a zip, and the person passes that on.
@Observable
final class FeedbackDraft {
    struct Attachment: Identifiable {
        enum Kind { case picture, recording, file }
        let id = UUID()
        var url: URL
        var kind: Kind
        var size: Int
        var thumbnail: NSImage?
        /// A recording's length, and its loudness from start to end for drawing it.
        var seconds: TimeInterval = 0
        var levels: [Double] = []
        var name: String { url.lastPathComponent }
    }

    /// The last stretch of the session, to point at.
    private(set) var timeline = SessionTimeline([], end: Date())
    /// The point they picked as when it happened. A failure they've come from is picked for them.
    var moment: SessionLog.Event? { didSet { packed = nil; pickedForThem = false } }
    @ObservationIgnored private var pickedForThem = false
    /// It's about a crash, so the line ends there rather than now.
    private(set) var isCrash = false
    var message = "" { didSet { if message != oldValue { packed = nil } } }
    private(set) var attachments: [Attachment] = [] { didSet { packed = nil } }
    private(set) var parts: [Feedback.Part] = [] { didSet { packed = nil } }
    /// Gathered parts the person unticked.
    var leftOut: Set<Feedback.Part.ID> = [] { didSet { packed = nil } }
    /// What went wrong with the last thing they tried, shown in the window.
    var problem: String?
    private(set) var packing = false
    /// The finished zip, until something changes.
    private(set) var packed: URL?
    /// Copies in progress of large files dropped in.
    private(set) var adding = 0

    /// Copies of what was added, so a screenshot dragged from its floating thumbnail is still there later.
    @ObservationIgnored private var folder = FeedbackDraft.newFolder()
    /// Goes up when the draft is cleared, so work still running for the old one is dropped.
    @ObservationIgnored private var generation = 0

    private static func newFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(AppInfo.folderName)-feedback-\(UUID().uuidString)", isDirectory: true)
    }

    /// The picture of the window the app adds by itself. It doesn't count as something the person has said.
    @ObservationIgnored private var ownPicture: UUID?

    /// Something to send, if only the moment.
    var canSend: Bool { !isEmpty || moment != nil }

    /// Nothing from the person yet, so what the app put in can be refreshed.
    var isEmpty: Bool { (moment == nil || pickedForThem) && message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !attachments.contains { $0.id != ownPicture } }
    func setIncluded(_ id: Feedback.Part.ID, _ on: Bool) {
        if on { leftOut.remove(id) } else { leftOut.insert(id) }
    }

    var included: [Feedback.Part] { parts.filter { !leftOut.contains($0.id) } }
    var totalSize: Int { attachments.reduce(0) { $0 + $1.size } + included.reduce(0) { $0 + $1.text.utf8.count } }

    // MARK: Gathering

    /// Fills in the parts the app gathers, fresh each time the window is asked for. `run` is the failed run it's
    /// about; otherwise the latest failures are used. A new draft also gets a picture of the window the person was in.
    func gather(from model: AppModel, run: RunRecord?, crash: CrashReport?) {
        if isEmpty {
            if let old = ownPicture { remove(old) }
            if let shot = Self.pictureOfFrontWindow() {
                add(png: shot, name: "\(AppInfo.displayName) window.png")
                ownPicture = attachments.last?.id
            }
        }
        problem = nil
        lookBack(model.sessionLog, run: run, crash: crash)

        var found: [Feedback.Part] = [.init(.system, Feedback.redact(model.diagnosticText))]
        var session = "This session\n" + model.sessionLog.text
        if crash != nil, let before = model.sessionLog.previousText { session = "The session that crashed\n\(before)\n\(session)" }
        found.append(.init(.session, Feedback.redact(session)))

        let failed = run.map { [$0] } ?? Array(model.runs.filter { $0.status == .failed || $0.status == .passedWithErrors }.prefix(3))
        if !failed.isEmpty {
            let v = ProcessInfo.processInfo.operatingSystemVersion
            let macOS = "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
            // Without the command's own steps, as in Copy report: they can hold anything typed into them.
            found.append(.init(.runs, Feedback.redact(failed.map { r in
                "\(r.startedAt.formatted(date: .abbreviated, time: .standard))\n" + RunReport.markdown(r, appVersion: r.app.flatMap { model.host.appVersion($0) }, macOS: macOS)
            }.joined(separator: "\n"))))
        }
        if let crash, let text = try? String(contentsOf: crash.url, encoding: .utf8) { found.append(.init(.crash, Feedback.redact(text))) }
        parts = found

        // The picture saved when that run failed, if Screen Recording is allowed.
        if let shot = run?.steps.compactMap(\.screenshot).last { add([URL(fileURLWithPath: shot)]) }
        sampleStacks()
    }

    private func lookBack(_ log: SessionLog, run: RunRecord?, crash: CrashReport?) {
        let fresh = isEmpty
        isCrash = crash != nil
        if let crash {
            let quit = SessionLog.Event(.failed, "\(AppInfo.displayName) quit unexpectedly", at: crash.date)
            timeline = SessionTimeline(log.previousEvents + [quit], end: crash.date)
        } else { timeline = SessionTimeline(log.events, end: Date()) }
        guard fresh || run != nil || crash != nil else { return }
        let failures = timeline.marks.map(\.event).filter { $0.kind == .failed }
        // The log keeps whole seconds.
        if let run { moment = failures.last { $0.text.hasPrefix(run.commandName) && abs($0.date.timeIntervalSince(run.finishedAt ?? run.startedAt)) < 2 } }
        else { moment = failures.last { crash != nil || timeline.end.timeIntervalSince($0.date) < 5 * 60 } }
        pickedForThem = true
    }

    /// What every thread of the app is doing now, from macOS's own `sample` tool. Takes about a second; if macOS
    /// won't allow it, there's no stack trace part.
    private func sampleStacks() {
        let now = generation
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("sample-\(UUID().uuidString).txt")
        Task.detached { [weak self] in
            _ = try? await Shell.run("/usr/bin/sample", [String(ProcessInfo.processInfo.processIdentifier), "1", "-file", out.path])
            let text = try? String(contentsOf: out, encoding: .utf8)
            try? FileManager.default.removeItem(at: out)
            guard let text, text.contains("Call graph") else { return }
            let part = Feedback.Part(.trace, Feedback.redact(text))
            await MainActor.run { [weak self] in
                // Too late once Send has been pressed: the report is as they saw it.
                guard let self, self.generation == now, !self.packing, self.packed == nil else { return }
                self.parts = self.parts.filter { $0.id != .trace } + [part]
            }
        }
    }

    // MARK: Attachments

    /// Copies files or folders in. Large ones copy in the background.
    func add(_ urls: [URL], kind: Attachment.Kind? = nil) {
        for url in urls where url.isFileURL {
            let now = generation, dest = place(for: url.lastPathComponent)
            adding += 1
            Task.detached { [weak self] in
                let result = Result { try FileManager.default.copyItem(at: url, to: dest) }
                let size = FeedbackBundle.size(of: dest)
                // By type first, so a session's audio isn't read in to find out it's no picture.
                let image = UTType(filenameExtension: dest.pathExtension)?.conforms(to: .image) == true ? NSImage(contentsOf: dest) : nil
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.adding -= 1
                    guard self.generation == now else { try? FileManager.default.removeItem(at: dest); return }
                    switch result {
                    case .success: self.attachments.append(Attachment(url: dest, kind: kind ?? (image == nil ? .file : .picture), size: size, thumbnail: image))
                    case .failure(let error): self.problem = "Couldn't add \(url.lastPathComponent): \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    func add(png: Data, name: String) {
        let dest = place(for: name)
        do {
            try png.write(to: dest)
            attachments.append(Attachment(url: dest, kind: .picture, size: png.count, thumbnail: NSImage(data: png)))
        } catch { problem = "Couldn't add the picture: \(error.localizedDescription)" }
    }

    /// A finished recording or capture that was written into `place(for:)` directly.
    func adopt(_ url: URL, kind: Attachment.Kind, seconds: TimeInterval = 0, levels: [Double] = []) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        attachments.append(Attachment(url: url, kind: kind, size: FeedbackBundle.size(of: url), thumbnail: kind == .picture ? NSImage(contentsOf: url) : nil,
                                      seconds: seconds, levels: levels))
    }

    func remove(_ id: UUID) {
        guard let i = attachments.firstIndex(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: attachments[i].url)
        attachments.remove(at: i)
    }

    @ObservationIgnored private var names: Set<String> = []

    /// Where a file with this name goes in the draft's folder, renamed if the name is taken.
    func place(for name: String) -> URL {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let free = Feedback.freeName(name, taken: names)
        names.insert(free)
        return folder.appendingPathComponent(free)
    }

    func startOver() {
        // The zip stays where it is: Mail or AirDrop may still be reading it. macOS clears temporary files itself.
        for a in attachments { try? FileManager.default.removeItem(at: a.url) }
        folder = Self.newFolder()
        ownPicture = nil
        generation += 1
        names = []
        attachments = []; parts = []; leftOut = []
        message = ""; moment = nil; problem = nil
    }

    // MARK: Packing

    var feedback: Feedback {
        Feedback(message: message, moment: moment.map { .init($0.kind, Feedback.redact($0.text), at: $0.date) }, parts: included, attachments: attachments.map(\.name))
    }

    /// Makes the zip, or gives back the one already made.
    @MainActor
    func pack() async -> URL? {
        if let packed { return packed }
        guard !packing else { return nil }
        packing = true
        defer { packing = false }
        problem = nil
        let feedback = self.feedback, files = attachments.map(\.url), out = folder.appendingPathComponent("packed", isDirectory: true), now = generation
        do {
            let zip = try await FeedbackBundle.pack(feedback, files: files, into: out)
            guard generation == now else { return nil }
            packed = zip
            return zip
        } catch {
            problem = "Couldn't make the report: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: Pictures

    /// The app's front window, drawn from its own views, which needs no permission.
    static func pictureOfFrontWindow() -> Data? { MainActor.assumeIsolated { drawFrontWindow() } }

    @MainActor
    private static func drawFrontWindow() -> Data? {
        let candidates = [NSApp.keyWindow, NSApp.mainWindow, NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }].compactMap { $0 }
        guard let window = candidates.first(where: { $0.isVisible && !($0 is NSPanel) && $0.identifier?.rawValue.contains(FeedbackWindow.id) != true && $0.styleMask.contains(.titled) }),
              let view = window.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: image)
        return image.representation(using: .png, properties: [:])
    }

    enum Capture { case choose, screens }

    /// Takes a picture with macOS's own screenshot tool, with the feedback window out of the way.
    @MainActor
    func capture(_ what: Capture) async {
        problem = nil
        guard Permission.screenRecording.isGranted else {
            Permission.screenRecording.request()
            problem = "To take pictures of other apps, allow \(AppInfo.displayName) under Screen Recording in System Settings, then reopen it. Or press Shift-Cmd-4 and drag the picture in here."
            return
        }
        let window = NSApp.windows.first { $0.identifier?.rawValue.contains(FeedbackWindow.id) == true }
        window?.orderOut(nil)
        try? await Task.sleep(nanoseconds: 300_000_000)
        // One file a display. The whole-screen kind waits three seconds, long enough to open a menu.
        let count = what == .choose ? 1 : max(1, NSScreen.screens.count)
        let files = (0..<count).map { _ in place(for: "Screenshot.png") }
        _ = try? await Shell.run("/usr/sbin/screencapture", (what == .choose ? ["-i"] : ["-T", "3"]) + files.map(\.path))
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // Nothing is written when they press Escape.
        for f in files { adopt(f, kind: .picture) }
    }
}
