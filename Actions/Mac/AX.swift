#if os(macOS)
import AppKit
import ApplicationServices
import Engine

/// A thin wrapper over AXUIElement. Every call is synchronous and can block if the app hangs,
/// so each app element gets a short messaging timeout.
public struct AXNode: @unchecked Sendable, Hashable {
    public let element: AXUIElement

    public init(_ element: AXUIElement) { self.element = element }

    public static func app(pid: pid_t) -> AXNode {
        let e = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(e, 1.0)
        return AXNode(e)
    }

    public static var systemWide: AXNode { AXNode(AXUIElementCreateSystemWide()) }

    public static func == (a: AXNode, b: AXNode) -> Bool { CFEqual(a.element, b.element) }
    public func hash(into h: inout Hasher) { h.combine(CFHash(element)) }

    // MARK: Attributes

    public func raw(_ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &v) == .success else { return nil }
        return v
    }

    public func string(_ name: String) -> String? {
        guard let v = raw(name) else { return nil }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }

    public func node(_ name: String) -> AXNode? {
        guard let v = raw(name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return AXNode(v as! AXUIElement)
    }

    public func nodes(_ name: String) -> [AXNode] {
        guard let arr = raw(name) as? [AnyObject] else { return [] }
        return arr.compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? AXNode(item as! AXUIElement) : nil
        }
    }

    /// The process that owns this element.
    public var pid: pid_t? {
        var p: pid_t = 0
        return AXUIElementGetPid(element, &p) == .success ? p : nil
    }

    public var role: String? { string(kAXRoleAttribute) }
    public var subrole: String? { string(kAXSubroleAttribute) }
    public var title: String? { string(kAXTitleAttribute) }
    public var label: String? { string(kAXDescriptionAttribute) }
    public var help: String? { string(kAXHelpAttribute) }
    public var identifier: String? { string("AXIdentifier") }
    public var children: [AXNode] { nodes(kAXChildrenAttribute) }
    public var windows: [AXNode] { nodes(kAXWindowsAttribute) }
    public var parent: AXNode? { node(kAXParentAttribute) }
    public var isEnabled: Bool { (raw(kAXEnabledAttribute) as? Bool) ?? true }

    public var value: JSONValue { raw(kAXValueAttribute).map(Self.json) ?? .null }

    static func json(_ v: CFTypeRef) -> JSONValue {
        if let s = v as? String { return .string(s) }
        if let b = v as? Bool, CFGetTypeID(v) == CFBooleanGetTypeID() { return .bool(b) }
        if let n = v as? NSNumber { return .number(n.doubleValue) }
        if CFGetTypeID(v) == AXUIElementGetTypeID() { return .string(AXNode(v as! AXUIElement).bestLabel ?? "") }
        return .null
    }

    /// The text a person would read as this control's name.
    public var bestLabel: String? {
        for candidate in [title, label, node(kAXTitleUIElementAttribute)?.title, node(kAXTitleUIElementAttribute)?.value.stringValue, help] {
            if let c = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { return c }
        }
        if role == kAXStaticTextRole, let v = value.stringValue, !v.isEmpty { return v }
        return nil
    }

    /// Role, title, label, value and children in one call to the app, instead of five. An attribute the control doesn't have comes back as an error value, which reads as nil here.
    func snapshot() -> (node: UIDumpNode, children: [AXNode]) {
        let names = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXChildrenAttribute]
        var out: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &out) == .success,
              let v = out as? [AnyObject], v.count == names.count else {
            return (UIDumpNode(role: role, title: title, label: label, value: value.stringValue ?? value.doubleValue.map { String($0) }), children)
        }
        let held = Self.json(v[3])
        let kids = (v[4] as? [AnyObject])?.compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? AXNode($0 as! AXUIElement) : nil }
        return (UIDumpNode(role: v[0] as? String, title: v[1] as? String, label: v[2] as? String,
                           value: held.stringValue ?? held.doubleValue.map { String($0) }), kids ?? [])
    }

    public var frame: CGRect? {
        guard let p = raw(kAXPositionAttribute), let s = raw(kAXSizeAttribute) else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    // MARK: Actions

    /// Performs an action, and says whether the app got it. An action that opens a dialog or a menu can keep the call
    /// waiting until that closes. macOS gives up after `wait` seconds (6 if it isn't set) and reports "can't complete",
    /// though the button was pressed, so that counts as done: pressing again would press it twice.
    @discardableResult
    public func perform(_ action: String, wait: Float = 1) -> Bool {
        AXUIElementSetMessagingTimeout(element, wait)
        defer { AXUIElementSetMessagingTimeout(element, 0) }
        // An app that isn't running gives the same answer, so look before the press: after it, choosing Quit may have
        // closed the app. A frozen app gives it too, and can't be told from one showing a dialog.
        let running = isAppRunning
        let result = AXUIElementPerformAction(element, action as CFString)
        return result == .success || (result == .cannotComplete && running)
    }

    var isAppRunning: Bool {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success && kill(pid, 0) == 0
    }

    /// How long to wait for a press that opens a menu. The menu itself is then looked for.
    static let menuWait: Float = 0.3

    public var actions: [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success else { return [] }
        return (names as? [String]) ?? []
    }

    @discardableResult
    public func set(_ name: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(element, name as CFString, value) == .success
    }

    public func setPosition(_ p: CGPoint) -> Bool {
        var v = p
        guard let ax = AXValueCreate(.cgPoint, &v) else { return false }
        return set(kAXPositionAttribute, ax)
    }

    public func setSize(_ s: CGSize) -> Bool {
        var v = s
        guard let ax = AXValueCreate(.cgSize, &v) else { return false }
        return set(kAXSizeAttribute, ax)
    }

    /// A short description for the run log: "AXButton "Create" in "New Tracks"".
    public var summary: String {
        var s = role ?? "AXUnknown"
        if let l = bestLabel { s += " \"\(l)\"" }
        if let id = identifier { s += " #\(id)" }
        return s
    }
}

