import SwiftUI
import AppKit
import QuickLook
import Core
import Engine

/// Help > Send Feedback. No form: a question, a line, and a microphone. The line is the session so far, and you point
/// at the moment it happened; while you talk it becomes your voice, and on Send it folds up and fills as the report goes. Everything
/// the app adds can be read and left out, and nothing leaves the Mac until Send.
@MainActor
struct FeedbackWindow: View {
    nonisolated static let id = "feedback"

    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    @State private var recorder = FeedbackRecorder()
    @State private var dropping = false
    @State private var reading = false
    @State private var preview: URL?

    var draft: FeedbackDraft { model.feedback }

    var body: some View {
        @Bindable var draft = model.feedback
        let writing = draft.delivery == nil
        VStack(spacing: 0) {
            FeedbackTextField(text: $draft.message, placeholder: recorder.isRecording ? "Listening…" : "What happened?", onPaste: paste)
                .frame(height: 140).padding(.horizontal, 36).padding(.top, 18)
                .opacity(writing ? 1 : 0)
            SignalLine(timeline: draft.timeline, picked: $draft.moment, recorder: recorder, delivery: draft.delivery, sentAt: draft.sentAt, endLabel: draft.isCrash ? "It quit" : "Now")
            Group {
                tiles.frame(maxHeight: .infinity)
                if let text = recorder.problem ?? draft.problem { problemRow(text) }
                dock
                goesWithIt
            }
            .opacity(writing ? 1 : 0)
        }
        .disabled(!writing)
        .overlay { if let state = draft.delivery { delivery(state).transition(.opacity) } }
        .animation(.fade.unless(calm), value: writing)
        .frame(minWidth: 620, minHeight: 600)
        .background(p.well)
        .overlay {
            if dropping {
                ZStack {
                    Rectangle().fill(p.well.opacity(0.8))
                    RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.accent, lineWidth: 2).padding(6).shadow(color: p.accent, radius: 24)
                    Text("Let go to add it").font(p.ui(28)).foregroundStyle(p.text)
                }
                .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = writing ? urls.filter(\.isFileURL) : []
            draft.add(files)
            return !files.isEmpty
        } isTargeted: { dropping = $0 && writing }
        .quickLookPreview($preview)
        .sheet(isPresented: $reading) { PartsText(draft: draft) { reading = false }.environment(\.palette, p) }
        // Closing the window mid-recording keeps what was said.
        .onDisappear { recorder.stop(); recorder.stopPlaying() }
    }

    // MARK: Attachments

