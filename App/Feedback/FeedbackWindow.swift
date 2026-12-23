import SwiftUI
import AppKit
import QuickLook
import Core
import Engine

/// Help > Send Feedback. Say it, record it, show it: the app adds the versions, session and stack trace. Every part
/// can be read and left out, and nothing leaves the Mac until the person passes the report on.
@MainActor
struct FeedbackWindow: View {
    nonisolated static let id = "feedback"

    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var recorder = FeedbackRecorder()
    @State private var dropping = false
    @State private var showing: Feedback.Part?
    @State private var preview: URL?

    /// Set in Info.plist when the app is built, so the address isn't in the source. Empty shows Share and Save only.
    static var email: String? { setting("PBFeedbackEmail") }
    static var project: String? { setting("PBProjectURL") }
    private static func setting(_ key: String) -> String? {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    var draft: FeedbackDraft { model.feedback }

    var body: some View {
        @Bindable var draft = model.feedback
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageTitle(eyebrow: nil, title: "Send feedback")
                    ChoiceRow(options: Feedback.Kind.allCases, selection: $draft.kind, fills: true) { $0.title }
                    FeedbackTextField(text: $draft.message, placeholder: placeholder, onPaste: paste)
                        .frame(height: 130)
                    addButtons
                    if recorder.isRecording { recordingRow }
                    if let text = recorder.problem ?? draft.problem { problemRow(text) }
                    if !draft.attachments.isEmpty || draft.adding > 0 { attachmentList }
                    gathered
                }
                .padding(24)
            }
            footer
        }
        .frame(minWidth: 560, minHeight: 520)
        .background(p.background)
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 12).strokeBorder(p.accent, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .background(p.tint(p.accent), in: RoundedRectangle(cornerRadius: 12))
                    .overlay { Text("Drop to add").font(p.ui(17, .semibold)).foregroundStyle(p.text) }
                    .padding(8).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            draft.add(files)
            return !files.isEmpty
        } isTargeted: { dropping = $0 }
        .quickLookPreview($preview)
        .sheet(item: $showing) { part in PartText(part: part) { showing = nil }.environment(\.palette, p) }
        // Closing the window mid-recording keeps what was said.
        .onDisappear { recorder.stop(); recorder.stopPlaying() }
    }

    var placeholder: String {
        switch draft.kind {
        case .problem: return "What happened, and what did you expect?"
        case .idea: return "What would you like it to do?"
        case .other: return "What's on your mind?"
        }
    }

    // MARK: Adding

    var addButtons: some View {
        HStack(spacing: 8) {
            Button { record() } label: { Label(recorder.isRecording ? "Stop" : "Record", systemImage: recorder.isRecording ? "stop.fill" : "mic.fill") }
                .buttonStyle(.pb).help("Say it instead of typing it, up to 10 minutes")
            Menu {
                Button("Part of the screen or a window…") { Task { await draft.capture(.choose) } }
                Button("The whole screen, in 3 seconds") { Task { await draft.capture(.screens) } }
            } label: { MenuLabel("Screenshot", icon: "camera.fill") }.pbMenu()
            Button { chooseFiles() } label: { Label("Add files", systemImage: "paperclip") }.buttonStyle(.pb)
            Spacer(minLength: 8)
            Muted("or drag them in", size: 13)
        }
    }

    var recordingRow: some View {
        HStack(spacing: 12) {
            Lamp(color: p.error, size: 9)
            Text(FeedbackRecorder.time(recorder.seconds)).font(p.mono(13)).foregroundStyle(p.text)
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(recorder.levels.enumerated()), id: \.offset) { _, level in
                    Capsule().fill(p.accent).frame(width: 3, height: 3 + 23 * CGFloat(level))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .trailing).accessibilityHidden(true)
            Button("Stop") { recorder.stop() }.buttonStyle(.pbPrimary)
        }
        .padding(12)
        .background(p.well, in: RoundedRectangle(cornerRadius: p.radius + 2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Recording")
    }

    func problemRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.error).accessibilityHidden(true)
            Text(text).font(p.ui(13)).foregroundStyle(p.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if recorder.isDenied { Button("Open settings") { FeedbackRecorder.openSettings() }.buttonStyle(.pbSmall) }
        }
    }

    var attachmentList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(draft.attachments.enumerated()), id: \.element.id) { i, a in
                Row(divider: i > 0) {
                    if let image = a.thumbnail {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: 64, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
                    } else {
                        IconTile(symbol: a.kind == .recording ? "waveform" : "doc", size: 34).frame(width: 64)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(p.ui(13, .medium)).foregroundStyle(p.text).lineLimit(1).truncationMode(.middle)
                        Muted(Self.size(a.size), size: 12)
                    }
                    Spacer(minLength: 8)
                    if a.kind == .recording {
                        Button(recorder.playing == a.url ? "Stop" : "Play") { recorder.togglePlaying(a.url) }.buttonStyle(.pbSmall)
                    } else {
                        Button("Look") { preview = a.url }.buttonStyle(.pbSmall).accessibilityLabel("Look at \(a.name)")
                    }
                    Button { remove(a) } label: { Image(systemName: "xmark") }.buttonStyle(.pbQuiet).help("Remove").accessibilityLabel("Remove \(a.name)")
                }
            }
            if draft.adding > 0 { Row { ProgressView().controlSize(.small); Muted("Adding…", size: 13) } }
        }
    }

    // MARK: Gathered

    var gathered: some View {
        Card {
            SectionTitle("Included to help find the cause")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(draft.parts) { part in
                    HStack {
                        CheckRow(part.title, isOn: Binding(get: { !draft.leftOut.contains(part.id) }, set: { draft.setIncluded(part.id, $0) }))
                        Spacer(minLength: 8)
                        Button("Read") { showing = part }.buttonStyle(.pbSmall).accessibilityLabel("Read \(part.title)")
                    }
                }
            }
            Muted("Your home folder's path and your account name are taken out. Names of commands, decks and devices are not.", size: 12)
        }
    }

    // MARK: Sending

    var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let zip = draft.packed {
                HStack(spacing: 10) {
                    IconTile(symbol: "doc.zipper", size: 34, color: p.ok)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your report is ready").font(p.ui(13, .semibold)).foregroundStyle(p.text)
                        let bytes = FeedbackBundle.size(of: zip)
                        // Gmail, Outlook and iCloud all stop at 20 to 25 MB.
                        Muted(bytes > 20_000_000 ? "\(Self.size(bytes)), which is too big for most email. Share it another way, or save it."
                              : "\(Self.size(bytes)). Drag it anywhere, or:", size: 12)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .onDrag { NSItemProvider(contentsOf: zip) ?? NSItemProvider() }
                HStack(spacing: 8) {
                    if Self.email != nil { Button("Email it") { email(zip) }.buttonStyle(.pbPrimary) }
                    ShareLink(item: zip) { Text("Share…") }.buttonStyle(PBButtonStyle(primary: Self.email == nil))
                    Button("Save…") { save(zip) }.buttonStyle(.pb)
                    if let project = Self.project {
                        Button("Post on GitHub") { post(to: project) }.buttonStyle(.pb)
                            .help("Opens a new public issue with what you wrote. The report itself isn't attached unless you drag it in.")
                    }
                    Spacer(minLength: 8)
                    Button("Done") { finish() }.buttonStyle(.pb)
                }
            } else {
                HStack(spacing: 12) {
                    Muted("Nothing leaves this Mac until you send it. \(Self.size(draft.totalSize))", size: 12)
                    Spacer(minLength: 8)
                    if !draft.isEmpty { Button("Start over") { startOver() }.buttonStyle(.pbQuiet) }
                    Button(draft.packing ? "Packing…" : "Send…") { send() }.buttonStyle(.pbPrimary)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled((draft.isEmpty && !recorder.isRecording) || draft.packing || draft.adding > 0)
                }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
        .background(p.sidebar)
    }

    func send() {
        recorder.stop()
        Task { @MainActor in
            // With an address built in, one click opens the email. The other ways stay in the footer.
            if let zip = await draft.pack(), Self.email != nil { email(zip) }
        }
    }

    func email(_ zip: URL) {
        let items: [Any] = ["\(draft.message)\n\n", zip]
        guard let service = NSSharingService(named: .composeEmail), service.canPerform(withItems: items) else {
            draft.problem = "This Mac has no mail app set up. Save the report and attach it to an email to \(Self.email ?? "us")."
            return
        }
        service.recipients = Self.email.map { [$0] } ?? []
        service.subject = draft.feedback.subject
        service.perform(withItems: items)
    }

    func save(_ zip: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = zip.lastPathComponent
        guard panel.runModal() == .OK, let to = panel.url else { return }
        do {
            // The panel has already asked about replacing a file of that name.
            if FileManager.default.fileExists(atPath: to.path) { try FileManager.default.removeItem(at: to) }
            try FileManager.default.copyItem(at: zip, to: to)
            NSWorkspace.shared.activateFileViewerSelecting([to])
        } catch { draft.problem = "Couldn't save the report: \(error.localizedDescription)" }
    }

    func post(to project: String) {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if let url = draft.feedback.issueURL(project: project, macOS: "\(v.majorVersion).\(v.minorVersion)") { NSWorkspace.shared.open(url) }
    }

    func finish() {
        recorder.stopPlaying()
        draft.startOver()
        NSApp.windows.first { $0.identifier?.rawValue.contains(Self.id) == true }?.close()
    }

    // MARK: Actions

    func startOver() {
        recorder.stop(); recorder.stopPlaying()
        draft.startOver()
        model.gatherFeedback()
    }

    func record() {
        if recorder.isRecording { recorder.stop(); return }
        let draft = self.draft
        Task { await recorder.start(into: draft.place(for: "Recording.m4a")) { draft.adopt($0, kind: .recording) } }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.prompt = "Add"
        if panel.runModal() == .OK { draft.add(panel.urls) }
    }

    func paste(files: [URL], picture: Data?) {
        if !files.isEmpty { draft.add(files) } else if let picture { draft.add(png: picture, name: "Pasted picture.png") }
    }

    func remove(_ a: FeedbackDraft.Attachment) {
        if recorder.playing == a.url { recorder.stopPlaying() }
        draft.remove(a.id)
    }

    static func size(_ bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
}

/// The exact text of a gathered part.
private struct PartText: View {
    @Environment(\.palette) var p
    let part: Feedback.Part
    let close: () -> Void
    /// A stack trace runs to thousands of lines, too many to lay out at once.
    private static let most = 40_000

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(part.title)
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(part.text, forType: .string)
                }.buttonStyle(.pbSmall)
                Button("Done", action: close).buttonStyle(.pbSmall).keyboardShortcut(.cancelAction)
            }
            if let summary = part.id == .crash ? CrashReport.summary(ofIPS: part.text) : nil {
                Text(summary).font(p.mono(11.5)).foregroundStyle(p.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                Text(String(part.text.prefix(Self.most))).font(p.mono(11.5)).foregroundStyle(p.text).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .background(p.well, in: RoundedRectangle(cornerRadius: p.radius))
            if part.text.count > Self.most { Muted("The start of it. Copy takes all of it.", size: 12) }
        }
        .padding(20)
        .frame(width: 680, height: 540)
        .background(p.background)
    }
}

