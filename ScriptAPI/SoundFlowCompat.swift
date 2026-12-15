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
    if (opts.onError === "Continue") return { success: false, error: e.message, userCancelled: false };
    if (typeof second === "string") throw new Error(second);
    throw e;
  }
};
const __pattern = (kind, s) => ({ is: s, startsWith: s + "*", endsWith: "*" + s, contains: "*" + s + "*" })[kind];
const __wild = (p, s) => new RegExp("^" + p.split("*").map((x) => x.replace(/[.+?^${}()|[\]\\]/g, "\\$&")).join(".*") + "$", "i").test(s || "");
// SoundFlow's click options as a real mouse click: held keys, and a point measured from the top-left corner.
const __mouse = (opts) => {
  const p = { mouse: true };
  const held = [opts.isShift && "shift", opts.isCommand && "cmd", opts.isOption && "opt", opts.isControl && "ctrl"].filter((x) => x);
  if (held.length) p.modifiers = held.join("+");
  const r = opts.relativePosition;
  if (r && (opts.anchor === undefined || opts.anchor === "TopLeft")) { p.offsetX = r.x; p.offsetY = r.y; }
  else if (r || opts.anchor) __sfFail("mouseClickElement with anchor " + opts.anchor, "Use anchor TopLeft, or no anchor for the centre.");
  return p;
};
const __roles = { buttons: "button", checkBoxes: "checkBox", comboBoxes: "comboBox", popupButtons: "popUpButton", radioButtons: "radioButton",
  sliders: "slider", faders: "slider", textFields: "textField", textAreas: "textArea", menuItems: "menuItem", groups: "group",
  tables: "table", scrollAreas: "scrollArea", scrollBars: "scrollBar", tabGroups: "tabGroup", splitGroups: "splitGroup",
  radioGroups: "radioGroup", sheets: "sheet", children: null };

class SfQuery {
  constructor(collection, field) { this.collection = collection; this.field = field; }
  _f(kind, s) { return this.collection._filter(this.field, __pattern(kind, String(s))); }
  is(s) { return this._f("is", s); }
  startsWith(s) { return this._f("startsWith", s); }
  endsWith(s) { return this._f("endsWith", s); }
  contains(s) { return this._f("contains", s); }
  matches() { __sfFail("Regular-expression filters (matches)", "Use is, startsWith, endsWith or contains."); }
  get isNull() { __sfFail("isNull filters"); }
  get isNullOrEmpty() { __sfFail("isNullOrEmpty filters"); }
}

