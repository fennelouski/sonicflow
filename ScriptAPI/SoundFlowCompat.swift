import Foundation
import Engine

/// Runs common SoundFlow scripts. `sf.*` calls are synchronous, like SoundFlow's: each one runs as an engine step
/// and waits for it, so scripts get SonicFlow's waits, retries, label fixes and run log.
/// Research behind the choice of calls: docs/research/soundflow-script-api.md.
public enum SoundFlowCompat {
    /// Evaluated after the main prelude and after `input` is set.
    public static var source: String {
        let json = (try? JSONSerialization.data(withJSONObject: SoundFlowScript.missing, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return "const __sfMissing = \(json);\n" + body
    }

    static let body = #"""
"use strict";
var event = { props: (typeof input === "object" && input) ? input : {} };
const __sfFail = (what, advice) => { throw new Error(`${what} isn't supported in SonicFlow yet.` + (advice ? " " + advice : "")); };

// SoundFlow actions take an options object and an optional error message or callback.
const __act = (opts, second, body) => {
  opts = opts || {};
  try {
    return Object.assign({ success: true, error: null, userCancelled: false }, body(opts) || {});
  } catch (e) {
    if (typeof second === "function") { second(e); return { success: false, error: e.message, userCancelled: false }; }
    if (opts.onError === "Continue" || opts.failIfNotFound === false) return { success: false, error: e.message, userCancelled: false };
    if (typeof second === "string") throw new Error(second);
    throw e;
  }
};
// SoundFlow's timeout: -1 waits for as long as it takes; here, up to a day.
const __ms = (t, usual) => (t === undefined || t === null ? usual : t < 0 ? 86400000 : t);
const __held = (opts) => {
  const held = [opts.isShift && "shift", opts.isCommand && "cmd", opts.isOption && "opt", opts.isControl && "ctrl"].filter((x) => x);
  return held.length ? { modifiers: held.join("+") } : {};
};
// A piece of text as SoundFlow gives a control's title, role and so on: { value }, refreshed by invalidate().
const __text = (v) => ({ get value() { const x = typeof v === "function" ? v() : v; return x === undefined || x === null ? "" : String(x); }, invalidate() { return this; } });
// A pop-up menu's items as SoundFlow gives them to menuSelector and in popupMenuFetchAllItems().menuItems.
const __menuItems = (found) => (found || []).map((i) => ({ path: i.path, names: i.path, Path: i.path, Names: i.path, title: i.path[i.path.length - 1],
  isMenuChecked: i.checked === true, isEnabled: i.enabled !== false,
  element: { isMenuChecked: i.checked === true, isEnabled: i.enabled !== false, title: __text(i.path[i.path.length - 1]) }, toString() { return this.path.join(" > "); } }));
const __pattern = (kind, s) => ({ is: s, startsWith: s + "*", endsWith: "*" + s, contains: "*" + s + "*" })[kind];
const __wild = (p, s) => new RegExp("^" + p.split("*").map((x) => x.replace(/[.+?^${}()|[\]\\]/g, "\\$&")).join(".*") + "$", "i").test(s || "");
// SoundFlow's click options as a real mouse click: held keys, and a point measured from the top-left corner.
const __mouse = (opts) => {
  const p = Object.assign({ mouse: true }, __held(opts));
  const r = opts.relativePosition;
  if (r && (opts.anchor === undefined || opts.anchor === "TopLeft")) { p.offsetX = r.x; p.offsetY = r.y; }
  else if (r || opts.anchor) __sfFail("mouseClickElement with anchor " + opts.anchor, "Use anchor TopLeft, or no anchor for the centre.");
  return p;
};
const __roles = { buttons: "button", checkBoxes: "checkBox", comboBoxes: "comboBox", popupButtons: "popUpButton", radioButtons: "radioButton",
  sliders: "slider", faders: "slider", textFields: "textField", textAreas: "textArea", menuItems: "menuItem", groups: "group",
  tables: "table", scrollAreas: "scrollArea", scrollBars: "scrollBar", tabGroups: "tabGroup", splitGroups: "splitGroup",
  radioGroups: "radioGroup", sheets: "sheet", outlines: "outline", rows: "row", cells: "cell", columns: "column",
  staticTexts: "staticText", images: "image", children: null };

class SfQuery {
  constructor(collection, field) { this.collection = collection; this.field = field; }
  _f(kind, s) { return this.collection._filter(this.field, __pattern(kind, String(s))); }
  is(s) { return this._f("is", s); }
  startsWith(s) { return this._f("startsWith", s); }
  endsWith(s) { return this._f("endsWith", s); }
  contains(s) { return this._f("contains", s); }
  matches(re) {
    const r = re instanceof RegExp ? new RegExp(re.source, re.flags.replace(/[gy]/g, "")) : new RegExp(String(re));
    return this.collection._test(this.field, (s) => r.test(s), String(r));
  }
  get isNull() { __sfFail("isNull filters"); }
  get isNullOrEmpty() { __sfFail("isNullOrEmpty filters"); }
}

class SfCollection {
  // `any` is set for `children`, which holds controls of every role.
  constructor(owner, role, label, windows, value, tests, any) { Object.assign(this, { owner, role, label, windows, value, tests: tests || [], any: any === true }); }
  _with(o) { return Object.assign(new SfCollection(this.owner, this.role, this.label, this.windows, this.value, this.tests, this.any), o); }
  // Filters a target can't hold, such as a regular expression or a second text filter: list the controls, then check each.
  _test(field, ok, text) {
    if (field === "role") __sfFail("Regular-expression filters on whoseRole", "Use whoseRole.is.");
    return this._with({ tests: this.tests.concat({ field, ok, text }) });
  }
  _passes(info) {
    const text = { title: info.title || info.label, description: info.label || info.title, label: info.label || info.title, value: info.value };
    return this.tests.every((t) => t.ok(String(text[t.field] === undefined || text[t.field] === null ? "" : text[t.field])));
  }
  get _wanted() { return this.tests.map((t) => `${t.field} ${t.text}`).join(" and "); }
  _filter(field, pattern) {
    if (field === "role") return this._with({ role: pattern.replace(/^AX/, "") });
    // A value filter goes in the target's value, so it combines with one title filter.
    if (field === "value") {
      if (this.windows) __sfFail("whoseValue on windows", "Filter windows by title.");
      if (this.value !== undefined) __sfFail("Two value filters on one collection");
      return this._with({ value: pattern });
    }
    if (this.label !== undefined) return this._test(field, (s) => __wild(pattern, s), pattern);
    return this._with({ label: pattern });
  }
  get whoseTitle() { return new SfQuery(this, "title"); }
  get whoseDescription() { return new SfQuery(this, "description"); }
  get whoseLabel() { return new SfQuery(this, "label"); }
  get whoseRole() { return new SfQuery(this, "role"); }
  get whoseFullRole() { return new SfQuery(this, "role"); }
  get whoseValue() { return new SfQuery(this, "value"); }
  get first() { return !this.tests.length ? this._first : this.windows ? new SfMatchedWindow(this) : new SfMatched(this); }
  get _first() { return this._target(false); }
  // With `own`, only the controls directly inside the owner, which `within` can't say.
  _target(own) {
    if (this.windows) return new SfWindow(this.owner.app, this.label);
    const t = {};
    if (this.role) t.role = this.role;
    if (this.label !== undefined) t.label = this.label;
    if (this.value !== undefined) t.value = this.value;
    if (this.owner.windowTitle !== undefined) t.window = this.owner.windowTitle;
    // Children of an element are searched inside it, not across the whole window: one named control goes in `within`,
    // and anything harder to name (an untitled one, an item of allItems, a section inside a strip) goes in `inside`.
    if (this.owner instanceof SfElement) {
      const { window, ref, ...o } = this.owner.target;
      if (!own && Object.keys(o).every((k) => k === "role" || k === "label") && o.label !== undefined && !ref) t.within = o.label;
      else {
        const { inside, ...last } = o;
        t.inside = (inside || []).concat(__clean(Object.assign(last, { ref })));
      }
    }
    return new SfElement(this.owner.app, t);
  }
  getByTitle(title) { return this.whoseTitle.is(title).first; }
  get exists() { return this.first.exists; }
  get allItems() {
    if (!this.windows) {
      // `children` are the control's own, as in SoundFlow, not everything further down.
      const base = this._target(this.any).target;
      if (this.any) base.direct = true;
      const found = __sync("ui.list", { app: this.owner.app, target: base, refs: true }) || [];
      return found.map(({ ref, ...info }, i) => new SfElement(this.owner.app, __clean(Object.assign({}, base, { index: i, ref })), info)).filter((e) => this._passes(e.info));
    }
    const titles = __sync("window.list", { app: this.owner.app }) || [];
    return titles.filter((t) => (this.label === undefined || __wild(this.label, t)) && this._passes({ title: t })).map((t) => new SfWindow(this.owner.app, t));
  }
  get count() { return this.allItems.length; }
  invalidate() { return this; }
  waitFor(o, second) { return this.first.elementWaitFor(o, second); }
}

class SfNode {
  constructor(app, windowTitle) { this.app = app; this.windowTitle = windowTitle; }
  invalidate() { return this; }
  getFirstWithTitle(t) { return new SfCollection(this, null).whoseTitle.is(t).first; }
  getFirstWithDescription(t) { return new SfCollection(this, null).whoseDescription.is(t).first; }
  getFirstWithLabel(t) { return new SfCollection(this, null).whoseLabel.is(t).first; }
  getFirstWithTitleContaining(t) { return new SfCollection(this, null).whoseTitle.contains(t).first; }
  getFirstWithDescriptionContaining(t) { return new SfCollection(this, null).whoseDescription.contains(t).first; }
  childrenByRole(role) { return new SfCollection(this, String(role).replace(/^AX/, "")); }
  getFirstOf(role) { return this.childrenByRole(role).first; }
}
for (const [name, role] of Object.entries(__roles)) {
  Object.defineProperty(SfNode.prototype, name, { get() { return new SfCollection(this, role, undefined, undefined, undefined, undefined, role === null); } });
}

class SfElement extends SfNode {
  constructor(app, target, info) { super(app, target.window); this.target = target; this.info = info; }
  _p(extra) { return Object.assign({ app: this.app, target: this.target }, extra || {}); }
  get exists() { return __sync("ui.exists", this._p()) === true; }
  elementClick(o, second) {
    return __act(o, second, (opts) => { __sync(opts.actionName === "AXShowMenu" ? "ui.rightClick" : "ui.click", this._p()); });
  }
  mouseClickElement(o, second) {
    return __act(o, second, (opts) => {
      if (opts.isRightClick) return void __sync("ui.rightClick", this._p());
      if (opts.clickCount === 2) return void __sync("ui.doubleClick", this._p());
      __sync("ui.click", this._p(__mouse(opts)));
    });
  }
  elementWaitFor(o, second) {
    return __act(o, second, (opts) => {
      const gone = opts.waitType === "Disappear" || opts.waitForNoElement;
      const p = this._p(opts.timeout ? { timeoutMs: __ms(opts.timeout) } : {});
      if (gone) { __sync("wait.elementGone", p); return { element: null }; }
      __sync("wait.element", p);
      return { element: this };
    });
  }
  checkboxSet(o, second) {
    return __act(o, second, (opts) => {
      if (opts.targetValue === "Toggle" || opts.targetValue === undefined) __sync("ui.click", this._p());
      else __sync("ui.setValue", this._p({ value: opts.targetValue === "Enable" }));
    });
  }
  popupMenuSelect(o, second) {
    return __act(o, second, (opts) => {
      let path = (opts.menuPath || []).map(String);
      if (typeof opts.menuSelector === "function") {
        const item = opts.menuSelector(this._items(opts));
        if (!item || !item.path) throw new Error("menuSelector didn't return a menu item, so nothing was chosen.");
        path = item.path;
      }
      if (!path.length) throw new Error("popupMenuSelect needs a menuPath or a menuSelector.");
      // A right-click menu: open it on this control and choose the item.
      if (opts.isRightClick) return void __sync("ui.rightClick", this._p(Object.assign({ item: path }, __held(opts))));
      __sync("ui.setValue", this._p(Object.assign({ value: path.length === 1 ? path[0] : path }, __held(opts))));
    });
  }
  _items(opts) { return __menuItems(__sync("ui.popUpItems", this._p(opts.isRightClick ? { rightClick: true } : {}))); }
  // Every item in the pop-up and its submenus. The menu is always closed again, whatever dismissMenu says.
  popupMenuFetchAllItems(o, second) {
    return __act(o, second, (opts) => {
      return { menuItems: this._items(opts) };
    });
  }
  elementSetTextFieldWithAreaValue(o, second) { return __act(o, second, (opts) => { __sync("ui.setValue", this._p({ value: String(opts.value) })); }); }
  elementSetTextAreaValue(o, second) { return this.elementSetTextFieldWithAreaValue(o, second); }
  get value() {
    const el = this;
    return {
      get value() { const v = __sync("ui.getValue", el._p()); return v === null || v === undefined ? "" : String(v); },
      get intValue() { return parseInt(this.value, 10); },
      get doubleValue() { return parseFloat(this.value); },
      invalidate() { return this; },
    };
  }
  // What the control says now, or "" when it isn't there. A control asked for by its exact name has that name.
  _read(field) { try { return this._details()[field]; } catch (e) { return ""; } }
  get title() {
    return __text(() => {
      if (this.info) return this.info.title || this.info.label;
      const l = this.target.label;
      return l !== undefined && !/[*?]/.test(l) ? l : this._read("title") || this._read("label");
    });
  }
  get description() { return __text(() => (this.info ? this.info.label : this._read("label"))); }
  get role() { return __text(() => (this.info ? this.info.role : this._read("role"))); }
  get isCheckBoxChecked() { const v = __sync("ui.getValue", this._p()); return v === true || v === 1 || v === "1"; }
  // Position and state now, for this control among those its target matches.
  _details() {
    const t = Object.assign({}, this.target), i = t.ref ? 0 : t.index || 0;
    if (!t.ref) delete t.index;
    const found = (__sync("ui.list", { app: this.app, target: t, details: true }) || [])[i];
    if (!found) throw new Error(`No control matches ${t.label || t.role || "this"}.`);
    return found;
  }
  get isEnabled() { return this._details().enabled !== false; }
  // On screen, from the top-left corner of the main display: x, y, w and h.
  get frame() {
    const f = this._details().frame;
    if (!f) throw new Error("The control has no position on screen.");
    return f;
  }
  get position() { const f = this.frame; return { x: f.x, y: f.y }; }
}

class SfWindow extends SfNode {
  constructor(app, title) { super(app, title); this.titlePattern = title; }
  _titles() { return __sync("window.list", { app: this.app }) || []; }
  get exists() { return this.titlePattern === undefined ? this._titles().length > 0 : this._titles().some((t) => __wild(this.titlePattern, t)); }
  get title() {
    return __text(() => {
      const p = this.titlePattern;
      return p !== undefined && !/[*?]/.test(p) ? p : (this._titles().find((t) => p === undefined || __wild(p, t)) || "");
    });
  }
  // On screen, from the top-left corner of the main display, as for a control.
  get frame() { return new SfElement(this.app, __clean({ role: "window", window: this.titlePattern })).frame; }
  get position() { const f = this.frame; return { x: f.x, y: f.y }; }
  get role() { return __text("AXWindow"); }
  elementWaitFor(o, second) {
    return __act(o, second, (opts) => {
      const timeout = __ms(opts.timeout || undefined, 5000);
      if (opts.waitType === "Disappear" || opts.waitForNoElement) {
        const end = Date.now() + timeout;
        while (this.exists) {
          if (Date.now() > end) throw new Error(`The ${this.titlePattern || "front"} window was still open after ${timeout / 1000} seconds.`);
          __sync("wait.time", { ms: 100 });
        }
        return { element: null };
      }
      if (this.titlePattern === undefined) __sfFail("Waiting for the main window", "Name the window with windows.whoseTitle.is(...).");
      __sync("wait.window", { app: this.app, title: this.titlePattern, timeoutMs: timeout });
      return { element: this };
    });
  }
  windowClose(o, second) { return __act(o, second, () => { __sync("window.close", { app: this.app, title: this._need() }); }); }
  elementRaise(o, second) { return __act(o, second, () => { __sync("window.focus", { app: this.app, title: this._need() }); }); }
  _need() { if (this.titlePattern === undefined) __sfFail("This call on the main window", "Name the window with windows.whoseTitle.is(...)."); return this.titlePattern; }
  elementClick() { __sfFail("Clicking a window", "Click a control inside it."); }
}

// The first control or window that passes a collection's tests, looked up again each time it's used.
const __waitUntil = (timeout, what, check) => {
  const end = Date.now() + timeout;
  while (!check()) {
    if (Date.now() > end) throw new Error(`${what} after ${timeout / 1000} seconds.`);
    __sync("wait.time", { ms: 100 });
  }
};
class SfMatched extends SfElement {
  constructor(collection) { super(collection.owner.app, { window: collection.owner.windowTitle }); this.collection = collection; }
  _find() { return this.collection.allItems[0]; }
  _now() { const e = this._find(); if (!e) throw new Error(`No control matches ${this.collection._wanted}.`); return e; }
  get target() { return this._now().target; }
  set target(t) {}
  get info() { return this._now().info; }
  set info(i) {}
  get exists() { return this._find() !== undefined; }
  elementWaitFor(o, second) {
    return __act(o, second, (opts) => {
      const gone = opts.waitType === "Disappear" || opts.waitForNoElement, wanted = this.collection._wanted;
      __waitUntil(__ms(opts.timeout || undefined, 5000), gone ? `A control matching ${wanted} was still there` : `No control matched ${wanted}`, () => this.exists !== !!gone);
      return { element: gone ? null : this };
    });
  }
}
class SfMatchedWindow extends SfWindow {
  constructor(collection) { super(collection.owner.app, undefined); this.collection = collection; }
  _find() { return this.collection.allItems[0]; }
  get titlePattern() { const w = this._find(); if (!w) throw new Error(`No window matches ${this.collection._wanted}.`); return w.titlePattern; }
  set titlePattern(t) {}
  get windowTitle() { return this.titlePattern; }
  set windowTitle(t) {}
  get exists() { return this._find() !== undefined; }
  elementWaitFor(o, second) {
    return __act(o, second, (opts) => {
      const gone = opts.waitType === "Disappear" || opts.waitForNoElement, wanted = this.collection._wanted;
      __waitUntil(__ms(opts.timeout || undefined, 5000), gone ? `A window matching ${wanted} was still open` : `No window matched ${wanted}`, () => this.exists !== !!gone);
      return { element: gone ? null : this };
    });
  }
}
// The front window: its title is read when asked for.
class SfFrontWindow extends SfWindow {
  constructor(app) { super(app, undefined); }
  _name() { return this._titles()[0]; }
  get title() { const w = this; return { get value() { return w._name() || ""; }, invalidate() { return this; } }; }
}

class SfAudioSuiteWindow extends SfWindow {
  // Render, then wait for the progress window to close before the script goes on.
  audioSuiteRender(o, second) {
    return __act(o, second, (opts) => {
      __sync("ui.click", { app: this.app, target: { role: "button", label: "Render", window: this.titlePattern } });
      if (opts.waitForRenderEnd === false) return;
      __sync("wait.time", { ms: 300 });
      __sync("wait.noDialog", { app: this.app, timeoutMs: __ms(opts.timeout || undefined, 60000) });
    });
  }
  audioSuiteSetOptions() { __sfFail("audioSuiteSetOptions", "Click the window's popup buttons, such as Selection or Clip By Clip, with popupMenuSelect."); }
}

class SfMenuItem {
  constructor(app, path) { this.app = app; this.path = path; }
  get isMenuChecked() { return __sync("menu.isChecked", { app: this.app, path: this.path }) === true; }
  get isEnabled() { return __sync("menu.isEnabled", { app: this.app, path: this.path }) === true; }
  get exists() { try { __sync("menu.isEnabled", { app: this.app, path: this.path }); return true; } catch (e) { return false; } }
  elementClick(o, second) { return __act(o, second, () => { __sync("menu.click", { app: this.app, path: this.path }); }); }
  invalidate() { return this; }
}

// Pro Tools' confirmation dialogs: whichever dialog is open, found by its having a button, since Pro Tools
// also leaves blank hidden windows that look like one (SoundFlow's confirmationButtonDialog, 2024).
class SfDialog extends SfWindow {
  constructor(app) { super(app, "@dialog"); }
  get exists() { return __sync("ui.exists", { app: this.app, target: { role: "button", window: "@dialog" } }) === true; }
  get title() { return { value: "", invalidate() { return this; } }; }
  get okButton() { return new SfElement(this.app, { role: "button", label: "OK", window: "@dialog" }); }
  get deleteButton() { return new SfElement(this.app, { role: "button", label: "Delete", window: "@dialog" }); }
  elementWaitFor(o, second) {
    return __act(o, second, (opts) => {
      const timeout = __ms(opts.timeout || undefined, 5000);
      if (opts.waitType === "Disappear" || opts.waitForNoElement) {
        __sync("wait.noDialog", { app: this.app, timeoutMs: timeout });
        return { element: null };
      }
      const end = Date.now() + timeout;
      while (!this.exists) {
        if (Date.now() > end) throw new Error(`No dialog opened within ${timeout / 1000} seconds.`);
        __sync("wait.time", { ms: 100 });
      }
      return { element: this };
    });
  }
}

class SfApp extends SfNode {
  constructor(bundleID) { super(bundleID, undefined); this.bundleID = bundleID; }
  get windows() { return new SfCollection(this, "window", undefined, true); }
  get floatingWindows() { return this.windows; }
  get mainWindow() { return new SfFrontWindow(this.app); }
  get focusedWindow() { return new SfFrontWindow(this.app); }
  // SoundFlow's faster lookups ("SFX") and its menu cache: SonicFlow has one way to look things up, always fresh.
  get sfx() { return this; }
  refreshMenuItems() { return this; }
  getWindowWithTitleStartingWith(t) { return new SfWindow(this.app, String(t) + "*"); }
  getFloatingWindowWithTitleStartingWith(t) { return this.getWindowWithTitleStartingWith(t); }
  getFloatingWindowWithTitle(t) { return new SfWindow(this.app, String(t)); }
  get isRunning() { return __sync("app.isRunning", { app: this.app }) === true; }
  appActivate(o, second) { return __act(o, second, () => { __sync("app.activate", { app: this.app }); }); }
  appActivateMainWindow(o, second) { return this.appActivate(o, second); }
  appEnsureIsRunning(o, second) { return __act(o, second, () => { __sync("app.launch", { app: this.app }); }); }
  appEnsureIsRunningAndActive(o, second) { return this.appEnsureIsRunning(o, second); }
  appWaitForActive(o, second) { return this.appActivate(o, second); }
  getMenuItem(...path) { return new SfMenuItem(this.app, path); }
  menuClick(o, second) {
    return __act(o, second, (opts) => {
      const path = opts.menuPath || [];
      if (opts.targetValue === "Enable" || opts.targetValue === "Disable") {
        const checked = __sync("menu.isChecked", { app: this.app, path }) === true;
        if (checked === (opts.targetValue === "Enable")) return {};
      }
      __sync("menu.click", { app: this.app, path });
    });
  }
}

// Pro Tools tracks, read from the Edit window. See docs/research/pro-tools-ax.md for where these titles come from.
const __ptEdit = "Edit: *";
const __ptHeader = __ptTracks.header;
const __ptName = (title) => { const t = String(title || "").trim(), i = t.lastIndexOf(" - "); return i < 0 ? t : t.slice(0, i); };
const __ptOn = (v) => String(v === null || v === undefined ? "" : v).startsWith("on state");

class SfTrack extends SfElement {
  constructor(app, name, window) { super(app, { role: "group", label: __ptHeader(name), window: window || __ptEdit }); this.name = String(name); }
  get normalizedTrackName() { return this.name; }
  // The header's whole title, such as "Vocal - Audio Track ", which the track's strip in the Mix window has too.
  get longName() { return this._read("title") || ""; }
  _part(t) { return new SfElement(this.app, Object.assign({ window: this.target.window, within: this.target.label }, t)); }
  get titleButton() { return this._part({ role: "popUpButton" }); }
  get muteButton() { return this._part({ role: "button", label: "Mute" }); }
  get soloButton() { return this._part({ role: "button", label: "Solo" }); }
  get isSelected() { return __ptTracks.selected().includes(this.name); }
  // The Output pop-up on the track. A path is a list of menu names; one name is found wherever the menu keeps it.
  trackOutputSelect(o, second) {
    return __act(o, second, (opts) => {
      const path = [].concat(opts.outputPath || []).map(String);
      if (!path.length) throw new Error("trackOutputSelect needs an outputPath.");
      const names = opts.selectForAllSelectedTracks ? __ptTracks.selected() : [];
      for (const name of names.includes(this.name) ? names : [this.name].concat(names)) {
        const output = new SfTrack(this.app, name)._part({ role: "popUpButton", label: "Audio Output Path selector" });
        if (path.length > 1) __sync("ui.setValue", output._p({ value: path }));
        else __sync("ui.popUpFind", output._p({ name: path[0] }));
      }
    });
  }
  get isMuted() { return __ptOn(__sync("ui.getValue", this.muteButton._p())); }
  get isSoloed() { return __ptOn(__sync("ui.getValue", this.soloButton._p())); }
  // Presses the button only when the track isn't already as asked.
  _press(label, targetValue) {
    const want = targetValue || "Toggle", b = this._part({ role: "button", label });
    if (want === "Toggle" || (want === "Enable") !== __ptOn(__sync("ui.getValue", b._p()))) __sync("ui.click", b._p());
  }
  trackSetMute(o, second) { return __act(o, second, (opts) => this._press("Mute", opts.targetValue)); }
  trackSetSolo(o, second) { return __act(o, second, (opts) => this._press("Solo", opts.targetValue)); }
  // Pressing the name opens Rename, so select with a real click near its top-left corner.
  trackSelect(o, second) { return this.titleButton.mouseClickElement(Object.assign({ relativePosition: { x: 5, y: 5 } }, o || {}), second); }
  // Track > Scroll to Track asks for a name or number, then scrolls the Edit window to it.
  trackScrollToView(o, second) {
    return __act(o, second, () => {
      __sync("menu.click", { app: this.app, path: ["Track", "Scroll to Track..."] });
      __sync("wait.time", { ms: 250 });
      __sync("keys.type", { app: this.app, text: this.name });
      __sync("keys.press", { app: this.app, key: "return" });
      __sync("wait.noDialog", { app: this.app, timeoutMs: 3000 });
    });
  }
  // Inserts and sends, A to J. A selector button opens the menu; an assignment button opens the plug-in (or send)
  // window, and Command-click bypasses it. Sends have the same titles (Send selector A, Send Assignment A).
  _slots(kind) { return "ABCDEFGHIJ".split("").map((s) => this._part({ role: "button", label: `${kind} ${s}` })); }
  get insertButtons() { return this._slots("Insert Assignment"); }
  get insertSelectorButtons() { return this._slots("Insert selector"); }
  get sendButtons() { return this._slots("Send Assignment"); }
  get sendSelectorButtons() { return this._slots("Send selector"); }
  _slot(n, what) {
    const i = Number(n);
    if (!(Number.isInteger(i) && i >= 1 && i <= 10)) throw new Error(`${what} needs a number from 1 to 10.`);
    return "ABCDEFGHIJ"[i - 1];
  }
  // Chooses the last item of pluginPath by name in the selector's menu, wherever the menu keeps it, so a path written
  // for "plug-in" also works where Pro Tools says "plugin". A plug-in already on the slot is replaced, as asked.
  trackInsertOrSendSelect(o, second) {
    return __act(o, second, (opts) => {
      if (opts.pluginSelector) __sfFail("trackInsertOrSendSelect with pluginSelector", "Pass a pluginPath.");
      const kind = opts.insertOrSend === "Send" ? "Send" : "Insert";
      const slot = this._slot(opts.pluginNumber, "trackInsertOrSendSelect's pluginNumber");
      const path = (opts.pluginPath || []).map(String);
      if (!path.length) throw new Error("trackInsertOrSendSelect needs a pluginPath, such as [\"no insert\"].");
      const names = opts.selectForAllSelectedTracks ? __ptTracks.selected() : [];
      const tracks = names.includes(this.name) ? names : [this.name].concat(names);
      for (const name of tracks) {
        const selector = new SfTrack(this.app, name)._part({ role: "button", label: `${kind} selector ${slot}` });
        if (opts.skipWhenValueIs !== undefined && String(__sync("ui.getValue", selector._p()) || "") === String(opts.skipWhenValueIs)) continue;
        // The path goes along, since one name can be in the menu as both a multichannel and a multi-mono plug-in.
        __sync("ui.popUpFind", selector._p(Object.assign({ name: path[path.length - 1], replace: true }, path.length > 1 ? { path } : {})));
      }
    });
  }
  // Opens or closes the plug-in window: a click on the assignment button, unless it's already as asked.
  trackInsertToggleShow(o, second) {
    return __act(o, second, (opts) => {
      const b = this._part({ role: "button", label: `Insert Assignment ${this._slot(opts.insertNumber, "trackInsertToggleShow's insertNumber")}` });
      const want = opts.targetValue || "Toggle";
      // The front plug-in window, by its own title.
      const front = () => [].concat(__sync("window.list", { app: this.app }) || []).find((t) => /^Plug-?in: /i.test(String(t)));
      if (want !== "Toggle" && /open/.test(b.value.value) === (want === "Enable")) return want === "Enable" ? { window: new SfWindow(this.app, front()) } : {};
      __sync("ui.click", b._p());
      if (!opts.waitForInsertWindow || want === "Disable") return {};
      __sync("wait.time", { ms: 300 });
      __waitUntil(__ms(opts.timeout || undefined, 5000), "No plug-in window opened", () => front() !== undefined);
      return { window: new SfWindow(this.app, front()) };
    });
  }
  // Active or inactive: Pro Tools' Command-Control-click on the insert.
  trackInsertToggleActive(o, second) {
    return __act(o, second, (opts) => {
      const slot = this._slot(opts.insertNumber, "trackInsertToggleActive's insertNumber"), want = opts.targetValue || "Toggle";
      const inactive = () => /^inactive/i.test(String(__sync("ui.getValue", this._part({ role: "button", label: `Insert selector ${slot}` })._p()) || ""));
      if (want !== "Toggle" && inactive() !== (want === "Enable")) return;
      __sync("ui.click", this._part({ role: "button", label: `Insert Assignment ${slot}` })._p({ mouse: true, modifiers: "cmd+ctrl" }));
    });
  }
  trackInsertToggleBypass(o, second) {
    return __act(o, second, (opts) => {
      const b = this._part({ role: "button", label: `Insert Assignment ${this._slot(opts.insertNumber, "trackInsertToggleBypass's insertNumber")}` });
      const want = opts.targetValue || "Toggle";
      if (want !== "Toggle" && /bypassed/.test(b.value.value) === (want === "Enable")) return;
      __sync("ui.click", b._p({ mouse: true, modifiers: "cmd" }));
    });
  }
}

// Pro Tools' Edit or Mix window, whichever is in front, even with a plug-in or other floating window over it.
class SfProToolsWindow extends SfFrontWindow {
  _name() { return this._titles().find((t) => /^(Edit|Mix): /.test(t)); }
  get sessionPath() { return String(__sdkProTools.getSessionPath().sessionPath); }
}

class SfProTools extends SfApp {
  get mainWindow() { return new SfProToolsWindow(this.app); }
  get mixWindow() { return new SfWindow(this.app, "Mix: *"); }
  get isPlaying() { return /Transport(Playing|Recording)/.test(String(__sdkProTools.getTransportState().currentSetting)); }
  _trackSet(names) {
    const headers = names.map((n) => new SfTrack(this.app, n));
    return { names, count: names.length, trackHeaders: headers, firstTrack: headers[0] || null };
  }
  trackGetSelectedTracks() { return this._trackSet(this.selectedTrackNames); }
  trackGetVisibleTracks() { return this._trackSet(this.visibleTrackNames); }
  // Showing and hiding go through Pro Tools' scripting interface, so the Track List needn't be open.
  _hide(names, hidden) { if (names.length) __sdkProTools.setTrackHiddenState({ trackNames: names, enabled: hidden }); }
  trackShowByName(o, second) {
    return __act(o, second, (opts) => {
      const names = (opts.names || (opts.name === undefined ? [] : [opts.name])).map(String);
      if (!names.length) throw new Error("trackShowByName needs names.");
      this._hide(names, false);
    });
  }
  trackVisibilityHideSelected(o, second) {
    return __act(o, second, () => { this._hide(__sdkProTools.tracks.allItems.filter((t) => t.isSelected).map((t) => t.name), true); });
  }
  // The Track List's pop-up menu, done through the scripting interface so the list needn't be open.
  _trackListMenu(path) {
    const words = path.join(" ").toLowerCase();
    const m = /^(show only|show|hide) (all|selected|inactive|audio|midi|instrument|aux|vca)\b/.exec(words);
    if (!m) __sfFail(`The Track List menu item ${path.join(" > ")}`, "Show and hide tracks with trackShowByName and trackVisibilityHideSelected.");
    const hit = (t) => (m[2] === "all" ? true : m[2] === "selected" ? t.isSelected : m[2] === "inactive" ? t.isInactive : String(t.type).toLowerCase() === m[2]);
    const all = __sdkProTools.tracks.allItems, names = (ok) => all.filter(ok).map((t) => t.name);
    const chosen = names(hit);
    if (m[1] === "hide") return this._hide(chosen, true);
    // Show first, so there's never a moment with nothing on screen, and nothing is hidden when nothing matches.
    if (!chosen.length) throw new Error(`No tracks match ${path.join(" > ")}.`);
    this._hide(chosen, false);
    if (m[1] === "show only") this._hide(names((t) => !hit(t)), true);
  }
  trackListMenu(o, second) { return __act(o, second, (opts) => { this._trackListMenu([].concat(opts.menuPath || opts.menuItemName || []).map(String)); }); }
  trackOpenListPopupMenu(o, second) {
    return __act(o, second, () => ({ popupMenu: {
      menuClickPopupMenu: (p, then) => __act(p, then, (opts) => { this._trackListMenu((opts.menuPath || []).map(String)); }),
      invalidate() { return this; },
    } }));
  }
  dialogWaitForManual(o, second) {
    return __act(o, second, (opts) => {
      const dialog = opts.dialogTitle === undefined ? this.confirmationDialog : new SfWindow(this.app, String(opts.dialogTitle));
      dialog.elementWaitFor({ timeout: opts.timeout });
      return { dialog };
    });
  }
  get newMemoryLocationDialog() { return new SfWindow(this.app, "New Memory Location"); }
  _headers() { return __sync("ui.list", { app: this.app, target: { role: "group", label: "* - * Track", window: __ptEdit } }) || []; }
  get visibleTrackNames() { return this._headers().map((h) => __ptName(h.title || h.label)); }
  get visibleTrackHeaders() { return this.visibleTrackNames.map((n) => new SfTrack(this.app, n)); }
  // Hidden tracks have no header, so they aren't listed.
  get trackNames() { return this.visibleTrackNames; }
  get selectedTrackNames() { return __ptTracks.selected(); }
  get selectedTrackHeaders() { return this.selectedTrackNames.map((n) => new SfTrack(this.app, n)); }
  get selectedTrack() { const n = this.selectedTrackNames[0]; return n === undefined ? null : new SfTrack(this.app, n); }
  get selectedTrackCount() { return this.selectedTrackNames.length; }
  trackGetByName(o) {
    const name = String((o || {}).name);
    // The Edit window, or the Mix window when that's the one that's open.
    const find = () => [__ptEdit, "Mix: *"].map((w) => new SfTrack(this.app, name, w)).find((t) => t.exists);
    let t = find();
    if (!t && (o || {}).makeVisible) { this._hide([name], false); t = find(); }
    if (!t) log.warn(`Pro Tools shows no track called ${name}.`);
    return { track: t || null };
  }
  trackSelectByName(o, second) {
    return __act(o, second, (opts) => {
      const names = (opts.names || []).map(String);
      if (!names.length) throw new Error("trackSelectByName needs names.");
      __ptTracks.select(names, opts.deselectOthers === false);
    });
  }
  _setByName(button, opts) {
    const want = opts.targetValue || "Toggle";
    for (const n of (opts.trackNames || opts.names || []).map(String)) new SfTrack(this.app, n)._press(button, want);
  }
  // Option-clicking a selected track's name deselects every track.
  trackDeselectAll(o, second) {
    return __act(o, second, () => {
      const first = this.selectedTrackNames[0];
      if (first !== undefined) new SfTrack(this.app, first).trackSelect({ isOption: true });
    });
  }
  // The counters and the edit selection, through the prelude's __ptCounter (also behind SonicFlow's proTools).
  mainCounterSetValue(o, second) {
    return __act(o, second, (opts) => {
      const want = __counterMode(opts.targetValue), old = __ptCounter.mode();
      if (old !== want) __ptCounter.setMode(want);
      return { oldValue: old };
    });
  }
  mainCounterDoWithValue(o, second) {
    return __act(o, second, (opts) => {
      __ptCounter.withMode(opts.targetValue, () => { if (typeof opts.action === "function") opts.action(); }, opts.skipCounter);
    });
  }
  getCurrentTimecode(o, second) {
    return __act(o, second, () => { const v = __ptCounter.read("Main Counter"); return { stringValue: v === null ? null : v.trim(), source: v === null ? null : "MainCounter" }; });
  }
  // Memory location N: period, the number and period on the numeric keypad, so the window needn't be open.
  memoryLocationsGoto(o, second) {
    return __act(o, second, (opts) => {
      if (opts.extendSelection) __ptMarkers.goExtending(opts.memoryLocationNumber);
      else __ptMarkers.go(opts.memoryLocationNumber);
    });
  }
  memoryLocationsGotoDelta(o, second) {
    return __act(o, second, (opts) => {
      const delta = opts.delta === undefined ? 1 : opts.delta;
      if (opts.extendSelection) __ptMarkers.goExtending(null, () => __ptMarkers.step(delta));
      else __ptMarkers.step(delta);
    });
  }
  memoryLocationsCreate(o, second) {
    return __act(o, second, (opts) => { __ptMarkers.create({ number: opts.memoryLocationNumber, name: opts.name }); });
  }
  // The window opens for the action and, with restoreWindowOpenState, closes again if it was closed.
  memoryLocationsEnsureWindow(o, second) {
    return __act(o, second, (opts) => { __ptMarkers.withWindow(opts.action, opts.restoreWindowOpenState === true); });
  }
  memoryLocationsShowWindow(o, second) {
    return __act(o, second, () => { __ptMarkers.withWindow(null, false); });
  }
  // Sets the selection in timecode, switching the counter to Timecode and back, as SoundFlow describes it.
  selectionSetTimecode(o, second) {
    return __act(o, second, (opts) => { __ptCounter.withMode("Timecode", () => __ptCounter.setSelection(opts), opts.skipCounter); });
  }
  // The nudge value: the time scale is chosen from the value's format, then the value is typed into the nudge field.
  nudgeSet(o, second) { return __act(o, second, (opts) => ({ value: __ptNudge.set(opts.value) })); }
  gridSet(o, second) { return __act(o, second, (opts) => { __ptNudge.grid(opts.gridValueName); }); }
  // The selected tracks as one object, as SoundFlow's selectedTracks gives them.
  get selectedTracks() { return this.trackGetSelectedTracks(); }
  get memoryLocationsWindow() { return new SfWindow(this.app, "Memory Locations"); }
  get confirmationDialog() { return new SfDialog(this.app); }
  get confirmationButtonDialog() { return new SfDialog(this.app); }
  // Tools and edit modes through Pro Tools' default keys (Command-1 to 7, Option-1 to 4), which choose one.
  toolsSelect(o, second) {
    return __act(o, second, (opts) => {
      const keys = { zoomer: "1", zoom: "1", trim: "2", trimmer: "2", selector: "3", select: "3", grabber: "4", grab: "4",
                     scrubber: "5", scrub: "5", pencil: "6", smart: "7" };
      const k = keys[String(opts.tool || "").toLowerCase().replace(/ ?tool$/, "")];
      if (k === undefined) __sfFail(`toolsSelect with tool ${JSON.stringify(opts.tool)}`, "Use Zoomer, Trim, Selector, Grabber, Scrubber, Pencil or Smart.");
      if (opts.action && opts.action !== "Enable") __sfFail(`toolsSelect with action ${opts.action}`, "Only Enable is supported: it chooses the tool.");
      __sync("keys.press", { app: this.app, key: "cmd+" + k });
    });
  }
  editModeSet(o, second) {
    return __act(o, second, (opts) => {
      const keys = { shuffle: "1", slip: "2", spot: "3", grid: "4" };
      const k = keys[String(opts.mode || "").toLowerCase()];
      if (k === undefined) __sfFail(`editModeSet with mode ${JSON.stringify(opts.mode)}`, "Use Shuffle, Slip, Spot or Grid.");
      if (opts.action && opts.action !== "Enable") __sfFail(`editModeSet with action ${opts.action}`, "Only Enable is supported: it chooses the mode.");
      __sync("keys.press", { app: this.app, key: "opt+" + k });
    });
  }
  // Only isEmpty has a source: SoundFlow's staff test Edit > Trim Clip > To Selection, which Pro Tools enables only
  // when the selection holds audio. The other fields stop with advice rather than guess.
  selectionGetInfo(o, second) {
    const info = __act(o, second, () => {
      const hasAudio = __sync("menu.isEnabled", { app: this.app, path: ["Edit", "Trim Clip", "To Selection"] }) === true;
      return { isEmpty: !hasAudio };
    });
    for (const k of ["hasCrossFade", "hasEndFade", "hasStartFade", "hasFades", "hasFullClip", "hasPartialClip", "isClipMuted", "isPureEmptySpace"]) {
      Object.defineProperty(info, k, { enumerable: false, get() { __sfFail(`selectionGetInfo's ${k}`, "Only isEmpty is read so far, from Edit > Trim Clip > To Selection."); } });
    }
    return info;
  }
  // Runs doStartAction with the selection at its start, then doEndAction at its end, each a point or markLength
  // samples long (ending at the end, so it stays inside the selection), then puts the selection back.
  selectionDoStartAndEndOfSelection(o, second) {
    return __act(o, second, (opts) => {
      const mark = Math.max(0, Math.round(Number(opts.markLength) || 0));
      __ptCounter.withMode("Samples", () => {
        const saved = __ptCounter.samples();
        if (saved.start === null || saved.end === null) throw new Error("selectionDoStartAndEndOfSelection couldn't read the selection.");
        try {
          __ptCounter.at(saved.start, saved.start + mark);
          if (typeof opts.doStartAction === "function") opts.doStartAction();
          __ptCounter.at(Math.max(saved.start, saved.end - mark), saved.end);
          if (typeof opts.doEndAction === "function") opts.doEndAction();
        } finally { __ptCounter.restore(saved); }
      }, opts.skipCounter);
    });
  }
  selectionGet(o, second) { return __act(o, second, () => __ptCounter.selection()); }
  selectionSet(o, second) { return __act(o, second, (opts) => { __ptCounter.setSelection(opts); }); }
  // In samples: the counter goes to Samples for the read or write, then back, unless skipCounter says it's there.
  selectionGetInSamples(o, second) {
    return __act(o, second, (opts) => __ptCounter.withMode("Samples", () => {
      const s = __ptCounter.samples();
      return { selectionStart: s.start, selectionEnd: s.end, selectionLength: s.length };
    }, opts.skipCounter));
  }
  selectionSetInSamples(o, second) {
    return __act(o, second, (opts) => {
      const values = __ptCounter.wholeSamples(opts);
      __ptCounter.withMode("Samples", () => __ptCounter.setSelection(values), opts.skipCounter);
    });
  }
  // The clip loops, through the prelude's __ptCounter.clips (also behind proTools.forEachSelectedClip): in Samples,
  // the cursor goes to the selection's start (or the session start, for the track), then Control-Tab selects each
  // next clip until one starts past the end or the selection stops moving. The action gets { index, start, end }
  // in samples; each clip is selected again after it, and the saved selection at the end. One track at a time.
  // Not yet tried in Pro Tools: what Control-Tab selects next to fades and crossfades is for the first Mac run.
  _clipLoop(o, second, scope, name) {
    return __act(o, second, (opts) => {
      if (typeof opts.action !== "function") throw new Error(name + " needs an action.");
      let count = 0;
      __ptCounter.withMode("Samples", () => {
        const saved = __ptCounter.samples(), [from, end] = __ptCounter.scope(saved, scope);
        try {
          for (const clip of __ptCounter.clips(from, end, opts)) {
            try { opts.action(clip); } catch (e) { if (opts.onError !== "Continue") throw e; log.warn(name + ": " + e.message); }
            count += 1;
          }
        } finally { __ptCounter.restore(saved); }
      });
      return { clipCount: count };
    });
  }
  clipDoForEachSelectedClip(o, second) { return this._clipLoop(o, second, "selection", "clipDoForEachSelectedClip"); }
  clipDoForEachClipInTrack(o, second) { return this._clipLoop(o, second, "track", "clipDoForEachClipInTrack"); }
  clipDoForEachClip(o, second) {
    const scope = ((typeof o === "object" && o) || {}).scope || "InSelection";
    if (scope !== "InSelection" && scope !== "InTrack") throw new Error('clipDoForEachClip takes scope "InSelection" or "InTrack".');
    return this._clipLoop(o, second, scope === "InTrack" ? "track" : "selection", "clipDoForEachClip");
  }
  // AudioSuite: with a category, the AudioSuite menu; without one, Pro Tools Search (2022.4 and later).
  // The window's title is matched loosely as "Audio*Suite: <name>*"; check it on a real Mac with the probes.
  getAudioSuiteWindow(name) { return new SfAudioSuiteWindow(this.app, "Audio*Suite: " + String(name) + "*"); }
  get firstAudioSuiteWindow() { return new SfAudioSuiteWindow(this.app, "Audio*Suite: *"); }
  audioSuiteOpenPlugin(o, second) {
    return __act(o, second, (opts) => {
      const name = String(opts.name || "").trim();
      if (!name) throw new Error("audioSuiteOpenPlugin needs the plug-in's name.");
      if (opts.category) {
        __sync("menu.click", { app: this.app, path: ["AudioSuite", String(opts.category), name] });
      } else {
        try { __sync("menu.click", { app: this.app, path: ["Window", "Pro Tools Search"] }); }
        catch (e) { __sync("keys.press", { app: this.app, key: "ctrl+shift+s" }); }
        __sync("wait.time", { ms: 300 });
        __sync("keys.type", { app: this.app, text: name });
        __sync("wait.time", { ms: 400 });
        __sync("keys.press", { app: this.app, key: "return" });
      }
      const w = this.getAudioSuiteWindow(name);
      __sync("wait.window", { app: this.app, title: w.titlePattern, timeoutMs: opts.timeout || 5000 });
      return { window: w };
    });
  }
  waitForNoModals(o, second) {
    return __act(o, second, (opts) => { __sync("wait.noDialog", { app: this.app, timeoutMs: __ms(opts.timeout || undefined, 10000) }); });
  }
  trackSetMuteByName(o, second) { return __act(o, second, (opts) => this._setByName("Mute", opts)); }
  trackSetSoloByName(o, second) { return __act(o, second, (opts) => this._setByName("Solo", opts)); }
}

class SfFinder extends SfApp {
  get selectedPaths() {
    const out = __osa('set out to ""\ntell application "Finder" to set picked to (selection as alias list)\nrepeat with f in picked\nset out to out & (POSIX path of f) & linefeed\nend repeat\nreturn out');
    return out.split("\n").filter((x) => x);
  }
  get firstSelectedPath() { return this.selectedPaths[0]; }
}

const __apps = {};
// A helper SonicFlow doesn't have fails by name, instead of with "undefined is not a function".
const __named = (node) => new Proxy(node, {
  get(t, name, me) {
    if (typeof name !== "string" || name in t || name === "then" || name === "toJSON") return Reflect.get(t, name, me);
    __sfFail(`sf.ui.proTools.${name}`, "Use menuClick, a window lookup or a keyboard step instead.");
  },
});
const __app = (id) => __apps[id] || (__apps[id] = id === "com.avid.ProTools" ? __named(new SfProTools(id)) : id === "com.apple.finder" ? new SfFinder(id) : new SfApp(id));
const __proTools = __app("com.avid.ProTools");
for (const [name, advice] of Object.entries(__sfMissing)) {
  Object.defineProperty(__proTools, name, { get() { __sfFail(`sf.ui.proTools.${name}`, advice); } });
}

const __keyText = (k) => String(k).trim().toLowerCase()
  .replace(/numpad\s*enter/g, "enter").replace(/numpad\s*(\S+)/g, "num$1").replace(/\s*\+\s*/g, "+");

// Surfaces: a SoundFlow surface ID such as "user:abc:my-surface" names a SonicFlow surface by its last part.
// Surface state keys are surface.<id>.<name>, which labels show as {{surface.<id>.<name>}} and faders follow.
const __surfaceID = (path) => { const p = String(path || "").split(":"); return p[p.length - 1]; };
class SfSurfaceInstance {
  constructor(surface, key) { this.surface = surface; this.instanceKey = key; }
  get fullInstanceId() { return `${this.surface.surfaceId}:${this.instanceKey}`; }
  get isVisible() { return true; }
  _key(name) { return `surface.${this.surface.surfaceId}.${name}`; }
  get state() {
    const me = this;
    return new Proxy({}, { get(_, name) { if (typeof name !== "string") return undefined; const v = __getState(me._key(name)); return v === "" ? undefined : JSON.parse(v); } });
  }
  setState(obj) { for (const [k, v] of Object.entries(obj || {})) __setState(this._key(k), JSON.stringify(v === undefined ? null : v)); }
  setDefaultState(obj) { for (const [k, v] of Object.entries(obj || {})) if (__getState(this._key(k)) === "") this.setState({ [k]: v }); }
  setFormStateIn(name, value) { this.setState({ [name]: value }); }
  show(o, second) { return __act(o, second, (opts) => { __sync("deck.show", __clean({ deck: this.surface.surfaceId, device: __deviceName(opts.device) })); }); }
  open(o, second) { return this.show(o, second); }
  hide() { __sfFail("Hiding a surface", "Show another deck or surface with show() or showDeck instead."); }
  close() { this.hide(); }
}
class SfSurface {
  constructor(id) { this.surfaceId = id; this.defaultInstance = new SfSurfaceInstance(this, "default"); }
  // Every phone shows the same state, so there's one instance.
  getInstance() { return this.defaultInstance; }
  getAllLoadedInstances() { return [this.defaultInstance]; }
  setStateForAll(obj) { this.defaultInstance.setState(obj); }
  open(o, second) { return this.defaultInstance.show(o, second); }
}
const __deviceName = (d) => (d === undefined || d === null ? undefined : typeof d === "string" ? d : d.name || d.deviceName || undefined);
if (event.props.triggerSurface) event.surface = new SfSurface(String(event.props.triggerSurface)).defaultInstance;

const __camelKeys = (v) => Array.isArray(v) ? v.map(__camelKeys)
  : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k.replace(/_([a-z0-9])/g, (_, c) => c.toUpperCase()), __camelKeys(x)])) : v;