/// Shown after a crash, until it's answered.
struct CrashNotice: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.openWindow) var openWindow
    var body: some View {
        if let crash = model.crashToReport {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(p.accent).accessibilityHidden(true)
                Text("\(AppInfo.displayName) quit unexpectedly last time. Tell us what you were doing?").font(p.ui(13)).foregroundStyle(p.text)
                Button("Send feedback") {
                    model.gatherFeedback(crash: crash)
                    model.crashToReport = nil
                    openWindow(id: FeedbackWindow.id)
                }.buttonStyle(.pbPrimary)
                Button("Not now") { model.crashToReport = nil }.buttonStyle(.pbSmall)
            }
            .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
            .floatingPanel(p, radius: 12)
            .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
            .padding(.top, 14).padding(.horizontal, 20)
        }
    }
}

/// Help > Send Feedback…
struct SendFeedbackMenuItem: View {
    @Environment(\.openWindow) var openWindow
    let model: AppModel
    var body: some View {
        Button("Send Feedback…") { model.gatherFeedback(); openWindow(id: FeedbackWindow.id) }
            .keyboardShortcut("b", modifiers: [.command, .option])
    }
}

/// A plain text box that leaves dropped files to the window around it, which a TextEditor would type in as paths.
private struct FeedbackTextField: View {
    @Environment(\.palette) var p
    @Binding var text: String
    let placeholder: String
    let onPaste: ([URL], Data?) -> Void
    var body: some View {
        FeedbackTextView(text: $text, font: NSFont(name: p.uiFont, size: 14 * p.textScale) ?? .systemFont(ofSize: 14 * p.textScale),
                         color: NSColor(p.text), label: placeholder, onPaste: onPaste)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder).font(p.ui(14)).foregroundStyle(p.muted).padding(.leading, 13).padding(.top, 10)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background(p.well, in: RoundedRectangle(cornerRadius: p.radius))
            .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.controlBorder))
    }
}