class SfCollection {
  constructor(owner, role, label, windows, value) { this.owner = owner; this.role = role; this.label = label; this.windows = windows; this.value = value; }
  _filter(field, pattern) {
    if (field === "role") return new SfCollection(this.owner, pattern.replace(/^AX/, ""), this.label, this.windows, this.value);
    // A value filter goes in the target's value, so it combines with one title filter.
    if (field === "value") {
      if (this.windows) __sfFail("whoseValue on windows", "Filter windows by title.");
      if (this.value !== undefined) __sfFail("Two value filters on one collection");
      return new SfCollection(this.owner, this.role, this.label, this.windows, pattern);
    }
    if (this.label !== undefined) __sfFail("Two text filters on one collection", "Use one whoseTitle or whoseDescription filter.");
    return new SfCollection(this.owner, this.role, pattern, this.windows, this.value);
  }
  get whoseTitle() { return new SfQuery(this, "title"); }
  get whoseDescription() { return new SfQuery(this, "description"); }
  get whoseLabel() { return new SfQuery(this, "label"); }
  get whoseRole() { return new SfQuery(this, "role"); }
  get whoseFullRole() { return new SfQuery(this, "role"); }
  get whoseValue() { return new SfQuery(this, "value"); }
  get first() {
    if (this.windows) return new SfWindow(this.owner.app, this.label);
    const t = {};
    if (this.role) t.role = this.role;
    if (this.label !== undefined) t.label = this.label;
    if (this.value !== undefined) t.value = this.value;
    if (this.owner.windowTitle !== undefined) t.window = this.owner.windowTitle;
    // Children of an element are searched inside it, not across the whole window.
    if (this.owner instanceof SfElement) {
      const o = this.owner.target, inside = o.label !== undefined ? o.label : o.within;
      // Searching the whole window instead could press the right button on the wrong track, so refuse.
      if (inside === undefined) __sfFail("Looking inside a control found without a title", 'Find it by title first, such as groups.whoseTitle.is("Vocal - Audio Track ").first.');
      if (o.index) __sfFail("Looking inside the second or later item of allItems", "Find that control by its own title instead.");
      t.within = inside;
    }
    return new SfElement(this.owner.app, t);
  }
  getByTitle(title) { return this.whoseTitle.is(title).first; }
  get exists() { return this.first.exists; }
  get allItems() {
    if (!this.windows) {
      const base = this.first.target;
      const found = __sync("ui.list", { app: this.owner.app, target: base }) || [];
      return found.map((info, i) => new SfElement(this.owner.app, Object.assign({}, base, { index: i }), info));
    }
    const titles = __sync("window.list", { app: this.owner.app }) || [];
    return titles.filter((t) => this.label === undefined || __wild(this.label, t)).map((t) => new SfWindow(this.owner.app, t));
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
  Object.defineProperty(SfNode.prototype, name, { get() { return new SfCollection(this, role); } });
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
      const p = this._p(opts.timeout ? { timeoutMs: opts.timeout } : {});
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
      if (opts.menuSelector) __sfFail("popupMenuSelect with menuSelector", "Pass a menuPath.");
      const path = (opts.menuPath || []).map(String);
      if (!path.length) throw new Error("popupMenuSelect needs a menuPath.");
      // A right-click menu: open it on this control and choose the item.
      if (opts.isRightClick) return void __sync("ui.rightClick", this._p({ item: path }));
      __sync("ui.setValue", this._p({ value: path.length === 1 ? path[0] : path }));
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
  get title() { const t = this.info ? (this.info.title || this.info.label) : this.target.label; return { value: t, invalidate() { return this; } }; }
  get isCheckBoxChecked() { const v = __sync("ui.getValue", this._p()); return v === true || v === 1 || v === "1"; }
  get isEnabled() { __sfFail("isEnabled on controls"); }
}

class SfWindow extends SfNode {
  constructor(app, title) { super(app, title); this.titlePattern = title; }
  _titles() { return __sync("window.list", { app: this.app }) || []; }
  get exists() { return this.titlePattern === undefined ? this._titles().length > 0 : this._titles().some((t) => __wild(this.titlePattern, t)); }
  get title() { const t = this.titlePattern; return { value: t, invalidate() { return this; } }; }
  elementWaitFor(o, second) {
    return __act(o, second, (opts) => {
      const timeout = opts.timeout || 5000;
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

class SfAudioSuiteWindow extends SfWindow {
  // Render, then wait for the progress window to close before the script goes on.
  audioSuiteRender(o, second) {
    return __act(o, second, (opts) => {
      __sync("ui.click", { app: this.app, target: { role: "button", label: "Render", window: this.titlePattern } });
      if (opts.waitForRenderEnd === false) return;
      __sync("wait.time", { ms: 300 });
      __sync("wait.noDialog", { app: this.app, timeoutMs: opts.timeout || 60000 });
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
      const timeout = opts.timeout || 5000;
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
  get mainWindow() { return new SfWindow(this.app, undefined); }
  get focusedWindow() { return this.mainWindow; }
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
  constructor(app, name) { super(app, { role: "group", label: __ptHeader(name), window: __ptEdit }); this.name = String(name); }
  get normalizedTrackName() { return this.name; }
  _part(t) { return new SfElement(this.app, Object.assign({ window: __ptEdit, within: this.target.label }, t)); }
  get titleButton() { return this._part({ role: "popUpButton" }); }
  get muteButton() { return this._part({ role: "button", label: "Mute" }); }
  get soloButton() { return this._part({ role: "button", label: "Solo" }); }
  get isMuted() { return __ptOn(__sync("ui.getValue", this.muteButton._p())); }
  get isSoloed() { return __ptOn(__sync("ui.getValue", this.soloButton._p())); }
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
        __sync("ui.popUpFind", selector._p({ name: path[path.length - 1], replace: true }));
      }
    });
  }
  // Opens or closes the plug-in window: a click on the assignment button, unless it's already as asked.
  trackInsertToggleShow(o, second) {
    return __act(o, second, (opts) => {
      const b = this._part({ role: "button", label: `Insert Assignment ${this._slot(opts.insertNumber, "trackInsertToggleShow's insertNumber")}` });
      const want = opts.targetValue || "Toggle";
      if (want !== "Toggle" && /open/.test(b.value.value) === (want === "Enable")) return;
      __sync("ui.click", b._p());
      if (opts.waitForInsertWindow && want !== "Disable") __sync("wait.time", { ms: 300 });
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

class SfProTools extends SfApp {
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
    const t = new SfTrack(this.app, (o || {}).name);
    return { track: t.exists ? t : null };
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
    for (const n of (opts.trackNames || opts.names || []).map(String)) {
      const t = new SfTrack(this.app, n), on = button === "Mute" ? t.isMuted : t.isSoloed;
      if (want === "Toggle" || (want === "Enable") !== on) __sync("ui.click", t._part({ role: "button", label: button })._p());
    }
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
  get selectedTracks() {
    const names = this.selectedTrackNames;
    const headers = names.map((n) => new SfTrack(this.app, n));
    return { names, count: names.length, trackHeaders: headers, firstTrack: headers[0] || null };
  }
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
    return __act(o, second, (opts) => { __sync("wait.noDialog", { app: this.app, timeoutMs: opts.timeout || 10000 }); });
  }
  trackSetMuteByName(o, second) { return __act(o, second, (opts) => this._setByName("Mute", opts)); }
  trackSetSoloByName(o, second) { return __act(o, second, (opts) => this._setByName("Solo", opts)); }
}

const __apps = {};
const __app = (id) => __apps[id] || (__apps[id] = id === "com.avid.ProTools" ? new SfProTools(id) : new SfApp(id));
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
// Kept in step with PTSL.soundFlowHelpers by SoundFlowScriptTests.
const __sdkHelpers = {
  invalidate: null,
  tracks: "Use proTools.tracks(), which reads them through the scripting interface.",
  memoryLocations: "Use sf.app.proTools.getMemoryLocations(), which returns memoryLocations.",
  renameTrack: "Use sf.app.proTools.renameTargetTrack({ currentName, newName }).",
  importAudio: "Use sf.app.proTools.import({ ... }) with the SDK's Import body, or a menu step.",
};
const __sdkProTools = new Proxy({}, {
  get(_, name) {
    if (typeof name !== "string" || name === "then" || name === "toJSON") return undefined;
    if (Object.prototype.hasOwnProperty.call(__sdkHelpers, name)) {
      if (__sdkHelpers[name] === null) return () => __sdkProTools;
      __sfFail("sf.app.proTools." + name, __sdkHelpers[name]);
    }
    return (o, second) => __act(o, second, (opts) => {
      const body = Object.assign({}, opts);
      delete body.onError; delete body.onCancel;
      const answer = __sync("ptsl.send", { command: name, body });
      return answer && typeof answer === "object" && !Array.isArray(answer) ? __camelKeys(answer) : { result: answer };
    });
  },
});
const sf = {
  ui: {
    get proTools() { return __proTools; },
    get logic() { return __app("com.apple.logic10"); },
    get abletonLive() { return __app("com.ableton.live"); },
    // Any installed iZotope RX: 10, 11 or 12 (see AppFamily).
    get izotope() { return __app("com.izotope.RX"); },
    get finder() { return __app("com.apple.finder"); },
    get frontmostApp() { __sfFail("sf.ui.frontmostApp", 'Name the app with sf.ui.app("bundle id").'); },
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
    const timeout = opts.timeout === undefined ? 2000 : opts.timeout, every = opts.pollingInterval || 100, start = Date.now();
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
      if (opts.defaultAnswer !== undefined) {
        const text = __sync("input.prompt", { prompt: question, default: String(opts.defaultAnswer), saveAs: "answer" });
        return { button: (opts.buttons && opts.defaultButton) || "OK", text: text === null || text === undefined ? "" : String(text), gaveUp: false };
      }
      const buttons = (opts.buttons || []).filter((b) => b !== opts.cancelButton);
      if (buttons.length > 1) return { button: __sync("input.choose", { prompt: question, options: buttons, saveAs: "choice" }), text: "", gaveUp: false };
      __sync("input.confirm", { prompt: question });
      return { button: buttons[0] || "OK", text: "", gaveUp: false };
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
    popupText: (o, second) => __act(o, second, (opts) => ({ text: String(__sync("input.prompt", { prompt: opts.title || "", saveAs: "answer" }) ?? "") })),
  },
  system: {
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
      if (opts.isRecursive) __sfFail("directoryGetFiles with isRecursive");
      const p = { path: opts.path };
      if (opts.searchPattern) p.pattern = opts.searchPattern;
      return { paths: __sync("files.list", p) || [] };
    }),
    open: (o, second) => __act(o, second, (opts) => { __sync("system.openURL", { url: opts.path }); }),
  },
  mouse: {
    setPosition: (o, second) => __act(o, second, (opts) => { __sync("mouse.move", { x: opts.position.x, y: opts.position.y }); }),
    click: (o, second) => __act(o, second, (opts) => {
      const p = { x: opts.position.x, y: opts.position.y };
      if (opts.clickCount) p.count = opts.clickCount;
      __sync("mouse.click", p);
    }),
  },
  engine: { checkForCancellation: () => {}, runInBackground: (fn) => fn() },
  // Avid's Pro Tools Scripting SDK: sf.app.proTools.selectTracksByName({ trackNames: [...] }) and any other command.
  app: { get proTools() { return __sdkProTools; } },
  get midi() { __sfFail("sf.midi", "Use SonicFlow's midi.note and midi.cc."); },
};

const alert = (message) => { try { __sync("input.confirm", { prompt: String(message) }); } catch (e) {} };
const globalState = new Proxy({}, {
  get: (_, key) => { if (typeof key !== "string") return undefined; const v = __getState("script.global." + key); return v === "" ? undefined : JSON.parse(v); },
  set: (_, key, value) => { __setState("script.global." + String(key), JSON.stringify(value === undefined ? null : value)); return true; },
});
"""#
}