// Lists as SoundFlow gives them, read from Pro Tools each time.
class SfSdkList {
  constructor(read) { this._read = read; }
  invalidate() { return this; }
  get allItems() { return this._read(); }
  get first() { return this.allItems[0]; }
  get count() { return this.allItems.length; }
}
const __sdkSend = (command, body) => __sync("ptsl.send", { command, body: body || {} }) || {};
// Avid renames its enum names between versions (TT_Audio, AudioTrack, TType_Audio): scripts compare with "Audio".
const __sdkWord = (v, prefixes) => String(v === undefined || v === null ? "" : v).replace(prefixes, "");
const __sdkOn = (v) => v === true || v === 1 || /^(true|(TAState_)?set)/i.test(String(v));
const __sdkTracks = () => (__sdkSend("GetTrackList", {
  page_limit: 0, track_filter_list: [{ filter: "All", is_inverted: false }], is_filter_list_additive: false, pagination_request: { limit: 1000, offset: 0 },
}).track_list || []).map((t) => {
  const { track_attributes: attributes, ...rest } = t, out = __camelKeys(rest);
  out.type = __sdkWord(t.type, /^(TT|TType)_/).replace(/^(Audio|Video)Track$/, "$1");
  if (t.format !== undefined) out.format = "TF" + __sdkWord(t.format, /^(TF|TFormat)_/);
  // Pro Tools leaves out what's false, so scripts still get true or false for the usual ones.
  for (const k of ["isSelected", "isHidden", "isInactive", "isMuted", "isSoloed", "isRecordEnabled", "isInputMonitoringOn", "isFrozen", "isLocked", "isOpen"]) out[k] = false;
  // Each state twice: isSelected as true or false, and selectedState as Pro Tools says it, such as SetExplicitly.
  for (const [k, v] of Object.entries(__camelKeys(attributes || {}))) {
    out[k] = __sdkOn(v);
    if (/^is[A-Z]/.test(k) && typeof v === "string") out[k[2].toLowerCase() + k.slice(3) + "State"] = __sdkWord(v, /^(TAState|TAS)_/);
  }
  return out;
});
const __sdkMarkers = () => {
  const read = () => __sdkSend("GetMemoryLocations", { pagination_request: { limit: 1000, offset: 0 } }).memory_locations || [];
  let samples = null;
  // Pro Tools gives start times in the main counter's format, so samples means switching it for one more read.
  const inSamples = (number, key) => {
    if (!samples) {
      const old = __sdkSend("GetMainCounterFormat").current_setting;
      const switched = !/Samples$/.test(String(old));
      if (switched) __sdkSend("SetMainCounterFormat", { time_scale: "Samples" });
      try { samples = read(); } finally { if (switched) __sdkSend("SetMainCounterFormat", { time_scale: old }); }
    }
    const v = (samples.find((m) => m.number === number) || {})[key];
    if (!/^\d+$/.test(String(v))) throw new Error(`Pro Tools didn't give memory location ${number}'s time in samples.`);
    return Number(v);
  };
  return read().map((m) => {
    const out = __camelKeys(m);
    Object.defineProperty(out, "startTimeInSamples", { enumerable: false, get: () => inSamples(m.number, "start_time") });
    Object.defineProperty(out, "endTimeInSamples", { enumerable: false, get: () => inSamples(m.number, "end_time") });
    return out;
  });
};
const __sdkEnum = (v, prefix, usual) => (v === undefined ? usual : prefix + __sdkWord(v, new RegExp("^" + prefix)));
// SoundFlow's own names on sf.app.proTools, next to the SDK's commands. Kept in step with PTSL.soundFlowHelpers by SoundFlowScriptTests.
const __sdkHelpers = {
  invalidate: () => () => __sdkProTools,
  tracks: () => new SfSdkList(__sdkTracks),
  memoryLocations: () => new SfSdkList(__sdkMarkers),
  hasOpenSession: () => { try { return !!__sdkSend("GetSessionName").session_name; } catch (e) { return false; } },
  // Scripts use the answer as text, or as { path } in older ones, so it's both.
  getSessionPath: () => (o, second) => __act(o, second, () => {
    const p = __sdkSend("GetSessionPath").session_path, text = p && typeof p === "object" ? p.path : p;
    return { sessionPath: Object.assign(new String(text || ""), { path: text || "" }) };
  }),
  renameTrack: () => (o, second) => __act(o, second, (opts) => {
    __sdkSend("RenameTargetTrack", { current_name: String(opts.oldName), new_name: String(opts.newName) });
  }),
  setMainCounterFormat: () => (o, second) => __act(o, second, (opts) => {
    __sdkSend("SetMainCounterFormat", __clean({ time_scale: opts.value === undefined ? opts.timeScale : opts.value, location_type: opts.locationType }));
  }),
  clearSpecial: () => (o, second) => __act(o, second, (opts) => {
    const names = { AllAutomation: "All_Automation", PanAutomation: "Pan_Automation", PlugInAutomation: "PlugIn_Automation", ClipGain: "Clip_Gain", ClipEffects: "Clip_Effects" };
    const what = opts.automationData || opts.automationDataOption;
    __sdkSend("ClearSpecial", { automation_data_option: names[what] || what });
  }),
  importAudio: () => (o, second) => __act(o, second, (opts) => {
    const files = [].concat(opts.sourcePaths || []).map(String);
    if (!files.length) throw new Error("importAudio needs sourcePaths.");
    if (opts.location === "Spot") __sfFail("importAudio with location Spot", "Import to SessionStart or Selection, then move the clip.");
    __sync("ptsl.send", { command: "Import", timeoutMs: 600000, body: { import_type: "Audio", audio_data: __clean({
      file_list: files, audio_operations: __sdkWord(opts.audioFileHandling || "AddAudio", /^AOperations_/), destination_path: opts.destinationPath,
      audio_destination: __sdkEnum(opts.destination, "MD_", "MD_NewTrack"), audio_location: __sdkEnum(opts.location, "ML_", "ML_SessionStart"),
    }) } });
  }),
};
const __sdkProTools = new Proxy({}, {
  get(_, name) {
    if (typeof name !== "string" || name === "then" || name === "toJSON") return undefined;
    if (Object.prototype.hasOwnProperty.call(__sdkHelpers, name)) return __sdkHelpers[name]();
    return (o, second) => __act(o, second, (opts) => {
      const body = Object.assign({}, opts);
      delete body.onError; delete body.onCancel;
      const answer = __sync("ptsl.send", { command: name, body });
      return answer && typeof answer === "object" && !Array.isArray(answer) ? __camelKeys(answer) : { result: answer };
    });
  },
});
// macOS's own pickers. Only SonicFlow's fixed scripts run here, with the text quoted, so nothing in a script reaches AppleScript.
const __osa = (source) => {
  try { return String(__sync("system.appleScript", { source, timeoutMs: 600000 }) ?? ""); }
  catch (e) { if (/-128/.test(e.message)) throw 0; throw e; } // Cancel stops the script quietly
};
const __quoted = (s) => '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/[\r\n]+/g, " ") + '"';
const __pick = (what) => (o, second) => __act(o, second, (opts) => ({
  path: __osa(`activate\nreturn POSIX path of (choose ${what} with prompt ${__quoted(opts.prompt || opts.title || "Choose a " + what)})`).replace(/(.)\/$/, "$1"),
}));
const __readText = (path) => String(__sync("files.readText", { path: String(path) }) ?? "");
const sf = {
  ui: {
    get proTools() { return __proTools; },
    get logic() { return __app("com.apple.logic10"); },
    get abletonLive() { return __app("com.ableton.live"); },
    // Any installed iZotope RX: 10, 11 or 12 (see AppFamily).
    get izotope() { return __app("com.izotope.RX"); },
    get finder() { return __app("com.apple.finder"); },
    get frontmostApp() { return __app(__osa("id of application (path to frontmost application as text)")); },
    app: (id) => __app(Array.isArray(id) ? id[0] : id),
    useSfx: () => {},
  },
  keyboard: {
    press: (o, second) => __act(o, second, (opts) => {
      const times = Math.max(1, opts.repetitions || 1);
      const chords = String(opts.keys || "").split(",").map(__keyText).filter((k) => k);
      for (let i = 0; i < times; i++) for (const key of chords) __sync("keys.press", { key });
    }),
    type: (o, second) => __act(o, second, (opts) => { __sync("keys.type", { text: String(opts.text) }); }),
  },
  wait: (o, second) => __act(o, second, (opts) => { __sync("wait.time", { ms: opts.intervalMs === undefined ? 100 : opts.intervalMs }); }),
  waitFor: (o, second) => __act(o, second, (opts) => {
    const timeout = __ms(opts.timeout, 2000), every = opts.pollingInterval || 100, start = Date.now();
    while (!opts.callback()) {
      if (Date.now() - start > timeout) throw new Error(`Gave up waiting after ${timeout / 1000} seconds.`);
      __sync("wait.time", { ms: every });
    }
    return { waitedMs: Date.now() - start };
  }),
  // Memory locations as SoundFlow's fetch gives them, read from the Memory Locations window.
  proTools: {
    memoryLocationsFetch: (o, second) => __act(o, second, () => ({
      collection: { List: __ptMarkers.read().map((m) => ({ number: m.number, name: m.name, mainCounterValue: m.time })) },
    })),
  },
  surfaces: { get: (path) => new SfSurface(__surfaceID(path)) },
  devices: { mobile: { getByDeviceId: (id) => ({ name: String(id) }), getByName: (name) => ({ name: String(name) }) } },
  soundflow: {
    runCommand: (o, second) => __act(o, second, (opts) => {
      const p = { command: String(opts.commandId) };
      if (opts.props) p.inputs = opts.props;
      __sync("flow.runCommand", p);
    }),
  },
  interaction: {
    displayDialog: (o, second) => __act(o, second, (opts) => {
      const question = opts.prompt || opts.title || "";
      // Older scripts read the answer as Button and Text.
      const answer = (button, text) => ({ button, text: text || "", Button: button, Text: text || "", gaveUp: false });
      try {
        if (opts.defaultAnswer !== undefined) {
          const text = __sync("input.prompt", { prompt: question, default: String(opts.defaultAnswer), saveAs: "answer" });
          const go = (opts.buttons || []).filter((b) => b !== opts.cancelButton && b !== "Cancel");
          return answer(opts.defaultButton || go[go.length - 1] || "OK", text === null || text === undefined ? "" : String(text));
        }
        const buttons = (opts.buttons || []).filter((b) => b !== opts.cancelButton);
        if (buttons.length > 1) return answer(__sync("input.choose", { prompt: question, options: buttons, saveAs: "choice" }));
        __sync("input.confirm", { prompt: question });
        return answer(buttons[0] || "OK");
      } catch (e) {
        // Cancel stops the script, unless it asked to go on and look at the answer itself.
        if (opts.onCancel !== "Continue" || !/^You cancelled/.test(e.message)) throw e;
        return Object.assign(answer(opts.cancelButton || "Cancel"), { userCancelled: true });
      }
    }),
    notify: (o, second) => __act(o, second, (opts) => {
      const p = { message: [opts.subTitle, opts.message].filter((x) => x).join(" ") || opts.title || "" };
      if (opts.title && p.message !== opts.title) p.title = opts.title;
      __sync("system.notify", p);
    }),
    popupSearch: (o, second) => __act(o, second, (opts) => {
      const items = opts.items || [];
      const name = __sync("input.choose", { prompt: opts.title || "Choose", options: items.map((i) => i.name), saveAs: "choice" });
      return { item: items.find((i) => i.name === name) };
    }),
    selectFile: __pick("file"),
    selectFolder: __pick("folder"),
    // One choice asks like any other question; several need macOS's own list.
    selectFromList: (o, second) => __act(o, second, (opts) => {
      const items = (opts.items || []).map(String), prompt = opts.prompt || opts.title || "Choose";
      if (!items.length) throw new Error("selectFromList needs items.");
      if (!opts.allowMultipleSelections) return { list: [__sync("input.choose", { prompt, options: items, saveAs: "choice" })] };
      const out = __osa(`activate\nset picked to choose from list {${items.map(__quoted).join(", ")}} with prompt ${__quoted(prompt)} with multiple selections allowed\n`
        + 'if picked is false then error number -128\nset text item delimiters to linefeed\nreturn picked as text');
      return { list: out.split("\n").filter((x) => x) };
    }),
    popupText: (o, second) => __act(o, second, (opts) => ({ text: String(__sync("input.prompt", { prompt: opts.title || "", saveAs: "answer" }) ?? "") })),
  },
  system: {
    newGuid: () => ({ guid: "xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx".replace(/x/g, () => Math.floor(Math.random() * 16).toString(16)) }),
    exec: (o, second) => __act(o, second, (opts) => ({ result: String(__sync("system.shell", { command: opts.commandLine }) ?? "").replace(/\n$/, ""), standardError: "", exitCode: 0 })),
    execAppleScript: (o, second) => __act(o, second, (opts) => ({ result: __sync("system.appleScript", opts.path ? { file: opts.path } : { source: opts.script }), standardError: "" })),
  },
  clipboard: {
    getText: (o, second) => __act(o, second, () => ({ text: String(__sync("system.clipboardGet", {}) ?? "") })),
    setText: (o, second) => __act(o, second, (opts) => { __sync("system.clipboardSet", { text: String(opts.text) }); }),
  },
  file: {
    exists: (o, second) => __act(o, second, (opts) => ({ exists: __sync("files.exists", { path: opts.path }) === true })),
    directoryExists: (o, second) => __act(o, second, (opts) => ({ exists: __sync("files.exists", { path: opts.path }) === true })),
    directoryGetFiles: (o, second) => __act(o, second, (opts) => {
      const p = { path: opts.path };
      if (opts.searchPattern) p.pattern = opts.searchPattern;
      if (opts.isRecursive) p.recursive = true;
      return { paths: __sync("files.list", p) || [] };
    }),
    directoryCreate: (o, second) => __act(o, second, (opts) => { __sync("files.createFolder", { path: String(opts.path) }); }),
    readText: (o, second) => __act(o, second, (opts) => ({ text: __readText(opts.path) })),
    readJson: (o, second) => __act(o, second, (opts) => {
      const text = __readText(opts.path);
      try { return { json: JSON.parse(text) }; } catch (e) { throw new Error(`${opts.path} isn't valid JSON: ${e.message}`); }
    }),
    writeText: (o, second) => __act(o, second, (opts) => { __sync("files.writeText", { path: String(opts.path), text: String(opts.text) }); }),
    writeJson: (o, second) => __act(o, second, (opts) => {
      __sync("files.writeText", { path: String(opts.path), text: JSON.stringify(opts.json === undefined ? null : opts.json, null, 2) });
    }),
    copy: (o, second) => __act(o, second, (opts) => { __sync("files.copy", { path: String(opts.sourcePath), to: String(opts.destinationPath) }); }),
    move: (o, second) => __act(o, second, (opts) => { __sync("files.move", { path: String(opts.sourcePath), to: String(opts.destinationPath) }); }),
    // To the Trash, so a wrong path can be put back.
    delete: (o, second) => __act(o, second, (opts) => { __sync("files.trash", { path: String(opts.path) }); }),
    open: (o, second) => __act(o, second, (opts) => { __sync("system.openURL", { url: opts.path }); }),
    // The file itself, to paste in Finder or an audio app, not its path as text.
    copyToClipboard: (o, second) => __act(o, second, (opts) => {
      const path = String(opts.path);
      if (__sync("files.exists", { path }) !== true) throw new Error(`${path} doesn't exist.`);
      const full = path.startsWith("~/") ? `((POSIX path of (path to home folder)) & ${__quoted(path.slice(2))})` : __quoted(path);
      __osa(`set the clipboard to (POSIX file ${full})`);
    }),
  },
  mouse: {
    getPosition: (o, second) => __act(o, second, () => ({ position: __sync("mouse.position", {}) })),
    // With isOption and the like, the keys stay down until the button is up, as Pro Tools needs to copy instead of move.
    simulateDrag: (o, second) => __act(o, second, (opts) => {
      const a = opts.startPosition, b = opts.endPosition;
      if (!a || !b) throw new Error("simulateDrag needs a startPosition and an endPosition.");
      __sync("mouse.drag", Object.assign({ fromX: a.x, fromY: a.y, toX: b.x, toY: b.y }, __held(opts)));
    }),
    setPosition: (o, second) => __act(o, second, (opts) => { __sync("mouse.move", { x: opts.position.x, y: opts.position.y }); }),
    click: (o, second) => __act(o, second, (opts) => {
      const p = { x: opts.position.x, y: opts.position.y };
      if (opts.clickCount) p.count = opts.clickCount;
      __sync("mouse.click", p);
    }),
  },
  engine: { checkForCancellation: () => { if (typeof __stopped === "function" && __stopped()) throw new Error("The script stopped."); }, runInBackground: (fn) => fn() },
  // Avid's Pro Tools Scripting SDK: sf.app.proTools.selectTracksByName({ trackNames: [...] }) and any other command.
  app: {
    get proTools() { return __sdkProTools; },
    launch: (o, second) => __act(o, second, (opts) => { __sync("system.openURL", { url: String(opts.path) }); }),
  },
  get midi() { __sfFail("sf.midi", "Use SonicFlow's midi.note and midi.cc."); },
};

const alert = (message) => { try { __sync("input.confirm", { prompt: String(message) }); } catch (e) {} };
const globalState = new Proxy({}, {
  get: (_, key) => { if (typeof key !== "string") return undefined; const v = __getState("script.global." + key); return v === "" ? undefined : JSON.parse(v); },
  set: (_, key, value) => { __setState("script.global." + String(key), JSON.stringify(value === undefined ? null : value)); return true; },
});
"""#
}