private struct FeedbackTextView: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var color: NSColor
    var label: String
    var onPaste: ([URL], Data?) -> Void

    final class TextView: NSTextView {
        var onPaste: ([URL], Data?) -> Void = { _, _ in }

        override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [] }
        override func updateDragTypeRegistration() { unregisterDraggedTypes() }

        /// Files or a picture on the clipboard, such as a screenshot taken with Control-Shift-Cmd-4.
        private var pasted: ([URL], Data?)? {
            let board = NSPasteboard.general
            let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
            if !files.isEmpty { return (files, nil) }
            guard board.string(forType: .string) == nil, let tiff = NSImage(pasteboard: board)?.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
            return ([], png)
        }

        override func paste(_ sender: Any?) {
            if let (files, picture) = pasted { onPaste(files, picture) } else { pasteAsPlainText(sender) }
        }

        override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
            if item.action == #selector(paste(_:)), pasted != nil { return true }
            return super.validateUserInterfaceItem(item)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: FeedbackTextView
        init(_ parent: FeedbackTextView) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let tv = notification.object as? NSTextView { parent.text = tv.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let tv = TextView()
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.delegate = context.coordinator
        tv.isVerticallyResizable = true
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainerInset = NSSize(width: 8, height: 10)
        scroll.documentView = tv
        update(tv)
        // The window opens ready to type in.
        DispatchQueue.main.async { tv.window?.makeFirstResponder(tv) }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let tv = scroll.documentView as? TextView { update(tv) }
    }

    private func update(_ tv: TextView) {
        if tv.string != text { tv.string = text }
        if tv.font != font { tv.font = font }
        tv.textColor = color
        tv.insertionPointColor = color
        tv.setAccessibilityLabel(label)
        tv.onPaste = onPaste
    }
}
