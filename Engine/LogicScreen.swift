import Foundation

/// What a .logicx project says about itself on disk, without opening it.
public enum LogicProject {
    private static func alternatives(_ project: String) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: project).appendingPathComponent("Alternatives"),
                                                      includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
    }

    /// When it was last saved. The project's own date only changes when something is added at its top level.
    public static func saved(_ project: String) -> Date {
        let files = alternatives(project).map { $0.appendingPathComponent("ProjectData").path } + [project]
        return files.compactMap { (try? FileManager.default.attributesOfItem(atPath: $0))?[.modificationDate] as? Date }.max() ?? .distantPast
    }

    /// Whether Logic kept unsaved work. It then asks which version to open, with no way to cancel, and choosing the saved
    /// one throws the other away. So a project like this is never opened with nobody there.
    public static func hasAutosave(_ project: String) -> Bool {
        alternatives(project).contains { a in
            let kept = try? FileManager.default.contentsOfDirectory(at: a.appendingPathComponent("Autosave"), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            return !(kept ?? []).isEmpty
        }
    }

    /// Two ways to write the same place on disk count as one.
    public static func same(_ a: String, _ b: String) -> Bool { place(a) == place(b) }
    static func place(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path.lowercased() }
}

/// Logic's windows as the bounce queue sees them. Seen in Logic Pro 13.0.1; a window that isn't one of these is a question
/// for a person.
public struct LogicScreen: Equatable, Sendable {
    /// A window or sheet that has to be answered before anything else, or Logic's progress window.
    public struct Panel: Equatable, Sendable {
        public var title = ""
        public var identifier = ""
        public var texts: [String] = []
        public var buttons: [String] = []
        /// The names of the checkboxes that are on.
        public var checked: [String] = []
        public var isProgress = false
        /// In a save window: the folder it shows, by name, and the file name.
        public var folder: String?
        public var fileName: String?
        /// In a save window's Go to Folder sheet: the path typed, and the folder macOS found for it.
        public var goTo: String?
        public var goToFound: String?

        public init(title: String = "", identifier: String = "", texts: [String] = [], buttons: [String] = [], checked: [String] = [], isProgress: Bool = false,
                    folder: String? = nil, fileName: String? = nil, goTo: String? = nil, goToFound: String? = nil) {
            self.title = title; self.identifier = identifier; self.texts = texts; self.buttons = buttons; self.checked = checked; self.isProgress = isProgress
            self.folder = folder; self.fileName = fileName; self.goTo = goTo; self.goToFound = goToFound
        }

        /// The question as a person would read it.
        public var words: String {
            let all = ([title] + texts).filter { !$0.isEmpty }
            return all.isEmpty ? "a window without words" : all.joined(separator: " ")
        }
        /// Whether both are the same question, so an answer meant for one can't go to another.
        /// A window with a title is known by that: its words can change while it's open, such as the disk space a bounce needs.
        public func isSame(as o: Panel) -> Bool {
            title == o.title && identifier == o.identifier && buttons == o.buttons && (goTo == nil) == (o.goTo == nil) && (!title.isEmpty || texts == o.texts)
        }
    }

    public enum Kind: Equatable, Sendable { case bounce, save, goTo, progress, saveChanges, fileExists, autosave, missingFile, other }

    /// Each open project once, by the file its windows show, front first. A project that was never saved has no file: its window's title stands in.
    public var projects: [String]
    /// The one on top, if any.
    public var panel: Panel?

    public init(projects: [String] = [], panel: Panel? = nil) { self.projects = projects; self.panel = panel }

    /// Logic writes Don’t with a curly apostrophe.
    public static func isButton(_ title: String, _ name: String) -> Bool { plain(title) == plain(name) }
    static func plain(_ s: String) -> String { s.replacingOccurrences(of: "’", with: "'") }

    public static func kind(_ p: Panel) -> Kind {
        let buttons = Set(p.buttons.map(plain))
        if p.isProgress { return .progress }
        if p.goTo != nil { return .goTo }
        if p.identifier == "save-panel" { return .save }
        if buttons.isSuperset(of: ["Save", "Don't Save", "Cancel"]) { return .saveChanges }
        if buttons.isSuperset(of: ["Save", "Replace", "Cancel"]) { return .fileExists }
        if buttons.isSuperset(of: ["Saved", "Auto-saved"]) { return .autosave }
        if buttons.isSuperset(of: ["Locate", "Skip All"]) { return .missingFile }
        if p.title.hasPrefix("Bounce “"), buttons.isSuperset(of: ["OK", "Cancel"]) { return .bounce }
        return .other
    }
    public var kind: Kind? { panel.map(Self.kind) }

    /// The first name a question gives in curly quotes, such as the file it can't find.
    public static func quoted(_ p: Panel) -> String? {
        for t in p.texts {
            if let a = t.firstIndex(of: "“"), let b = t[a...].firstIndex(of: "”") { return String(t[t.index(after: a)..<b]) }
        }
        return nil
    }

    /// Whether the panel names this project and no other. Logic writes a name in curly quotes, with .logicx or without.
    public static func names(_ p: Panel, project path: String) -> Bool {
        let file = (path as NSString).lastPathComponent, name = BounceQueue.name(ofSession: path)
        return ([p.title] + p.texts).contains { t in [file, name].contains { t.contains("“\($0)”") } }
    }

    /// The path a project window's title gives when it has no file yet, or nil when it isn't a project's window ("Song.logicx - Tracks").
    public static func unsavedProject(title: String) -> String? { title.contains(" - ") ? title : nil }
}
