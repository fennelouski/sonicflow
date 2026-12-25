#if os(macOS)
import AppKit
import ApplicationServices
import Engine

/// Reads and answers Logic Pro's windows for the bounce queue. Names and layouts are Logic Pro 13.0.1's.
struct LogicWindows: LogicControl {
    static let bundleID = "com.apple.logic10"
    let ctx: RunContext
    private let folder = SavedFolder()

    init(ctx: RunContext, launch: Bool = false) throws {
        try MacActions.requireAccessibility()
        guard MacActions.running(Self.bundleID) != nil || MacActions.installedURL(Self.bundleID) != nil else { throw AutomationError.appNotInstalled(Self.bundleID) }
        guard launch || MacActions.running(Self.bundleID) != nil else { throw AutomationError.appNotRunning(Self.bundleID) }
        self.ctx = ctx
    }

    private func app() throws -> (node: AXNode, app: NSRunningApplication) {
        guard let a = MacActions.running(Self.bundleID) else { throw AutomationError.appNotRunning(Self.bundleID) }
        return (AXNode.app(pid: a.processIdentifier), a)
    }

    // MARK: Reading

    private struct NoAnswer: Error {}

    /// An attribute, or nil when there's none. A Logic too busy to answer isn't the same as one with nothing open, so that throws.
    /// Some controls answer one attribute with an error every time (the Bounce window's position fields have no identifier
    /// that way). `inPanel` takes that as none.
    private static func read(_ n: AXNode, _ name: String, inPanel: Bool = false) throws -> CFTypeRef? {
        var v: CFTypeRef?
        switch AXUIElementCopyAttributeValue(n.element, name as CFString, &v) {
        case .success: return v
        case .noValue, .attributeUnsupported: return nil
        case .failure where inPanel: return nil
        default: throw NoAnswer()
        }
    }
    private static func text(_ n: AXNode, _ name: String, inPanel: Bool = false) throws -> String { try read(n, name, inPanel: inPanel) as? String ?? "" }
    private static func nodes(_ n: AXNode, _ name: String, inPanel: Bool = false) throws -> [AXNode] {
        (try read(n, name, inPanel: inPanel) as? [AnyObject] ?? []).compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? AXNode($0 as! AXUIElement) : nil }
    }

    func screen() async throws -> LogicScreen { try await look().screen }

    /// What Logic shows, and the element of the panel on top. Logic can be silent for a while as it loads or bounces.
    private func look() async throws -> (screen: LogicScreen, panel: AXNode?) {
        guard let a = MacActions.running(Self.bundleID) else { return (LogicScreen(), nil) }
        let node = AXNode.app(pid: a.processIdentifier), deadline = Date().addingTimeInterval(180)
        while true {
            do { return try Self.look(node) } catch is NoAnswer {
                if a.isTerminated { return (LogicScreen(), nil) }
                guard Date() < deadline else { throw AutomationError.actionFailed("Logic stopped answering.") }
                try await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    private static func look(_ app: AXNode) throws -> (screen: LogicScreen, panel: AXNode?) {
        var projects: [String] = [], panels: [(node: AXNode, panel: LogicScreen.Panel, isAlert: Bool)] = []
        for w in try nodes(app, kAXWindowsAttribute) {
            let title = try text(w, kAXTitleAttribute), isAlert = try text(w, kAXDescriptionAttribute) == "alert"
            let doc = try text(w, kAXDocumentAttribute)
            if !doc.isEmpty {
                let path = URL(string: doc).flatMap { $0.isFileURL ? $0.path : nil } ?? doc
                if !projects.contains(where: { LogicProject.same($0, path) }) { projects.append(path) }
            } else if try text(w, kAXSubroleAttribute) == kAXStandardWindowSubrole, let p = LogicScreen.unsavedProject(title: title) { projects.append(p) }

            let children = try nodes(w, kAXChildrenAttribute), roles = try children.map { try text($0, kAXRoleAttribute) }
            let isProgress = roles.contains(kAXProgressIndicatorRole)
            // Plug-in windows are dialogs too, but not modal.
            let isModal = try read(w, kAXModalAttribute) as? Bool ?? false
            if isAlert || isProgress || isModal {
                var p = LogicScreen.Panel(title: title, identifier: try text(w, kAXIdentifierAttribute), isProgress: isProgress)
                try fill(&p, from: w, depth: 0)
                panels.append((w, p, isAlert))
            }
            for (c, role) in zip(children, roles) where role == kAXSheetRole && !panels.contains(where: { $0.node == w }) {
                var p = LogicScreen.Panel(title: try text(c, kAXTitleAttribute), identifier: try text(c, kAXIdentifierAttribute))
                try fill(&p, from: c, depth: 0)
                panels.append((c, p, false))
            }
        }
        let top = panels.first { $0.isAlert } ?? panels.first
        // Logic can offer its project chooser when nothing is open. Opening a project closes it.
        if projects.isEmpty, let t = top, t.panel.title.hasPrefix("Choose a Project") { return (LogicScreen(), nil) }
        return (LogicScreen(projects: projects, panel: top?.panel), top?.node)
    }

    private static func fill(_ p: inout LogicScreen.Panel, from node: AXNode, depth: Int, inGoTo: Bool = false) throws {
        guard depth < 9 else { return }
        for c in try nodes(node, kAXChildrenAttribute, inPanel: true) {
            let role = try text(c, kAXRoleAttribute, inPanel: true), id = try text(c, kAXIdentifierAttribute, inPanel: true)
            switch role {
            // A save window's own lists of files.
            case kAXOutlineRole, kAXBrowserRole, kAXMenuRole: continue
            case kAXSheetRole where id == "GoToWindow":
                p.goTo = p.goTo ?? ""
                try fill(&p, from: c, depth: depth + 1, inGoTo: true)
                continue
            case kAXStaticTextRole:
                let t = try text(c, kAXValueAttribute, inPanel: true)
                if !inGoTo, !t.isEmpty, t != p.title { p.texts.append(t) }
            case kAXButtonRole:
                let t = try text(c, kAXTitleAttribute, inPanel: true)
                if !t.isEmpty { p.buttons.append(t) }
            case kAXCheckBoxRole:
                if let on = try read(c, kAXValueAttribute, inPanel: true) as? NSNumber, on.intValue == 1 { p.checked.append(c.bestLabel ?? "") }
            case kAXPopUpButtonRole where id == "where popup": p.folder = try text(c, kAXValueAttribute, inPanel: true)
            case kAXTextFieldRole where id == "saveAsNameTextField": p.fileName = try text(c, kAXValueAttribute, inPanel: true)
            case kAXTextFieldRole where id == "PathTextField": p.goTo = try text(c, kAXValueAttribute, inPanel: true)
            case kAXListRole where inGoTo:
                // Its identifier is the folder's whole path. The first one is where Return goes.
                if p.goToFound == nil, id.hasPrefix("/") { p.goToFound = id }
                continue
            default: break
            }
            try fill(&p, from: c, depth: depth + 1, inGoTo: inGoTo)
        }
    }

    // MARK: Acting

    func open(_ project: String) async throws {
        guard let logic = MacActions.running(Self.bundleID)?.bundleURL ?? MacActions.installedURL(Self.bundleID) else { throw AutomationError.appNotInstalled(Self.bundleID) }
        // A pointer left where the green button turns up makes macOS open its window menu there, and Logic waits for that.
        let main = CGDisplayBounds(CGMainDisplayID())
        SyntheticInput.move(to: CGPoint(x: main.midX, y: main.midY))
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        // Logic only answers this once the project is open and its questions are answered, so it isn't waited for.
        let url = URL(fileURLWithPath: project)
        Task.detached { _ = try? await NSWorkspace.shared.open([url], withApplicationAt: logic, configuration: config) }
    }

    func dismissMenu() async throws {
        guard MacActions.running(Self.bundleID) != nil else { return }
        try await key("escape")
    }

    func choose(_ menu: [String]) async throws {
        let (node, a) = try app()
        guard let item = try await MacActions.menuItem(menu, in: node, of: a, timeoutMs: 5000, ctx: ctx) else {
            throw AutomationError.actionFailed("Logic has no menu item \(menu.joined(separator: " > ")).")
        }
        try await MacActions.choose(item, menu, in: node, of: a, ctx: ctx)
    }

    func press(_ button: String, in panel: LogicScreen.Panel) async throws {
        let now = try await look()
        guard let node = now.panel, let p = now.screen.panel, p.isSame(as: panel) else { throw AutomationError.actionFailed("Logic's window changed before \(button) was pressed, so it wasn't.") }
        guard let b = Self.first(in: node, { $0.role == kAXButtonRole && LogicScreen.isButton($0.title ?? "", button) }), b.isEnabled, b.perform(kAXPressAction) else {
            throw AutomationError.actionFailed("The \(button) button didn't respond.")
        }
    }

    func showGoTo() async throws {
        try await MacActions.bringForward(try app().app, ctx: ctx)
        try SyntheticInput.press(KeyChord(parsing: "shift+cmd+g")!)
    }

    func fillGoTo(_ folder: String) async throws { try await set("PathTextField", folder) }

    func acceptGoTo() async throws { try await key("return") }
    /// Escape, since the sheet's Close button can miss a press. If the sheet has just gone, it cancels the save window, which is next anyway.
    func closeGoTo() async throws { try await key("escape") }

    private func key(_ name: String) async throws {
        try await MacActions.bringForward(try app().app, ctx: ctx)
        SyntheticInput.settleModifiers()
        try SyntheticInput.press(KeyChord(parsing: name)!)
    }

    func setFileName(_ name: String) async throws { try await set("saveAsNameTextField", name) }

    private func set(_ id: String, _ value: String) async throws {
        guard let node = try await look().panel, let field = Self.first(in: node, { $0.role == kAXTextFieldRole && $0.identifier == id }),
              field.set(kAXValueAttribute, value as CFString) else { throw AutomationError.actionFailed("Logic's save window didn't take \(value).") }
    }

    private static func first(in node: AXNode, depth: Int = 0, _ test: (AXNode) -> Bool) -> AXNode? {
        guard depth < 9 else { return nil }
        for c in node.children where ![kAXOutlineRole, kAXBrowserRole].contains(c.role ?? "") {
            if test(c) { return c }
            if let hit = first(in: c, depth: depth + 1, test) { return hit }
        }
        return nil
    }

    // MARK: The folder Logic's save window opens on

    /// Logic keeps it in its preferences, as a path and as macOS's own bookmark.
    private final class SavedFolder: @unchecked Sendable {
        static let keys = ["defaultBouncePath", "NSOSPLastRootDirectory"]
        var values: [String: CFPropertyList]?
    }

    func rememberFolder() {
        let id = Self.bundleID as CFString
        CFPreferencesAppSynchronize(id)
        folder.values = Dictionary(uniqueKeysWithValues: SavedFolder.keys.compactMap { k in CFPreferencesCopyAppValue(k as CFString, id).map { (k, $0) } })
    }

    func putBackFolder() {
        guard let values = folder.values else { return }
        let id = Self.bundleID as CFString
        for k in SavedFolder.keys { CFPreferencesSetAppValue(k as CFString, values[k], id) }
        CFPreferencesAppSynchronize(id)
    }
}
#endif