// MARK: Remembering controls

/// Controls that `ui.list` found, by a short name, so a script that goes through a long table or a mixer strip doesn't
/// search the window again for each cell. Holds the latest few thousand; one that has gone is looked up again.
final class AXRefs: @unchecked Sendable {
    static let shared = AXRefs()
    private var nodes: [String: AXNode] = [:]
    private var order: [String] = []
    private var next = 0
    private let lock = NSLock()

    func keep(_ node: AXNode) -> String {
        lock.withLock {
            next += 1
            let name = "c\(next)"
            nodes[name] = node
            order.append(name)
            if order.count > 6000 {
                for old in order.prefix(2000) { nodes[old] = nil }
                order.removeFirst(2000)
            }
            return name
        }
    }

    /// The control, if it's still there: a control that has gone no longer gives its role.
    func node(_ name: String?) -> AXNode? {
        guard let name, let n = lock.withLock({ nodes[name] }), n.role != nil else { return nil }
        return n
    }
}

// MARK: Finding controls

public enum AXFinder {
    /// "button" → "AXButton", "popUpButton" → "AXPopUpButton". Already-prefixed roles pass through.
    public static func axRole(_ role: String) -> String {
        if role.hasPrefix("AX") { return role }
        let aliases: [String: String] = ["popup": "AXPopUpButton", "dropdown": "AXPopUpButton", "checkbox": "AXCheckBox", "textfield": "AXTextField",
                                         "text": "AXStaticText", "field": "AXTextField", "toggle": "AXCheckBox", "tab": "AXRadioButton", "row": "AXRow"]
        if let a = aliases[role.lowercased()] { return a }
        return "AX" + role.prefix(1).uppercased() + role.dropFirst()
    }