    var tiles: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(draft.attachments) { a in
                        AttachmentTile(attachment: a, playing: recorder.playing == a.url) {
                            if a.kind == .recording { recorder.togglePlaying(a.url) } else { preview = a.url }
                        } remove: { remove(a) }
                        .transition(calm ? .opacity : .scale(scale: 0.8).combined(with: .offset(y: 26)).combined(with: .opacity))
                    }
                    if let offer = draft.offer { OfferTile(offer: offer) { draft.takeOffer() } }
                    if draft.adding > 0 { ProgressView().controlSize(.small).accessibilityLabel("Adding") }
                }
                .padding(.horizontal, 28)
                // Centered while they fit, scrolling once they don't.
                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
            }
            .scrollIndicators(.never)
            .animation(.move.unless(calm), value: draft.attachments.count)
        }
    }

    func problemRow(_ text: String) -> some View {
        HStack(spacing: 10) {
            Text(text).font(p.ui(13)).foregroundStyle(p.error).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if recorder.isDenied { Button("Open settings") { FeedbackRecorder.openSettings() }.buttonStyle(.pbSmall) }
        }
        .padding(.horizontal, 44).padding(.bottom, 14)
    }

    // MARK: Dock

    var dock: some View {
        ZStack {
            HStack(spacing: 10) {
                Menu {
                    Button("Part of the screen or a window…") { Task { await draft.capture(.choose) } }
                    Button("The whole screen, in 3 seconds") { Task { await draft.capture(.screens) } }
                } label: { Image(systemName: "camera.viewfinder").font(.system(size: 18)) }
                    .menuStyle(.button).buttonStyle(DockStyle()).menuIndicator(.hidden).fixedSize()
                    .help("Take a screenshot").accessibilityLabel("Take a screenshot")
                Button { chooseFiles() } label: { Image(systemName: "plus").font(.system(size: 18)) }
                    .buttonStyle(DockStyle()).help("Add files, or drag them in").accessibilityLabel("Add files")
                Spacer()
                Button { send() } label: { Text("Send").font(p.ui(14, .semibold)).padding(.horizontal, 20) }
                    .buttonStyle(DockStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!(draft.canSend || recorder.isRecording) || draft.adding > 0)
            }
            Button { record() } label: { Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill").font(.system(size: 26, weight: .medium)) }
                .buttonStyle(DockStyle(size: 76, fill: recorder.isRecording ? p.error : p.accentFill))
                .help(recorder.isRecording ? "Stop" : "Say it, up to 10 minutes").accessibilityLabel(recorder.isRecording ? "Stop recording" : "Record")
        }
        .padding(.horizontal, 32).padding(.bottom, 12)
    }

    /// A light for each thing the app adds. Click one to leave it out.
    var goesWithIt: some View {
        HStack(spacing: 4) {
            Muted("Goes with it:", size: 12.5)
            ForEach(draft.parts) { part in
                let on = !draft.leftOut.contains(part.id)
                Button { draft.setIncluded(part.id, !on) } label: {
                    HStack(spacing: 7) {
                        Lamp(color: on ? p.ok : nil)
                        Text(part.title).font(p.ui(12.5)).foregroundStyle(on ? p.text : p.muted).strikethrough(!on)
                    }
                    .padding(.horizontal, 7).frame(minHeight: 30).contentShape(Rectangle())
                }
                .buttonStyle(.pbPlain)
                .help(on ? "Leave it out" : "Put it back")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            LinkButton("Read it") { reading = true }.padding(.leading, 6)
        }
        .fixedSize()
        .padding(.bottom, 16)
    }

    // MARK: Sending

    @ViewBuilder func delivery(_ state: FeedbackDraft.Delivery) -> some View {
        VStack(spacing: 14) {
            switch state {
            case .sending(let done):
                title("Sending")
                Muted("\(Int(done * 100))%", size: 14).monospacedDigit()
                Button("Stop") { draft.back() }.buttonStyle(.pbQuiet)
            case .sent:
                title("Sent. Thank you.")
                Muted("Only \(AppInfo.displayName)'s maker can open it.", size: 14)
                Button { close() } label: { action("Done") }.buttonStyle(DockStyle(fill: p.accentFill)).keyboardShortcut(.defaultAction)
            case .failed(let why):
                title("It didn't send")
                Muted("\(why) Everything is still here.", size: 14).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button { draft.send() } label: { action("Try again") }.buttonStyle(DockStyle(fill: p.accentFill)).keyboardShortcut(.defaultAction)
                    if let zip = draft.packed {
                        ShareLink(item: zip) { action("Share") }.buttonStyle(DockStyle())
                        Button { save(zip) } label: { action("Save") }.buttonStyle(DockStyle())
                    }
                }
                if let text = draft.problem { problemRow(text) }
                Button("Back") { draft.back() }.buttonStyle(.pbQuiet)
            }
        }
        // Under the folded line.
        .padding(.top, 320).padding(.horizontal, 44).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func title(_ text: String) -> some View { Text(text).font(p.ui(30)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader) }
    private func action(_ title: String) -> some View { Text(title).font(p.ui(14, .semibold)).padding(.horizontal, 20) }

    func send() {
        recorder.stop(); recorder.stopPlaying()
        draft.send()
    }

    func close() {
        draft.back()
        NSApp.windows.first { $0.identifier?.rawValue.contains(Self.id) == true }?.close()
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

    // MARK: Actions

    func record() {
        if recorder.isRecording { recorder.stop(); return }
        let draft = self.draft, recorder = self.recorder
        Task {
            await recorder.start(into: draft.place(for: "Recording.m4a")) {
                draft.adopt($0, kind: .recording, seconds: recorder.seconds, levels: recorder.shape(24))
            }
        }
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

    nonisolated static func size(_ bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
}

/// A round or pill-shaped control in the feedback window.
private struct DockStyle: ButtonStyle {
    @Environment(\.palette) var p
    @Environment(\.isEnabled) var enabled
    var size: CGFloat = 46
    /// Lit in this color, and glowing. Nil is a quiet one.
    var fill: Color?
    func makeBody(configuration: Configuration) -> some View {
        Hover { hovering in
            configuration.label
                .foregroundStyle(fill == nil ? p.text : p.onAccentFill)
                .frame(minWidth: size, minHeight: size).frame(height: size)
                .background(fill ?? (hovering ? p.raised : p.background), in: Capsule())
                .overlay(Capsule().strokeBorder(p.hairline))
                .compositingGroup()
                .shadow(color: (fill ?? .clear).opacity(hovering ? 0.5 : 0.3), radius: size * 0.4)
                .opacity(enabled ? 1 : p.isDark ? 0.4 : 0.6)
                .answersPress(configuration.isPressed, radius: size / 2)
                .contentShape(Capsule())
        }
    }
}

/// A picture, a recording or a file, with a cross to take it off again.
private struct AttachmentTile: View {
    @Environment(\.palette) var p
    let attachment: FeedbackDraft.Attachment
    let playing: Bool
    let open: () -> Void
    let remove: () -> Void
    private static let height: CGFloat = 84

    var body: some View {
        Hover { hovering in
            Button(action: open) { content }
                .buttonStyle(.pbPlain)
                .help(attachment.name)
                .accessibilityLabel(attachment.kind == .recording ? "\(playing ? "Stop" : "Play") \(attachment.name)" : "Look at \(attachment.name)")
                .overlay(alignment: .topTrailing) {
                    Button(action: remove) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(p.text)
                            .frame(width: 24, height: 24).background(p.raised, in: Circle()).contentShape(Circle())
                    }
                    .buttonStyle(.pbPlain).opacity(hovering ? 1 : 0).offset(x: 9, y: -9).accessibilityLabel("Remove \(attachment.name)")
                }
                .padding(9)
        }
    }

    @ViewBuilder var content: some View {
        if let image = attachment.thumbnail {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: 134, height: Self.height)
                .overlay(alignment: .bottom) { PictureName((attachment.name as NSString).deletingPathExtension) }
                .clipShape(RoundedRectangle(cornerRadius: p.cardCorner))
                .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.border))
                .contentShape(Rectangle())
        } else {
            HStack(spacing: 10) {
                if attachment.kind == .recording {
                    HStack(spacing: 2) {
                        ForEach(Array(attachment.levels.enumerated()), id: \.offset) { _, level in
                            Capsule().fill(playing ? p.ok : p.accent).frame(width: 3, height: 4 + 40 * CGFloat(level))
                        }
                    }
                    Text(FeedbackRecorder.time(attachment.seconds)).font(p.mono(12.5)).foregroundStyle(p.muted)
                } else {
                    Image(systemName: "doc").font(.system(size: 18)).foregroundStyle(p.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(attachment.name).font(p.ui(13, .medium)).foregroundStyle(p.text).lineLimit(1).truncationMode(.middle).frame(maxWidth: 150, alignment: .leading)
                        Muted(FeedbackWindow.size(attachment.size), size: 12)
                    }
                }
            }
            .padding(.horizontal, 16).frame(height: Self.height)
            .background(p.background, in: RoundedRectangle(cornerRadius: p.cardCorner))
            .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.hairline))
            .contentShape(Rectangle())
        }
    }
}

