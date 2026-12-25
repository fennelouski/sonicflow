#if os(macOS)
import AppKit
import ApplicationServices
import CoreMIDI
import UserNotifications
import Engine

/// The macOS actions: apps, menus, controls, windows, keys, mouse, AppleScript, clipboard, notifications and MIDI.
public enum MacActions {
    public static func register(_ r: ActionRegistry) {
        registerApps(r)
        registerMenus(r)
        registerUI(r)
        registerWindows(r)
        registerKeysAndMouse(r)
        registerSystem(r)
    }

    // MARK: Helpers

    static func requireAccessibility() throws {
        guard AXIsProcessTrusted() else { throw AutomationError.permissionMissing("Accessibility") }
    }

    /// The app a step talks to: its own "app" field, then the command's app, then the frontmost app.
    static func bundleID(_ step: Step, _ ctx: RunContext) -> String? {
        step["app"]?.stringValue ?? ctx.command.app ?? AppFamily.canonical(optional: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
    }

    /// The running app for a bundle ID, or for any version of its family (see AppFamily).
    public static func running(_ bundleID: String) -> NSRunningApplication? {
        for id in AppFamily.members(bundleID) {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { !$0.isTerminated }) { return app }
        }
        // A version newer than the list, such as a Cubase released after this build.
        guard AppFamily.versioned.contains(bundleID) else { return nil }
        return NSWorkspace.shared.runningApplications.first { !$0.isTerminated && AppFamily.canonical(optional: $0.bundleIdentifier) == bundleID }
    }