    static func normalize(_ s: String) -> String {
        s.replacingOccurrences(of: "…", with: "...").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Exact (case-insensitive) unless the pattern has a wildcard.
    public static func labelMatches(_ pattern: String, _ node: AXNode) -> Bool {
        let p = normalize(pattern)
        var candidates = [node.title, node.label, node.node(kAXTitleUIElementAttribute)?.title,
                          node.node(kAXTitleUIElementAttribute)?.value.stringValue, node.help,
                          node.role == kAXStaticTextRole ? node.value.stringValue : nil].compactMap { $0 }.map(normalize).filter { !$0.isEmpty }
        if candidates.isEmpty, let t = rowText(node) { candidates = [normalize(t)] }
        if p.contains("*") || p.contains("?") { return candidates.contains { Wildcard.matches(p, $0) } }
        return candidates.contains { $0.caseInsensitiveCompare(p) == .orderedSame }
    }

    /// What a list row or table cell with no name of its own says: the first text in it, such as a place in a file dialog's sidebar.
    static func rowText(_ node: AXNode) -> String? {
        guard [kAXRowRole, kAXCellRole].contains(node.role ?? "") else { return nil }
        let texts = TreeSearch.all(from: node, children: { (n: AXNode) in n.children },
                                   matches: { (n: AXNode) in [kAXStaticTextRole, kAXTextFieldRole].contains(n.role ?? "") && !(n.value.stringValue ?? n.title ?? "").isEmpty },
                                   includeRoot: false, maxNodes: 40, limit: 1)
        return texts.first.flatMap { $0.value.stringValue ?? $0.title }
    }

    /// A menu item by title: an exact (or wildcard) match first, then one that differs only in hyphens and spaces,
    /// such as "plugin" for "plug-in".
    public static func menuItem(_ name: String, in items: [AXNode]) -> AXNode? {
        if let exact = items.first(where: { labelMatches(name, $0) }) { return exact }
        return MenuMatch.pick(name, in: items.map { $0.title }).map { items[$0] }
    }

    public static func matches(_ target: Target, _ node: AXNode) -> Bool {
        if let r = target.role, node.role != axRole(r) {
            // A "button" target also matches pop-up and menu buttons that look like buttons.
            guard axRole(r) == kAXButtonRole, [kAXMenuButtonRole, kAXPopUpButtonRole].contains(node.role ?? "") else { return false }
        }
        if let id = target.identifier, node.identifier != id { return false }
        if let l = target.label, !labelMatches(l, node) { return false }
        if let v = target.value, !Target.valueMatches(v, node.value.stringValue ?? node.value.doubleValue.map { String($0) } ?? rowText(node)) { return false }
        return target.direct == true || target.role != nil || target.label != nil || target.identifier != nil || target.value != nil
    }

    /// The first dialog, modal window or sheet the app has open, if any.
    public static func openDialog(in app: AXNode) -> AXNode? {
        for w in app.windows {
            if (w.raw("AXModal") as? Bool) == true { return w }
            if let sub = w.subrole, sub == "AXDialog" || sub == "AXSystemDialog" { return w }
            if let sheet = w.children.first(where: { $0.role == "AXSheet" }) { return sheet }
        }
        // Pro Tools' confirmation dialogs are plain windows with no title and no dialog subrole, and Pro Tools also
        // leaves blank hidden windows like them, so an untitled window counts only when it holds a button.
        for w in app.windows where (w.title ?? "").isEmpty && hasButton(w, depth: 3) { return w }
        // Some Pro Tools 2026 dialogs keep their title but lose the dialog subrole: their own OK or Cancel gives them away.
        for w in app.windows where w.children.contains(where: { $0.role == "AXButton" && ["OK", "Cancel"].contains($0.title ?? "") }) { return w }
        return nil
    }

    static func hasButton(_ node: AXNode, depth: Int) -> Bool {
        guard depth > 0 else { return false }
        return node.children.contains { $0.role == "AXButton" || hasButton($0, depth: depth - 1) }
    }

    /// Windows to search, most likely first: matching title, then focused, then the rest.
    public static func windows(of app: AXNode, title: String?) -> [AXNode] {
        let all = app.windows
        if title == Target.openDialog { return openDialog(in: app).map { [$0] } ?? [] }
        if let title {
            return all.filter { w in
                guard let t = w.title else { return false }
                return title.contains("*") ? Wildcard.matches(title, t) : t.caseInsensitiveCompare(title) == .orderedSame || t.hasPrefix(title)
            }
        }
        var out: [AXNode] = []
        if let f = app.node(kAXFocusedWindowAttribute) { out.append(f) }
        if let m = app.node(kAXMainWindowAttribute), !out.contains(m) { out.append(m) }
        out += all.filter { !out.contains($0) }
        // Sheets and floating panels can sit outside the window list.
        return out
    }

    /// The container test for a target's `within`, if it has one.
    static func insideFilter(_ target: Target) -> ((AXNode) -> Bool)? {
        guard let w = target.within, !w.isEmpty else { return nil }
        return { (node: AXNode) -> Bool in labelMatches(w, node) }
    }

    /// Breadth-first search, so the nearest match wins. Bounded so a huge mixer window can't hang a run.
    public static func find(_ target: Target, in app: AXNode, maxNodes: Int = 8000) -> AXNode? {
        if let n = AXRefs.shared.node(target.ref) { return n }
        if isNested(target) { return nested(target, in: app, maxNodes: maxNodes, limit: 1).last }
        for window in windows(of: app, title: target.window) {
            if let path = target.path {
                var node = window
                var ok = true
                for i in path {
                    let kids = node.children
                    guard i >= 0, i < kids.count else { ok = false; break }
                    node = kids[i]
                }
                if ok, target.role == nil && target.label == nil && target.identifier == nil || matches(target, node) { return node }
                continue
            }
            let hits = TreeSearch.all(from: window, children: { (n: AXNode) in n.children }, matches: { (n: AXNode) in matches(target, n) },
                                      inside: insideFilter(target),
                                      maxNodes: maxNodes, limit: (target.index ?? 0) + 1)
            if let n = hits.dropFirst(target.index ?? 0).first { return n }
        }
        return beside(target, in: app)
    }

    static func isNested(_ target: Target) -> Bool { target.inside?.isEmpty == false || target.direct == true }

    /// Matches for a target that says which controls it's inside. The search starts at the innermost one that's still
    /// known from an earlier `ui.list`, else at the window. With an `index`, the last item is the one it means.
    static func nested(_ target: Target, in app: AXNode, maxNodes: Int = 8000, limit: Int = 500) -> [AXNode] {
        let steps = target.inside ?? []
        let known = steps.indices.reversed().lazy.compactMap { i in AXRefs.shared.node(steps[i].ref).map { (i, $0) } }.first
        let roots = known.map { [$0.1] } ?? windows(of: app, title: target.window)
        let rest = known.map { Array(steps[($0.0 + 1)...]) } ?? steps
        for root in roots {
            guard let node = TreeSearch.descend(from: root, steps: rest, children: { (n: AXNode) in n.children },
                                                matches: { (t: Target, n: AXNode) in matches(t, n) }, within: insideFilter) else { continue }
            let out = TreeSearch.below(node, target, children: { (n: AXNode) in n.children }, matches: { (t: Target, n: AXNode) in matches(t, n) },
                                       within: insideFilter, maxNodes: maxNodes, limit: limit)
            if let i = target.index { if out.count > i { return out } } else if !out.isEmpty { return out }
        }
        return []
    }

    /// Roles that hold a value, and so can have their caption beside them as a separate text.
    static let captionedRoles: Set<String> = [kAXPopUpButtonRole, kAXTextFieldRole, kAXComboBoxRole, kAXSliderRole, kAXCheckBoxRole, kAXIncrementorRole]

    /// A control with no name of its own, by the text shown to its left. Only tried when nothing has the name itself.
    static func beside(_ target: Target, in app: AXNode) -> AXNode? {
        guard let label = target.label, let role = target.role.map(axRole), captionedRoles.contains(role), target.index == nil, target.path == nil,
              target.within == nil, target.identifier == nil, target.value == nil else { return nil }
        for window in windows(of: app, title: target.window) {
            let nodes = TreeSearch.all(from: window, children: { (n: AXNode) in n.children },
                                       matches: { (n: AXNode) in n.role == kAXStaticTextRole || n.role == role }, maxNodes: 1500)
            var texts: [(text: String, box: BesideText.Box)] = [], controls: [(node: AXNode, box: BesideText.Box)] = []
            for n in nodes {
                guard let f = n.frame else { continue }
                let box = BesideText.Box(x: f.minX, y: f.minY, w: f.width, h: f.height)
                if n.role == role { if n.bestLabel == nil { controls.append((n, box)) } } else if let t = n.bestLabel { texts.append((t, box)) }
            }
            if let i = BesideText.pick(label, texts: texts, controls: controls.map(\.box)) { return controls[i].node }
        }
        return nil
    }

    /// Every match, in the order `find` counts them, from the first window that has any.
    /// Item `i` is what `find` returns with `index: i`.
    public static func findAll(_ target: Target, in app: AXNode, maxNodes: Int = 8000, limit: Int = 500) -> [AXNode] {
        if let n = AXRefs.shared.node(target.ref) { return [n] }
        var t = target
        t.index = nil
        if isNested(t) { return nested(t, in: app, maxNodes: maxNodes, limit: limit) }
        guard t.path == nil else { return find(t, in: app).map { [$0] } ?? [] }
        for window in windows(of: app, title: t.window) {
            let out = TreeSearch.all(from: window, children: { (n: AXNode) in n.children }, matches: { (n: AXNode) in matches(t, n) },
                                     inside: insideFilter(t), maxNodes: maxNodes, limit: limit)
            if !out.isEmpty { return out }
        }
        return []
    }

    /// Roles a step can act on, for listing what's in a window when a control isn't found.
    static let actionableRoles: Set<String> = [kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole,
                                               kAXTextFieldRole, kAXComboBoxRole, kAXSliderRole, kAXStaticTextRole, kAXRowRole,
                                               kAXCellRole, kAXTabGroupRole, "AXSearchField", "AXDisclosureTriangle", "AXIncrementor"]

    /// The named controls in the window a target looks in (or the front window, when that one isn't open), as
    /// targets, nearest first. Bounded like `find`. StepRepair picks the closest for the failure card.
    public static func controls(near target: Target, in app: AXNode, maxNodes: Int = 4000, limit: Int = 400) -> [Target] {
        var ws = windows(of: app, title: target.window)
        if ws.isEmpty { ws = Array(windows(of: app, title: nil).prefix(1)) }
        var out: [Target] = []
        for window in ws.prefix(2) {
            let nodes = TreeSearch.all(from: window, children: { (n: AXNode) in n.children },
                                       matches: { (n: AXNode) in actionableRoles.contains(n.role ?? "") && (n.bestLabel ?? n.identifier) != nil },
                                       maxNodes: maxNodes, limit: limit - out.count)
            out += nodes.map { Target(role: $0.role, label: $0.bestLabel, identifier: $0.identifier) }
            if out.count >= limit { break }
        }
        return out
    }

    /// Index path from the window, saved by the inspector as a fallback for controls without labels.
    public static func path(of node: AXNode) -> (window: String?, path: [Int])? {
        var path: [Int] = []
        var current = node
        while let parent = current.parent {
            if current.role == kAXWindowRole { return (current.title, path.reversed()) }
            guard let i = parent.children.firstIndex(of: current) else { return nil }
            path.append(i)
            current = parent
        }
        return current.role == kAXWindowRole ? (current.title, path.reversed()) : nil
    }
}

// MARK: Menus

public enum AXMenu {
    /// Walks the menu bar by titles. "..." matches "…".
    public static func item(_ path: [String], in app: AXNode) -> AXNode? {
        guard let bar = app.node(kAXMenuBarAttribute), !path.isEmpty else { return nil }
        var level = bar.children
        var current: AXNode?
        for (i, name) in path.enumerated() {
            guard let hit = AXFinder.menuItem(name, in: level) else { return nil }
            current = hit
            if i < path.count - 1 {
                // A menu bar item or a submenu item holds one AXMenu, which holds the items.
                level = hit.children.flatMap { $0.role == kAXMenuRole ? $0.children : [$0] }
            }
        }
        return current
    }