/// What a picture is of, along its foot.
private struct PictureName: View {
    @Environment(\.palette) var p
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View {
        Text(name).font(p.ui(11.5, .medium)).foregroundStyle(p.text).lineLimit(1).truncationMode(.middle)
            .padding(.horizontal, 8).frame(width: 134, height: 24).background(p.well.opacity(0.85))
    }
}

/// The picture saved when the run failed: faint, and not in the report until it's clicked.
private struct OfferTile: View {
    @Environment(\.palette) var p
    let offer: FeedbackDraft.Offer
    let add: () -> Void
    var body: some View {
        Button(action: add) {
            HStack(spacing: 12) {
                Image(nsImage: offer.thumbnail).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 110, maxHeight: 64).opacity(0.7)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add this picture?").font(p.ui(13, .medium)).foregroundStyle(p.text)
                    Muted(offer.app.map { "\($0) when it failed" } ?? "Your screen when it failed", size: 12)
                }
            }
            .padding(.horizontal, 14).frame(height: 84)
            .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.controlBorder, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pbPlain)
        .padding(9)
    }
}

/// The exact text of each part the app adds.
private struct PartsText: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let draft: FeedbackDraft
    let close: () -> Void
    @State private var showing: Feedback.Part.ID = .system
    /// A stack trace runs to thousands of lines, too many to lay out at once.
    private static let most = 40_000

    var body: some View {
        let text = draft.parts.first { $0.id == showing }?.text ?? ""
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                TabStrip(options: draft.parts.map(\.id), selection: $showing) { id in Feedback.Part(id, "").title }
                Button("Copy") {
                    model.copy(text)
                }.buttonStyle(.pbSmall)
                Button("Done", action: close).buttonStyle(.pbSmall).keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if showing == .crash, let summary = CrashReport.summary(ofIPS: text) {
                        Text(summary).font(p.mono(11.5)).foregroundStyle(p.accent).textSelection(.enabled)
                    }
                    Text(String(text.prefix(Self.most))).font(p.mono(11.5)).foregroundStyle(p.text).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Muted("Your home folder's path and account name are taken out. Names of commands, decks and devices are not."
                  + (text.count > Self.most ? " This is the start of it; Copy takes all of it." : ""), size: 12)
        }
        .padding(20)
        .frame(width: 700, height: 540)
        .background(p.well)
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
            .floatingPanel(p, radius: p.cardCorner)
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

/// Large text straight on the window. It leaves dropped files to the window around it, which a TextEditor would type in as paths.
private struct FeedbackTextField: View {
    @Environment(\.palette) var p
    @Binding var text: String
    let placeholder: String
    let onPaste: ([URL], Data?) -> Void
    var body: some View {
        FeedbackTextView(text: $text, font: NSFont(name: p.uiFont, size: 30 * p.textScale) ?? .systemFont(ofSize: 30 * p.textScale),
                         color: NSColor(p.text), caret: NSColor(p.accent), label: "What happened?", onPaste: onPaste)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder).font(p.ui(30)).foregroundStyle(p.muted).padding(.leading, 13).padding(.top, 10)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}

private struct FeedbackTextView: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var color: NSColor
    var caret: NSColor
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
        scroll.autohidesScrollers = true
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
        tv.insertionPointColor = caret
        tv.setAccessibilityLabel(label)
        tv.onPaste = onPaste
    }
}