    /// Where the app, or the newest installed version of its family, is.
    public static func installedURL(_ bundleID: String) -> URL? {
        AppFamily.members(bundleID).lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    static func appNode(_ step: Step, _ ctx: RunContext) throws -> (AXNode, NSRunningApplication) {
        try requireAccessibility()
        guard let id = bundleID(step, ctx) else { throw AutomationError.invalidStep("Choose an app for this step.") }
        guard let app = running(id) else { throw AutomationError.appNotRunning(id) }
        return (AXNode.app(pid: app.processIdentifier), app)
    }

    /// Whether the app is in front now. Asks the app itself where it can, since `isActive` only changes while the main run loop runs.
    static func isInFront(_ app: NSRunningApplication) -> Bool {
        (AXNode.app(pid: app.processIdentifier).raw(kAXFrontmostAttribute) as? Bool) ?? app.isActive
    }

    /// Brings the app forward and waits until it's frontmost, so keys and clicks land in it. Throws if it doesn't come
    /// forward: they would go to whichever app is in front.
    static func bringForward(_ app: NSRunningApplication, ctx: RunContext) async throws {
        if isInFront(app) { return }
        app.activate()
        if try await ctx.poll(intervalMs: 30, timeoutMs: 700, { isInFront(app) ? true : nil }) != nil { return }
        // macOS can turn down a request from an app that isn't in front itself. Accessibility can still ask.
        _ = AXNode.app(pid: app.processIdentifier).set(kAXFrontmostAttribute, kCFBooleanTrue)
        guard try await ctx.poll(intervalMs: 30, timeoutMs: 1500, { isInFront(app) ? true : nil }) != nil else {
            throw AutomationError.actionFailed("\(app.localizedName ?? "The app") didn't come to the front, so nothing was pressed or clicked.")
        }
    }

    static func target(_ step: Step) throws -> Target {
        guard let t = step.target else { throw AutomationError.invalidStep("Pick the control this step uses.") }
        return t
    }

    /// Finds a control, retrying until the step's timeout. Records what matched for the run log.
    static func resolve(_ step: Step, _ ctx: RunContext) async throws -> AXNode {
        let t = try target(step)
        let (app, _) = try appNode(step, ctx)
        guard let node = try await ctx.poll(intervalMs: 60, { AXFinder.find(t, in: app) }) else {
            ctx.nearbyControls = AXFinder.controls(near: t, in: app)
            throw AutomationError.elementNotFound(t, window: t.window, timeoutMs: ctx.timeoutMs)
        }
        ctx.matchedTarget = node.summary
        return node
    }

    static func center(_ node: AXNode) throws -> CGPoint {
        guard let f = node.frame else { throw AutomationError.actionFailed("The control has no position on screen.") }
        return CGPoint(x: f.midX, y: f.midY)
    }

    /// Brings the app forward and chooses a menu item. Logic works out what's greyed out when a menu opens, so until then
    /// an item can look greyed out when it isn't: one that looks so is checked again with its menu open.
    static func choose(_ found: AXNode, _ path: [String], in app: AXNode, of running: NSRunningApplication, ctx: RunContext) async throws {
        var item = found
        try await bringForward(running, ctx: ctx)
        SyntheticInput.settleModifiers()
        if !item.isEnabled, let top = path.first.flatMap({ AXMenu.item([$0], in: app) }) {
            top.perform(kAXPressAction, wait: AXNode.menuWait)
            var open = true
            defer { if open { top.children.first { $0.role == kAXMenuRole }?.perform(kAXCancelAction) } }
            guard let ready = try await ctx.poll(intervalMs: 80, timeoutMs: 800, { AXMenu.item(path, in: app).flatMap { $0.isEnabled ? $0 : nil } }) else {
                throw AutomationError.menuItemDisabled(path)
            }
            item = ready
            open = false  // Choosing the item closes the menu.
        }
        guard item.perform(kAXPressAction) else { throw AutomationError.actionFailed("The menu item didn't respond.") }
    }

    /// Finds a menu item. Nil means that the app's menus could be read and don't have it: an app too busy to answer looks
    /// the same at first, but there the name isn't wrong, and a key pressed instead could mean something else.
    static func menuItem(_ path: [String], in app: AXNode, of running: NSRunningApplication, timeoutMs: Int? = nil, ctx: RunContext) async throws -> AXNode? {
        var slowest = 0.0, sawMenus = false
        let item = try await ctx.poll(intervalMs: 80, timeoutMs: timeoutMs) { () -> AXNode? in
            let started = Date()
            if let hit = AXMenu.item(path, in: app) { return hit }
            slowest = max(slowest, Date().timeIntervalSince(started))
            if app.node(kAXMenuBarAttribute)?.children.isEmpty == false { sawMenus = true }
            return nil
        }
        if item == nil, slowest > 1 || !sawMenus {
            throw AutomationError.actionFailed("\(running.localizedName ?? "The app") was too slow to answer when SonicFlow looked for \(path.joined(separator: " > ")). Try again when the Mac is less busy.")
        }
        return item
    }

    static func menuPath(_ step: Step) throws -> [String] {
        let path = step["path"]?.arrayValue?.compactMap(\.stringValue)
            ?? step["path"]?.stringValue?.components(separatedBy: ">").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
        guard !path.isEmpty else { throw AutomationError.invalidStep("Add the menu path, such as Track > New...") }
        return path
    }

    static func chord(_ step: Step, _ key: String = "key") throws -> KeyChord {
        guard let text = step[key]?.stringValue ?? step["keys"]?.stringValue, let c = KeyChord(parsing: text) else {
            throw AutomationError.invalidStep("Add a shortcut, such as cmd+s.")
        }
        return c
    }

    // MARK: Apps

    static func registerApps(_ r: ActionRegistry) {
        r.register("app.launch") { step, ctx in
            guard let id = step["app"]?.stringValue ?? ctx.command.app else { throw AutomationError.invalidStep("Choose an app to launch.") }
            if let app = running(id), app.isFinishedLaunching { app.activate(); return .bool(true) }
            guard let url = installedURL(id) else { throw AutomationError.appNotInstalled(id) }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
            guard try await ctx.poll(intervalMs: 200, { running(id)?.isFinishedLaunching == true ? true : nil }) != nil else {
                throw AutomationError.timedOut(ms: ctx.timeoutMs)
            }
            // Wait for a window too, since most commands need one.
            _ = try? await ctx.poll(intervalMs: 200, timeoutMs: min(ctx.timeoutMs, 20_000)) { () -> Bool? in
                guard AXIsProcessTrusted(), let app = running(id) else { return true }
                return AXNode.app(pid: app.processIdentifier).windows.isEmpty ? nil : true
            }
            return .bool(true)
        }
        r.register("app.activate") { step, ctx in
            guard let id = step["app"]?.stringValue ?? ctx.command.app else { throw AutomationError.invalidStep("Choose an app.") }
            guard let app = running(id) else { throw AutomationError.appNotRunning(id) }
            try await bringForward(app, ctx: ctx)
            return .bool(true)
        }
        r.register("app.quit") { step, ctx in
            guard let id = step["app"]?.stringValue ?? ctx.command.app else { throw AutomationError.invalidStep("Choose an app.") }
            guard let app = running(id) else { return .bool(true) }
            app.terminate()
            _ = try await ctx.poll(intervalMs: 200) { app.isTerminated ? true : nil }
            return .bool(app.isTerminated)
        }
        r.register("app.frontmost") { _, _ in
            guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { throw AutomationError.actionFailed("macOS didn't say which app is in front.") }
            return .string(id)
        }
        r.register("app.isRunning") { step, ctx in
            guard let id = step["app"]?.stringValue ?? ctx.command.app else { throw AutomationError.invalidStep("Choose an app.") }
            return .bool(running(id) != nil)
        }
    }

    // MARK: Menus

    static func registerMenus(_ r: ActionRegistry) {
        r.register("menu.click") { step, ctx in
            let path = try menuPath(step)
            let (app, running) = try appNode(step, ctx)
            guard let item = try await menuItem(path, in: app, of: running, ctx: ctx) else { throw AutomationError.menuItemNotFound(path) }
            ctx.matchedTarget = "Menu " + path.joined(separator: " > ")
            if ctx.dryRun {
                guard item.isEnabled else { throw AutomationError.menuItemDisabled(path) }
                return .bool(true)
            }
            try await choose(item, path, in: app, of: running, ctx: ctx)
            return .bool(true)
        }
        // The items of one menu, or with no path every item path in the app's menus, for probes and the update check.
        r.register("menu.list") { step, ctx in
            let (app, running) = try appNode(step, ctx)
            let path = step["path"]?.arrayValue?.compactMap(\.stringValue) ?? []
            if step["shortcuts"]?.boolValue == true {
                return .array(AXMenu.shortcuts(in: app).filter { $0.path.starts(with: path) }.compactMap { try? JSONBridge.toJSON($0) })
            }
            if path.isEmpty { return .array(AXMenu.allPaths(in: app).map { .string($0.joined(separator: " > ")) }) }
            guard let item = try await menuItem(path, in: app, of: running, ctx: ctx) else { throw AutomationError.menuItemNotFound(path) }
            ctx.matchedTarget = "Menu " + path.joined(separator: " > ")
            let items = item.children.flatMap { $0.role == kAXMenuRole ? $0.children : [$0] }
            return .array(items.compactMap { n in
                guard let t = n.title, !t.isEmpty else { return nil }  // separators have no title
                let listing = MenuListing(title: t, enabled: n.isEnabled, checked: AXMenu.isChecked(n), submenu: n.children.contains { $0.role == kAXMenuRole })
                return try? JSONBridge.toJSON(listing)
            })
        }
        r.register("menu.isEnabled") { step, ctx in
            let (app, _) = try appNode(step, ctx)
            return .bool(AXMenu.item(try menuPath(step), in: app)?.isEnabled ?? false)
        }
        r.register("menu.isChecked") { step, ctx in
            let (app, _) = try appNode(step, ctx)
            return .bool(AXMenu.item(try menuPath(step), in: app).map(AXMenu.isChecked) ?? false)
        }
    }

    // MARK: Controls

    static func registerUI(_ r: ActionRegistry) {
        r.register("ui.click") { step, ctx in
            let node = try await resolve(step, ctx)
            if ctx.dryRun { return .bool(true) }
            if !node.isEnabled {
                let what = step.target?.plainDescription.capitalizedFirst ?? "The control"
                throw AutomationError.actionFailed("\(what) is greyed out.")
            }
            let held = step["modifiers"]?.stringValue.map { KeyChord.modifiers(parsing: $0) } ?? []
            if !held.isEmpty || step["mouse"]?.boolValue == true || step["offsetX"] != nil || step["offsetY"] != nil {
                // A real click with the pointer: some apps ignore held keys on a plain press, and pressing
                // Pro Tools' track name opens Rename instead of selecting the track.
                guard let f = node.frame else { throw AutomationError.actionFailed("The control has no position on screen.") }
                let x = step["offsetX"]?.doubleValue.map { f.minX + $0 } ?? f.midX
                let y = step["offsetY"]?.doubleValue.map { f.minY + $0 } ?? f.midY
                try await forward(step, ctx)
                SyntheticInput.click(at: CGPoint(x: x, y: y), modifiers: held)
                return .bool(true)
            }
            if !node.perform(kAXPressAction) {
                // A click lands on whatever is on top there, so the app comes forward first, here and below.
                try await forward(step, ctx)
                SyntheticInput.click(at: try center(node))
            }
            return .bool(true)
        }
        r.register("ui.doubleClick") { step, ctx in
            let node = try await resolve(step, ctx)
            if ctx.dryRun { return .bool(true) }
            try await forward(step, ctx)
            SyntheticInput.click(at: try center(node), count: 2)
            return .bool(true)
        }
        r.register("ui.rightClick") { step, ctx in
            let node = try await resolve(step, ctx)
            // An item (a title, or a path into submenus) is chosen from the context menu that opens.
            let item = step["item"].map { $0.arrayValue?.compactMap(\.stringValue) ?? [$0.stringValue].compactMap { $0 } } ?? []
            if ctx.dryRun { return .bool(true) }
            let held = heldKeys(step)
            try await forward(step, ctx)
            if item.isEmpty { try await rightClick(node, in: try appNode(step, ctx).0, ctx: ctx); return .bool(true) }
            var level = try await contextMenu(of: node, in: try appNode(step, ctx).0, ctx: ctx).children
            for (i, name) in item.enumerated() {
                guard let hit = AXFinder.menuItem(name, in: level), hit.isEnabled else {
                    _ = try? SyntheticInput.press(KeyChord("escape"))
                    throw AutomationError.menuItemNotFound(item)
                }
                if i == item.count - 1 {
                    guard try await SyntheticInput.holding(held, { hit.perform(kAXPressAction) }) else { throw AutomationError.actionFailed("The menu item didn't respond.") }
                } else {
                    hit.perform(kAXPressAction, wait: AXNode.menuWait)
                    level = hit.children.flatMap { $0.role == kAXMenuRole ? $0.children : [$0] }
                }
            }
            return .string(item.joined(separator: " > "))
        }
        r.register("ui.contextMenuSet") { step, ctx in
            guard let wanted = step["wanted"]?.stringValue, let opposite = step["opposite"]?.stringValue,
                  !wanted.isEmpty, !opposite.isEmpty, !MenuMatch.loosely(wanted, opposite) else {
                throw AutomationError.invalidStep("Name the menu item to choose and its opposite.")
            }
            let node = try await resolve(step, ctx)
            if ctx.dryRun { return .null }
            try await forward(step, ctx)
            let items = try await contextMenu(of: node, in: try appNode(step, ctx).0, ctx: ctx).children
            var chosen = false
            defer { if !chosen { _ = try? SyntheticInput.press(KeyChord("escape")) } }
            switch MenuToggle.choice(items.map { ($0.title, $0.isEnabled) }, wanted: wanted, opposite: opposite) {
            case .choose(let i):
                guard items[i].perform(kAXPressAction) else { throw AutomationError.actionFailed("The menu item didn't respond.") }
                chosen = true
                return .bool(true)
            case .already: return .bool(false)
            case .unclear: throw AutomationError.actionFailed("The right-click menu doesn't offer just one of \(wanted) and \(opposite), so nothing was changed.")
            }
        }
        r.register("ui.describe") { step, ctx in describe(try await resolve(step, ctx)) }
        r.register("ui.setValue") { step, ctx in
            let node = try await resolve(step, ctx)
            let value = step["value"] ?? .null
            if ctx.dryRun { return value }
            try await setValue(node, value, holding: heldKeys(step), ctx: ctx) { try await forward(step, ctx) }
            return value
        }
        r.register("ui.select") { step, ctx in
            let node = try await resolve(step, ctx)
            if ctx.dryRun { return step["value"] ?? .null }
            if let v = step["value"], v != .null {
                try await setValue(node, v, ctx: ctx) { try await forward(step, ctx) }
            } else if !node.set(kAXSelectedAttribute, kCFBooleanTrue) {
                node.perform(kAXPressAction)
            }
            return step["value"] ?? .bool(true)
        }
        r.register("ui.popUpFind") { step, ctx in
            guard let name = step["name"]?.stringValue, !name.isEmpty else { throw AutomationError.invalidStep("Add the name of the item to find.") }
            let node = try await resolve(step, ctx)
            if ctx.dryRun { return .null }
            try await forward(step, ctx)
            let path = try await popUpFind(node, name: name, width: step["width"]?.stringValue,
                                           prefer: step["prefer"]?.arrayValue?.compactMap(\.stringValue),
                                           exact: step["path"]?.arrayValue?.compactMap(\.stringValue), ctx: ctx)
            try await answerChangeDialog(step, ctx)
            return .array(path.map { .string($0) })
        }
        r.register("ui.popUpItems") { step, ctx in
            let node = try await resolve(step, ctx)
            let context = step["rightClick"]?.boolValue == true ? try appNode(step, ctx).0 : nil
            try await forward(step, ctx)
            return .array(try await popUpItems(node, contextMenuIn: context, depth: step["depth"]?.intValue ?? 4, limit: step["limit"]?.intValue ?? 3000, ctx: ctx))
        }
        r.register("ui.getValue") { step, ctx in
            let node = try await resolve(step, ctx)
            return node.value
        }
        r.register("ui.scrollTo") { step, ctx in
            let node = try await resolve(step, ctx)
            if !ctx.dryRun { node.perform("AXScrollToVisible") }
            return .bool(true)
        }
        r.register("ui.list") { step, ctx in
            let t = try target(step)
            let (app, _) = try appNode(step, ctx)
            let details = step["details"]?.boolValue == true
            let refs = step["refs"]?.boolValue == true  // Only scripts ask for these; the next steps name a control by its ref.
            var found = AXFinder.findAll(t, in: app)
            // A control known from an earlier list that has gone: only the one it was, not everything like it.
            if t.ref != nil, let i = t.index, AXRefs.shared.node(t.ref) == nil { found = Array(found.dropFirst(i).prefix(1)) }
            return .array(found.map { n in
                var o: [String: JSONValue] = [:]
                if refs { o["ref"] = .string(AXRefs.shared.keep(n)) }
                if let r = n.role { o["role"] = .string(r) }
                if let v = n.title { o["title"] = .string(v) }
                if let v = n.label { o["label"] = .string(v) }
                if n.value != .null { o["value"] = n.value }
                if details {
                    o["enabled"] = .bool(n.isEnabled)
                    if let f = n.frame {
                        o["frame"] = .object(["x": .number(f.minX), "y": .number(f.minY), "w": .number(f.width), "h": .number(f.height)])
                    }
                }
                return .object(o)
            })
        }
        // A table as columns and rows of cell text. Every table the target matches is read, so a header table and the
        // table of rows under it (Pro Tools' Memory Locations) come back as one; give a role of table with a title.
        r.register("ui.table") { step, ctx in
            var t = try target(step)
            if t.role == nil { t.role = "table" }
            let (app, _) = try appNode(step, ctx)
            var budget = 20000
            func tree(_ n: AXNode, _ level: Int) throws -> UIDumpNode {
                try Task.checkCancellation()
                budget -= 1
                let (node, children) = n.snapshot()
                var out = node
                if level < 5, budget > 0 { out.children = try children.prefix(budget).map { try tree($0, level + 1) } }
                return out
            }
            let tables = AXFinder.findAll(t, in: app, limit: 4)
            guard !tables.isEmpty else { throw AutomationError.elementNotFound(t, window: t.window, timeoutMs: 0) }
            return UITable.read(try tables.map { try tree($0, 0) }).json
        }
        // A window's controls as a tree, cut off at `depth` levels and `limit` controls so a big window stays readable.
        r.register("ui.dump") { step, ctx in
            let (app, _) = try appNode(step, ctx)
            let depth = max(1, step["depth"]?.intValue ?? 8), pattern = step["window"]?.stringValue ?? ""
            var budget = max(1, step["limit"]?.intValue ?? 2000)
            func dump(_ n: AXNode, _ level: Int) throws -> UIDumpNode {
                try Task.checkCancellation()
                budget -= 1
                var out = UIDumpNode(role: n.role, subrole: n.subrole, title: n.title, label: n.label,
                                     value: n.value.stringValue ?? n.value.doubleValue.map { String($0) }, identifier: n.identifier,
                                     enabled: n.isEnabled ? nil : false)
                if level < depth, budget > 0 {
                    var kids: [UIDumpNode] = []
                    for c in n.children { guard budget > 0 else { break }; kids.append(try dump(c, level + 1)) }
                    if !kids.isEmpty { out.children = kids }
                }
                return out
            }
            if pattern == "*" { return .array(try app.windows.map { try dump($0, 0).json }) }
            // An open context menu is the app's own child, not a window.
            if pattern == "@menu" { return .array(try app.children.filter { $0.role == kAXMenuRole }.map { try dump($0, 0).json }) }
            let found: AXNode? = pattern.isEmpty ? app.node(kAXFocusedWindowAttribute)
                : try await ctx.poll(intervalMs: 100, { app.windows.first { Wildcard.matches(pattern, $0.title ?? "") } })
            guard let window = found else { throw AutomationError.windowNotFound(pattern.isEmpty ? "the focused window" : pattern, timeoutMs: ctx.timeoutMs) }
            ctx.matchedTarget = "Window " + (window.title ?? pattern)
            return try dump(window, 0).json
        }
        r.register("ui.exists") { step, ctx in
            let t = try target(step)
            let (app, _) = try appNode(step, ctx)
            return .bool(AXFinder.find(t, in: app) != nil)
        }
        r.register("wait.element") { step, ctx in
            _ = try await resolve(step, ctx)
            return .bool(true)
        }
        r.register("wait.elementGone") { step, ctx in
            let t = try target(step)
            let (app, _) = try appNode(step, ctx)
            guard try await ctx.poll(intervalMs: 80, { AXFinder.find(t, in: app) == nil ? true : nil }) != nil else {
                throw AutomationError.elementStillPresent(t, timeoutMs: ctx.timeoutMs)
            }
            return .bool(true)
        }
        r.register("wait.noDialog") { step, ctx in
            let (app, _) = try appNode(step, ctx)
            guard try await ctx.poll(intervalMs: 80, { AXFinder.openDialog(in: app) == nil ? true : nil }) != nil else {
                throw AutomationError.dialogStillOpen(AXFinder.openDialog(in: app)?.title ?? "", timeoutMs: ctx.timeoutMs)
            }
            return .bool(true)
        }
        r.register("wait.window") { step, ctx in
            guard let title = step["title"]?.stringValue else { throw AutomationError.invalidStep("Add the window title to wait for.") }
            let (app, _) = try appNode(step, ctx)
            guard let w = try await ctx.poll(intervalMs: 60, { AXFinder.windows(of: app, title: title).first }) else {
                throw AutomationError.windowNotFound(title, timeoutMs: ctx.timeoutMs)
            }
            ctx.matchedTarget = "Window \"\(w.title ?? title)\""
            return .string(w.title ?? title)
        }
    }

    /// Sets a control the way a person would: pick from a pop-up, tick a box, type in a field, move a slider.
    /// `holding` keeps keys down while a pop-up menu's item is chosen, such as Option to change every track in Pro Tools.
    /// `forward` brings the app to the front. It's only called when keys or clicks are needed, so a box can be ticked in the background.
    static func setValue(_ node: AXNode, _ value: JSONValue, holding held: Set<KeyChord.Modifier> = [], ctx: RunContext,
                         forward: () async throws -> Void) async throws {
        let role = node.role ?? ""
        switch role {
        case kAXPopUpButtonRole, kAXMenuButtonRole,
             kAXButtonRole where value.arrayValue != nil:
            // A list of names walks submenus, such as ["plug-in", "EQ", "EQ3 7-Band"]. Some apps use a plain button
            // that opens a menu, such as Pro Tools' insert selectors; those take a list too.
            let path = value.arrayValue?.compactMap(\.stringValue) ?? [value.stringValue ?? "\(value)"]
            guard let wanted = path.last else { throw AutomationError.invalidStep("Choose an item for the pop-up menu.") }
            // With keys held, choosing the same item again still matters: it can change the other tracks.
            if held.isEmpty, path.count == 1, AXFinder.labelMatches(wanted, node) || node.value.stringValue?.caseInsensitiveCompare(wanted) == .orderedSame { return }
            try await forward()
            guard node.perform(kAXPressAction, wait: AXNode.menuWait) else { throw AutomationError.actionFailed("The pop-up menu didn't open.") }
            func close() {
                SyntheticInput.releaseAll()
                _ = try? SyntheticInput.press(KeyChord("escape"))
            }
            func items(in parent: AXNode) -> [AXNode] { menuItems(in: parent) }
            var parent = node
            for (i, name) in path.enumerated() {
                let from = parent
                let item = try await ctx.poll(intervalMs: 40, timeoutMs: 2000) { () -> AXNode? in
                    AXFinder.menuItem(name, in: items(in: from))
                }
                guard let item else {
                    close()
                    let place = i == 0 ? "The pop-up menu" : path[..<i].joined(separator: " > ")
                    throw AutomationError.actionFailed("\(place) has no item called \(name).")
                }
                if i == path.count - 1 {
                    guard try await SyntheticInput.holding(held, { item.perform(kAXPressAction) }) else { close(); throw AutomationError.actionFailed("Couldn't choose \(name).") }
                    break
                }
                // Open the submenu. Some apps build it only when it opens.
                if items(in: item).isEmpty {
                    _ = item.set(kAXSelectedAttribute, kCFBooleanTrue)
                    if items(in: item).isEmpty { item.perform(kAXPressAction, wait: AXNode.menuWait) }
                }
                parent = item
            }
        case kAXCheckBoxRole, kAXRadioButtonRole:
            let wanted = value.boolValue ?? (value.doubleValue.map { $0 != 0 } ?? value.isTruthy)
            let current = (node.value.doubleValue ?? 0) != 0
            if current != wanted { node.perform(kAXPressAction) }
        case kAXSliderRole, kAXIncrementorRole, kAXValueIndicatorRole:
            guard let n = value.doubleValue else { throw AutomationError.invalidStep("A slider needs a number.") }
            guard node.set(kAXValueAttribute, NSNumber(value: n)) else { throw AutomationError.actionFailed("The slider can't be set directly.") }
        default:
            let text = value.stringValue ?? value.doubleValue.map { String($0) } ?? ""
            node.set(kAXFocusedAttribute, kCFBooleanTrue)
            if !node.set(kAXValueAttribute, text as CFString) {
                // Fields that refuse AXValue still take typed text.
                try await forward()
                SyntheticInput.click(at: try center(node))
                try SyntheticInput.press(KeyChord("a", [.cmd]))
                SyntheticInput.type(text)
            }
            node.perform(kAXConfirmAction)
        }
    }

    /// A control or window as a value for later steps. The frame is in points from the main display's top-left corner.
    static func describe(_ n: AXNode) -> JSONValue {
        var o: [String: JSONValue] = ["enabled": .bool(n.isEnabled)]
        if let v = n.role { o["role"] = .string(v) }
        if let v = n.title { o["title"] = .string(v) }
        if let v = n.label { o["label"] = .string(v) }
        if n.value != .null { o["value"] = n.value }
        if let f = n.frame { o["frame"] = .object(["x": .number(f.minX), "y": .number(f.minY), "w": .number(f.width), "h": .number(f.height)]) }
        return .object(o)
    }

    static func menuItems(in parent: AXNode) -> [AXNode] { parent.children.filter { $0.role == kAXMenuRole }.flatMap(\.children) }

    static func heldKeys(_ step: Step) -> Set<KeyChord.Modifier> {
        step["modifiers"]?.stringValue.map { KeyChord.modifiers(parsing: $0) } ?? []
    }

    /// Finds the menu a right-click opens. In most apps it's the app's own child (see ui.dump's @menu); in Logic it's
    /// inside the clicked control or one of the areas around it. Call this before the click.
    static func menuOpened(near node: AXNode, in app: AXNode) -> () -> AXNode? {
        var around = [node]
        while around.count < 25, let up = around.last?.parent, up.role != kAXWindowRole, up.role != kAXApplicationRole { around.append(up) }
        let areas = around
        func menus() -> [AXNode] { areas.flatMap { $0.children.filter { $0.role == kAXMenuRole } } }
        let before = Set(menus())
        return { app.children.first { $0.role == kAXMenuRole } ?? menus().first { !before.contains($0) } }
    }

    /// Logic Pro's track headers can say they showed their menu and not do it, so a real click follows when no menu is there.
    static func rightClick(_ node: AXNode, in app: AXNode, ctx: RunContext, opened: (() -> AXNode?)? = nil) async throws {
        let opened = opened ?? menuOpened(near: node, in: app)
        if node.perform(kAXShowMenuAction, wait: AXNode.menuWait),
           try await ctx.poll(intervalMs: 40, timeoutMs: 600, { opened() }) != nil { return }
        SyntheticInput.click(at: try center(node), button: .right)
    }

    /// Right-clicks a control and gives the menu that opens.
    static func contextMenu(of node: AXNode, in app: AXNode, ctx: RunContext) async throws -> AXNode {
        let opened = menuOpened(near: node, in: app)
        try await rightClick(node, in: app, ctx: ctx, opened: opened)
        guard let menu = try await ctx.poll(intervalMs: 50, timeoutMs: 1500, { opened() }) else {
            throw AutomationError.actionFailed("Right-clicking \(node.summary) didn't open a menu.")
        }
        return menu
    }

    /// Opens a pop-up menu, or with `contextMenuIn` the control's right-click menu, reads its items and submenus, and
    /// closes it. Items that only open a submenu aren't listed.
    static func popUpItems(_ node: AXNode, contextMenuIn app: AXNode? = nil, depth: Int, limit: Int, ctx: RunContext) async throws -> [JSONValue] {
        var context: AXNode?
        if let app { context = try await contextMenu(of: node, in: app, ctx: ctx) } else {
            guard node.perform(kAXPressAction, wait: AXNode.menuWait) else { throw AutomationError.actionFailed("The pop-up menu didn't open.") }
        }
        func top() -> [AXNode] { context?.children ?? menuItems(in: node) }
        var open = 1
        // Escape closes one level at a time.
        defer { for _ in 0..<open { _ = try? SyntheticInput.press(KeyChord("escape")); usleep(30_000) } }
        guard try await ctx.poll(intervalMs: 40, timeoutMs: 2000, { top().isEmpty ? nil : true }) != nil else {
            throw AutomationError.actionFailed("The menu opened with nothing in it.")
        }
        var out: [JSONValue] = []
        func read(_ items: [AXNode], _ path: [String]) async throws {
            for item in items {
                try ctx.checkCancelled()
                guard out.count < limit, let title = item.title, !title.isEmpty else { continue }
                let here = path + [title]
                if item.children.contains(where: { $0.role == kAXMenuRole }), here.count < depth {
                    // Some apps fill a submenu only when it opens.
                    if menuItems(in: item).isEmpty {
                        _ = item.set(kAXSelectedAttribute, kCFBooleanTrue)
                        _ = try await ctx.poll(intervalMs: 40, timeoutMs: 400) { menuItems(in: item).isEmpty ? nil : true }
                        open = max(open, here.count + 1)
                    }
                    if !menuItems(in: item).isEmpty { try await read(menuItems(in: item), here); continue }
                }
                var o: [String: JSONValue] = ["path": .array(here.map(JSONValue.string))]
                if item.string(kAXMenuItemMarkCharAttribute)?.isEmpty == false { o["checked"] = .bool(true) }
                if !item.isEnabled { o["enabled"] = .bool(false) }
                out.append(.object(o))
            }
        }
        try await read(top(), [])
        return out
    }

    /// Opens a pop-up menu and finds `name` in it, however the menu nests, reading one submenu at a time
    /// (MenuSearch), then chooses it. Returns the path chosen.
    static func popUpFind(_ node: AXNode, name: String, width: String?, prefer: [String]?, exact: [String]? = nil, ctx: RunContext) async throws -> [String] {
        guard node.perform(kAXPressAction, wait: AXNode.menuWait) else { throw AutomationError.actionFailed("The pop-up menu didn't open.") }
        func close() {
            SyntheticInput.releaseAll()
            _ = try? SyntheticInput.press(KeyChord("escape"))
        }
        func items(in parent: AXNode) -> [AXNode] { menuItems(in: parent) }
        // The menu item at a path, with its submenu open. Moving to a sibling closes the one opened before.
        func item(at path: [String]) async throws -> AXNode {
            var parent = node
            for title in path {
                let from = parent
                guard let next = try await ctx.poll(intervalMs: 40, timeoutMs: 1500, { items(in: from).first { $0.title == title } }) else {
                    throw AutomationError.actionFailed("The menu changed while it was being read: \(path.joined(separator: " > ")) is gone.")
                }
                if items(in: next).isEmpty {
                    _ = next.set(kAXSelectedAttribute, kCFBooleanTrue)
                    if items(in: next).isEmpty { next.perform(kAXPressAction, wait: AXNode.menuWait) }
                }
                parent = next
            }
            return parent
        }
        let pickedWidth = width?.lowercased() == "auto" ? nil : width
        let result: MenuSearch.Result
        func read(_ path: [String]) async throws -> [MenuSearch.Item] {
            let parent = path.isEmpty ? node : try await item(at: path)
            let list = try await ctx.poll(intervalMs: 40, timeoutMs: 1000) { () -> [AXNode]? in let l = items(in: parent); return l.isEmpty ? nil : l } ?? []
            return list.map { MenuSearch.Item($0.title ?? "", submenu: $0.children.contains { $0.role == kAXMenuRole }) }
        }
        do {
            // The path as asked, when the menu has it: a name can be in it twice, such as a multichannel and a multi-mono plug-in.
            if let exact, exact.count > 1, let path = try await MenuSearch.follow(exact, children: read) { result = .found(path) } else {
                result = try await MenuSearch.find(name, width: pickedWidth, prefer: prefer ?? MenuSearch.proToolsLevels(width: pickedWidth), children: read)
            }
        } catch {
            close()
            throw error
        }
        switch result {
        case .notFound(let near):
            close()
            throw AutomationError.actionFailed("The menu has nothing called \(name)." + (near.isEmpty ? "" : " Did you mean \(near.joined(separator: ", "))?"))
        case .found(let path):
            let leaf = try await item(at: path)
            guard leaf.perform(kAXPressAction) else { close(); throw AutomationError.actionFailed("Couldn't choose \(path.last ?? name).") }
            return path
        }
    }

    /// Pro Tools asks before it replaces a plug-in on a used insert. `replace: true` answers Change; otherwise
    /// the run stops with the insert as it was.
    static func answerChangeDialog(_ step: Step, _ ctx: RunContext) async throws {
        let (app, _) = try appNode(step, ctx)
        let change = Target(role: "button", label: "Change", window: Target.openDialog)
        guard let button = try await ctx.poll(intervalMs: 50, timeoutMs: 500, { AXFinder.find(change, in: app) }) else { return }
        if step["replace"]?.boolValue == true { button.perform(kAXPressAction); return }
        if let cancel = AXFinder.find(Target(role: "button", label: "Cancel", window: Target.openDialog), in: app) { cancel.perform(kAXPressAction) }
        throw AutomationError.actionFailed("That insert already has a plug-in. Turn on Replace to change it.")
    }

    // MARK: Windows

    static func window(_ step: Step, _ ctx: RunContext) async throws -> AXNode {
        guard let title = step["title"]?.stringValue else { throw AutomationError.invalidStep("Add the window title.") }
        let (app, _) = try appNode(step, ctx)
        guard let w = try await ctx.poll(intervalMs: 60, { AXFinder.windows(of: app, title: title).first }) else {
            throw AutomationError.windowNotFound(title, timeoutMs: ctx.timeoutMs)
        }
        ctx.matchedTarget = "Window \"\(w.title ?? title)\""
        return w
    }

    static func registerWindows(_ r: ActionRegistry) {
        r.register("window.focus") { step, ctx in
            let w = try await window(step, ctx)
            if ctx.dryRun { return .bool(true) }
            let (_, app) = try appNode(step, ctx)
            try await bringForward(app, ctx: ctx)
            w.perform(kAXRaiseAction)
            w.set(kAXMainAttribute, kCFBooleanTrue)
            return .bool(true)
        }
        r.register("window.move") { step, ctx in
            let w = try await window(step, ctx)
            let f = w.frame ?? .zero
            let p = CGPoint(x: step["x"]?.doubleValue ?? f.minX, y: step["y"]?.doubleValue ?? f.minY)
            if !ctx.dryRun, !w.setPosition(p) { throw AutomationError.actionFailed("The window can't be moved.") }
            return .bool(true)
        }
        r.register("window.resize") { step, ctx in
            let w = try await window(step, ctx)
            let f = w.frame ?? .zero
            let s = CGSize(width: step["width"]?.doubleValue ?? f.width, height: step["height"]?.doubleValue ?? f.height)
            if !ctx.dryRun, !w.setSize(s) { throw AutomationError.actionFailed("The window can't be resized.") }
            return .bool(true)
        }
        r.register("window.close") { step, ctx in
            let w = try await window(step, ctx)
            if ctx.dryRun { return .bool(true) }
            guard w.node(kAXCloseButtonAttribute)?.perform(kAXPressAction) == true else { throw AutomationError.actionFailed("The window has no close button.") }
            return .bool(true)
        }
        r.register("window.describe") { step, ctx in
            let (app, _) = try appNode(step, ctx)
            let title = step["title"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
            let window = title == nil ? app.node(kAXMainWindowAttribute) ?? app.node(kAXFocusedWindowAttribute) : AXFinder.windows(of: app, title: title).first
            guard let window else { throw AutomationError.windowNotFound(title ?? "main window", timeoutMs: 0) }
            return describe(window)
        }
        r.register("window.list") { step, ctx in
            let (app, _) = try appNode(step, ctx)
            return .array(app.windows.compactMap(\.title).map(JSONValue.string))
        }
    }

    // MARK: Keys and mouse

    /// Without Accessibility, macOS drops keys and clicks without an error, so a step would look as if it had worked.
    static func forward(_ step: Step, _ ctx: RunContext) async throws {
        try requireAccessibility()
        guard let id = step["app"]?.stringValue ?? ctx.command.app else { return }
        guard let app = running(id) else { throw AutomationError.appNotRunning(id) }
        try await bringForward(app, ctx: ctx)
    }

    static func point(_ step: Step, _ ctx: RunContext, x: String = "x", y: String = "y") throws -> CGPoint {
        var p = CGPoint(x: step[x]?.doubleValue ?? 0, y: step[y]?.doubleValue ?? 0)
        if step["relativeTo"]?.stringValue == "window" {
            let (app, _) = try appNode(step, ctx)
            guard let w = AXFinder.windows(of: app, title: step["window"]?.stringValue).first, let f = w.frame else {
                throw AutomationError.windowNotFound(step["window"]?.stringValue ?? "front window", timeoutMs: 0)
            }
            p.x += f.minX; p.y += f.minY
        }
        return p
    }

    static func registerKeysAndMouse(_ r: ActionRegistry) {
        r.register("keys.press") { step, ctx in
            let path = MenuShortcuts.menu(of: step)
            // People change key commands, and app updates do too. A menu item keeps its meaning, so it goes first.
            if !path.isEmpty {
                let (app, running) = try appNode(step, ctx)
                if let item = try await menuItem(path, in: app, of: running, timeoutMs: 0, ctx: ctx) {
                    ctx.matchedTarget = "Menu " + path.joined(separator: " > ")
                    try await choose(item, path, in: app, of: running, ctx: ctx)
                    return .string(path.joined(separator: " > "))
                }
            }
            var c = try chord(step)
            if let id = step["logicKey"]?.stringValue, !id.isEmpty {
                let saved = CFPreferencesCopyAppValue("KeyCommands" as CFString, "com.apple.logic10" as CFString) as? [String: Any]
                c = try LogicKeys.chord(id, in: saved) ?? c
            }
            try await forward(step, ctx)
            if let id = step["app"]?.stringValue ?? ctx.command.app, let app = running(id) {
                let problem = ctx.typingProblem(c, app: app.localizedName ?? "the app") {
                    let focused = AXNode.app(pid: app.processIdentifier).node(kAXFocusedUIElementAttribute)
                    return TypingGuard.isTextInput(role: focused?.role, subrole: focused?.subrole)
                }
                if let problem { throw AutomationError.actionFailed(problem) }
            }
            try SyntheticInput.press(c)
            return .string(c.description)
        }
        r.register("keys.type") { step, ctx in
            let text = step["text"]?.stringValue ?? step["text"].map { "\($0)" } ?? ""
            try await forward(step, ctx)
            SyntheticInput.type(text)
            return .string(text)
        }
        r.register("keys.hold") { step, ctx in
            try await forward(step, ctx)
            try SyntheticInput.hold(try chord(step))
            return .bool(true)
        }
        r.register("keys.release") { step, _ in
            try SyntheticInput.release(try chord(step))
            return .bool(true)
        }

        r.register("mouse.click") { step, ctx in
            let p = try point(step, ctx)
            try await forward(step, ctx)
            SyntheticInput.click(at: p, button: step["button"]?.stringValue == "right" ? .right : .left, count: step["count"]?.intValue ?? 1)
            return .bool(true)
        }
        r.register("mouse.move") { step, ctx in
            try requireAccessibility()
            SyntheticInput.move(to: try point(step, ctx))
            return .bool(true)
        }
        r.register("mouse.drag") { step, ctx in
            let a = try point(step, ctx, x: "fromX", y: "fromY"), b = try point(step, ctx, x: "toX", y: "toY")
            try await forward(step, ctx)
            // Pro Tools looks at the keys when the button comes up, so they stay down until after that.
            let held = heldKeys(step)
            try await SyntheticInput.holding(held) { SyntheticInput.drag(from: a, to: b, modifiers: held) }
            return .bool(true)
        }
        r.register("mouse.position") { _, _ in
            // From the top-left corner of the main display, like every other point in a step.
            let p = CGEvent(source: nil)?.location ?? .zero
            return .object(["x": .number(p.x), "y": .number(p.y)])
        }
        r.register("mouse.scroll") { step, ctx in
            try await forward(step, ctx)
            SyntheticInput.scroll(dx: Int32(step["dx"]?.intValue ?? 0), dy: Int32(step["dy"]?.intValue ?? 0))
            return .bool(true)
        }
    }

    // MARK: System

    static func registerSystem(_ r: ActionRegistry) {
        r.register("system.appleScript") { step, ctx in
            var args: [String] = []
            if let src = step["source"]?.stringValue, !src.isEmpty { args = ["-e", src] }
            else if let file = step["file"]?.stringValue { args = [(file as NSString).expandingTildeInPath] }
            else { throw AutomationError.invalidStep("Add a script or a script file.") }
            do {
                let out = try await Shell.run("/usr/bin/osascript", args, ctx: ctx)
                return .string(out.trimmingCharacters(in: .whitespacesAndNewlines))
            } catch AutomationError.shellFailed(_, let output) {
                throw AutomationError.appleScriptFailed(output.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        r.register("system.notify") { step, ctx in
            let content = UNMutableNotificationContent()
            content.title = step["title"]?.stringValue ?? AppInfo.displayName
            content.body = step["message"]?.stringValue ?? ""
            if Bundle.main.bundleIdentifier != nil {
                let center = UNUserNotificationCenter.current()
                // A command shouldn't stop because its message can't be shown.
                guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else {
                    ctx.log("Notifications are off for \(AppInfo.displayName) in System Settings, so this wasn't shown: \(content.title) \(content.body)")
                    return .bool(false)
                }
                try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            }
            return .bool(true)
        }
        r.register("system.clipboardGet") { _, _ in
            .string(await MainActor.run { NSPasteboard.general.string(forType: .string) } ?? "")
        }
        r.register("system.clipboardSet") { step, _ in
            let text = step["text"]?.stringValue ?? ""
            await MainActor.run {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            return .string(text)
        }
        r.register("system.openURL") { step, _ in
            guard let s = step["url"]?.stringValue, let url = URL(string: s), url.scheme != nil else { throw AutomationError.invalidStep("Add a full URL, such as https://example.com.") }
            guard NSWorkspace.shared.open(url) else { throw AutomationError.actionFailed("Nothing on this Mac opens \(url.scheme ?? "") links.") }
            return .string(s)
        }
        r.register("files.reveal") { step, _ in
            guard let p = step["path"]?.stringValue else { throw AutomationError.invalidStep("Choose a file.") }
            let path = (p as NSString).expandingTildeInPath
            guard FileManager.default.fileExists(atPath: path) else { throw AutomationError.fileNotFound(path) }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            return .string(path)
        }
        r.register("midi.sendNote") { step, _ in
            let ch = UInt8(max(1, min(16, step["channel"]?.intValue ?? 1)) - 1)
            let note = UInt8(max(0, min(127, step["note"]?.intValue ?? 60)))
            let vel = UInt8(max(1, min(127, step["velocity"]?.intValue ?? 100)))
            try MIDIOut.shared.send([0x90 | ch, note, vel])
            try await Task.sleep(nanoseconds: UInt64(max(1, step["durationMs"]?.intValue ?? 100)) * 1_000_000)
            try MIDIOut.shared.send([0x80 | ch, note, 0])
            return .bool(true)
        }
        r.register("midi.sendCC") { step, _ in
            let ch = UInt8(max(1, min(16, step["channel"]?.intValue ?? 1)) - 1)
            try MIDIOut.shared.send([0xB0 | ch, UInt8(max(0, min(127, step["cc"]?.intValue ?? 0))), UInt8(max(0, min(127, step["value"]?.intValue ?? 0)))])
            return .bool(true)
        }
    }
}

/// A virtual MIDI source named after the app. DAWs see it as an input port.
public final class MIDIOut: @unchecked Sendable {
    public static let shared = MIDIOut()
    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()
    private var ready = false
    private let lock = NSLock()

    private func setUp() throws {
        if ready { return }
        guard MIDIClientCreateWithBlock(AppInfo.displayName as CFString, &client, nil) == 0,
              MIDISourceCreateWithProtocol(client, AppInfo.displayName as CFString, ._1_0, &source) == 0 else {
            throw AutomationError.actionFailed("Couldn't open the MIDI port.")
        }
        ready = true
    }

    /// Sends one MIDI 1.0 channel message (2 or 3 bytes) as a Universal MIDI Packet.
    public func send(_ bytes: [UInt8]) throws {
        lock.lock(); defer { lock.unlock() }
        try setUp()
        let b1 = UInt32(bytes.count > 1 ? bytes[1] : 0), b2 = UInt32(bytes.count > 2 ? bytes[2] : 0)
        var word: UInt32 = 0x2000_0000 | UInt32(bytes[0]) << 16 | b1 << 8 | b2
        var list = MIDIEventList()
        let src = source
        withUnsafeMutablePointer(to: &list) { lp in
            let packet = MIDIEventListInit(lp, ._1_0)
            _ = MIDIEventListAdd(lp, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
            _ = MIDIReceivedEventList(src, lp)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
#endif