    public static func isChecked(_ node: AXNode) -> Bool {
        if let mark = node.string(kAXMenuItemMarkCharAttribute), !mark.isEmpty { return true }
        return false
    }

    /// All items under the menu bar, for the inspector and the update check.
    public static func allPaths(in app: AXNode, limit: Int = 3000) -> [[String]] { allItems(in: app, limit: limit).map(\.path) }

    /// Every item that shows a keyboard shortcut.
    public static func shortcuts(in app: AXNode) -> [MenuShortcut] {
        allItems(in: app).compactMap { path, node in
            let char = node.string(kAXMenuItemCmdCharAttribute), glyph = (node.raw(kAXMenuItemCmdGlyphAttribute) as? NSNumber)?.intValue
            let code = (node.raw(kAXMenuItemCmdVirtualKeyAttribute) as? NSNumber)?.intValue
            // Items with no shortcut have none of the three; some report key code 0, which is also the A key, so a
            // code counts only beside a character or a glyph, or when it isn't 0.
            let hasText = !(char ?? "").isEmpty || (glyph ?? 0) != 0
            guard hasText || (code ?? 0) != 0 else { return nil }
            let mods = (node.raw(kAXMenuItemCmdModifiersAttribute) as? NSNumber)?.intValue ?? 0
            guard let chord = MenuShortcuts.chord(character: char, glyph: glyph, keyName: code.flatMap(SyntheticInput.keyName(for:)), modifiers: mods) else { return nil }
            return MenuShortcut(path: path, key: chord.description, enabled: node.isEnabled)
        }
    }

    /// The Apple menu is left out: it isn't the app's, and its Log Out item holds the user's name.
    static func allItems(in app: AXNode, limit: Int = 3000) -> [(path: [String], node: AXNode)] {
        guard let bar = app.node(kAXMenuBarAttribute) else { return [] }
        var out: [(path: [String], node: AXNode)] = []
        func walk(_ node: AXNode, _ prefix: [String]) {
            guard out.count < limit, !Task.isCancelled else { return }
            for child in node.children {
                if child.role == kAXMenuRole { walk(child, prefix); continue }
                guard let t = child.title, !t.isEmpty else { continue }
                if prefix.isEmpty, t == "Apple" { continue }
                let p = prefix + [t]
                let sub = child.children
                if sub.isEmpty || prefix.isEmpty == false && sub.allSatisfy({ $0.role != kAXMenuRole }) { if !prefix.isEmpty { out.append((p, child)) } }
                if !sub.isEmpty { walk(child, p) }
            }
        }
        walk(bar, [])
        return out
    }
}
#endif
