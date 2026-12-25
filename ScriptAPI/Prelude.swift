import Foundation

/// The JavaScript side of the script API. Every call becomes one engine step, so scripts get the same
/// waits, retries, timeouts and run log as macros. Type definitions: ScriptAPI/types/automation.d.ts.
public enum ScriptPrelude {
    public static let source = #"""
"use strict";
// The script's own line that made a call, so the editor can mark it passed or failed. The script is
// named command.js, and __base is the line its wrapper starts on; 0 when the stack doesn't say.
let __base = null;
const __frameLine = (stack) => { const m = /command\.js:(\d+):\d+/.exec(String(stack || "")); return m ? Number(m[1]) : null; };
const __line = () => {
  if (__base === null) return 0;
  const l = __frameLine(new Error().stack);
  return l === null || l <= __base ? 0 : l - __base;
};
const __call = (action, params) =>
  __native(action, JSON.stringify(params || {}), __line()).then((r) => (r === "" || r === undefined ? undefined : JSON.parse(r)));
// Runs one step and waits for it. Used by confirm() and by the SoundFlow layer, whose calls return values directly.
const __sync = (action, params) => {
  const r = JSON.parse(__nativeSync(action, JSON.stringify(params || {}), __line()));
  if (!r.ok) throw new Error(r.error);
  return r.value;
};
const __clean = (o) => { const out = {}; for (const k in o) if (o[k] !== undefined) out[k] = o[k]; return out; };

class Element {
  constructor(app, target) { this.app = app; this.target = __clean(target); }
  get description() { return `${this.target.label || this.target.identifier || "control"} (${this.target.role || "any"})`; }
  _p(extra) { return __clean(Object.assign({ app: this.app, target: this.target }, extra || {})); }
  click(o) { return __call("ui.click", this._p(o)); }
  doubleClick(o) { return __call("ui.doubleClick", this._p(o)); }
  rightClick(o) { return __call("ui.rightClick", this._p(o)); }
  set(value, o) { return __call("ui.setValue", this._p(Object.assign({ value }, o))); }
  select(value, o) { return __call("ui.select", this._p(Object.assign({ value }, o))); }
  find(name, o) { return __call("ui.popUpFind", this._p(Object.assign({ name }, o))); }
  get(o) { return __call("ui.getValue", this._p(o)); }
  scrollTo(o) { return __call("ui.scrollTo", this._p(o)); }
  exists() { return __call("ui.exists", this._p()); }
  // A table's { columns, rows: [{ cells, selected, values }] }.
  read(o) { return __call("ui.table", this._p(o)); }
  wait(o) { return __call("wait.element", this._p(o)).then(() => this); }
  waitGone(o) { return __call("wait.elementGone", this._p(o)); }
}

class Container {
  constructor(app, window) { this.app = app; this.windowTitle = window; }
  element(target) { return new Element(this.app, Object.assign({ window: this.windowTitle }, target)); }
  button(label) { return this.element({ role: "button", label }); }
  popUp(label) { return this.element({ role: "popUpButton", label }); }
  checkBox(label) { return this.element({ role: "checkBox", label }); }
  radio(label) { return this.element({ role: "radioButton", label }); }
  textField(label) { return this.element({ role: "textField", label }); }
  slider(label) { return this.element({ role: "slider", label }); }
  text(label) { return this.element({ role: "staticText", label }); }
  tab(label) { return this.element({ role: "radioButton", label }); }
  table(label) { return this.element({ role: "table", label }); }
}

class Window extends Container {
  constructor(app, title) { super(app, title); this.title = title; }
  wait(o) { return __call("wait.window", __clean(Object.assign({ app: this.app, title: this.title }, o || {}))).then(() => this); }
  focus() { return __call("window.focus", { app: this.app, title: this.title }); }
  close() { return __call("window.close", { app: this.app, title: this.title }); }
  move(x, y) { return __call("window.move", { app: this.app, title: this.title, x, y }); }
  resize(width, height) { return __call("window.resize", { app: this.app, title: this.title, width, height }); }
}

class Menu {
  constructor(app, path) { this.app = app; this.path = path; }
  click(o) { return __call("menu.click", __clean(Object.assign({ app: this.app, path: this.path }, o || {}))); }
  isEnabled() { return __call("menu.isEnabled", { app: this.app, path: this.path }); }
  isChecked() { return __call("menu.isChecked", { app: this.app, path: this.path }); }
}

class App extends Container {
  constructor(bundleID) { super(bundleID, undefined); this.bundleID = bundleID; }
  activate() { return __call("app.activate", { app: this.app }); }
  launch(o) { return __call("app.launch", __clean(Object.assign({ app: this.app }, o || {}))); }
  quit() { return __call("app.quit", { app: this.app }); }
  isRunning() { return __call("app.isRunning", { app: this.app }); }
  menu(...path) { return new Menu(this.app, path); }
  window(title) { return new Window(this.app, title); }
  windows() { return __call("window.list", { app: this.app }); }
  press(key) { return __call("keys.press", { app: this.app, key }); }
  type(text) { return __call("keys.type", { app: this.app, text }); }
}

const app = (bundleID) => new App(bundleID);
const keys = {
  press: (key) => __call("keys.press", { key }),
  type: (text) => __call("keys.type", { text }),
  hold: (key) => __call("keys.hold", { key }),
  release: (key) => __call("keys.release", { key }),
};
const mouse = {
  click: (x, y, o) => __call("mouse.click", __clean(Object.assign({ x, y }, o || {}))),
  move: (x, y, o) => __call("mouse.move", __clean(Object.assign({ x, y }, o || {}))),
  drag: (fromX, fromY, toX, toY, o) => __call("mouse.drag", __clean(Object.assign({ fromX, fromY, toX, toY }, o || {}))),
  scroll: (dx, dy) => __call("mouse.scroll", { dx, dy }),
};
const files = {
  exists: (path) => __call("files.exists", { path }),
  list: (path, pattern, o) => __call("files.list", __clean({ path, pattern, recursive: (o || {}).recursive })),
  createFolder: (path) => __call("files.createFolder", { path }),
  readText: (path) => __call("files.readText", { path }),
  writeText: (path, text, o) => __call("files.writeText", __clean({ path, text: String(text), append: (o || {}).append })),
  trash: (path) => __call("files.trash", { path }),
  move: (path, to) => __call("files.move", { path, to }),
  copy: (path, to) => __call("files.copy", { path, to }),
  rename: (path, to) => __call("files.rename", { path, to }),
  zip: (path, to) => __call("files.zip", __clean({ path, to })),
  reveal: (path) => __call("files.reveal", { path }),
};
const clipboard = { get: () => __call("system.clipboardGet", {}), set: (text) => __call("system.clipboardSet", { text }) };
const midi = {
  note: (note, o) => __call("midi.sendNote", __clean(Object.assign({ note }, o || {}))),
  cc: (cc, value, o) => __call("midi.sendCC", __clean(Object.assign({ cc, value }, o || {}))),
};
const osc = { send: (host, port, address, ...args) => __call("osc.send", { host, port, address, args }) };
const shell = (command, o) => __call("system.shell", __clean(Object.assign({ command }, o || {})));
const appleScript = (source) => __call("system.appleScript", { source });
const notify = (message, title) => __call("system.notify", __clean({ message, title }));
const openURL = (url) => __call("system.openURL", { url });
const showDeck = (deck, device) => __call("deck.show", __clean({ deck, device }));
const wait = (ms) => __call("wait.time", { ms });
const prompt = (question, defaultValue) => __call("input.prompt", __clean({ prompt: question, default: defaultValue, saveAs: "answer" }));
const choose = (question, options, o) => __call("input.choose", __clean(Object.assign({ prompt: question, options, saveAs: "choice" }, o || {})));
// Returns true or false right away, so it works with or without await, as in SoundFlow scripts.
const confirm = (question) => { try { __sync("input.confirm", { prompt: String(question) }); return true; } catch (e) { return false; } };
const run = (command, inputs) => __call("flow.runCommand", __clean({ command, inputs }));
const action = (name, params) => __call(name, params);
const log = Object.assign((...m) => __log("info", m.map(String).join(" "), __line()),
  { info: (m) => __log("info", String(m), __line()), warn: (m) => __log("warn", String(m), __line()), error: (m) => __log("error", String(m), __line()) });
const state = { set: (key, value) => __call("state.set", { key: String(key), value: value === undefined ? true : value }) };
const vars = { get: (k) => { const v = __getVar(String(k)); return v === "" ? undefined : JSON.parse(v); }, set: (k, v) => __setVar(String(k), JSON.stringify(v === undefined ? null : v)) };

// Pro Tools' Edit window counters, for proTools here and for SoundFlow scripts' selection and counter calls.
// View > Main Counter switches the mode; the fields are in the Edit window. "Main Counter" and "Edit Selection
// Length" are from SoundFlow scripts; Start and End are from SoundFlow's API. Not yet tried in Pro Tools.
const __counterModes = ["Bars|Beats", "Min:Secs", "Timecode", "Feet+Frames", "Samples"];
const __counterMode = (v) => {
  const s = String(v || "").toLowerCase().replace(/[^a-z]/g, "");
  const m = __counterModes.find((c) => c.toLowerCase().replace(/[^a-z]/g, "") === s);
  if (!m) throw new Error(`The main counter has no mode "${v}". Use ${__counterModes.join(", ")}.`);
  return m;
};
const __samples = (v) => { if (v === null || v === undefined) return null; const d = String(v).replace(/[^0-9-]/g, ""); return d === "" ? null : Number(d); };
// Written in this order: Pro Tools keeps the start when the end or the length changes.
const __selectionFields = [["selectionStart", "Edit Selection Start"], ["selectionEnd", "Edit Selection End"],
                           ["selectionLength", "Edit Selection Length"], ["mainCounter", "Main Counter"]];
const __ptCounter = {
  app: "com.avid.ProTools",
  field(name) { return { role: "textField", label: name, window: "Edit: *" }; },
  read(name) { const v = __sync("ui.getValue", { app: this.app, target: this.field(name) }); return v === null || v === undefined ? null : String(v); },
  write(name, value) {
    __sync("ui.click", { app: this.app, target: this.field(name) });
    __sync("keys.type", { app: this.app, text: String(value).trim() });
    __sync("keys.press", { app: this.app, key: "return" });
  },
  mode() {
    for (const m of __counterModes) if (__sync("menu.isChecked", { app: this.app, path: ["View", "Main Counter", m] }) === true) return m;
    return null;
  },
  setMode(m) { __sync("menu.click", { app: this.app, path: ["View", "Main Counter", m] }); },
  // Runs fn with the counter in a mode and puts the old mode back, even if fn throws. skip: it's there already.
  withMode(mode, fn, skip) {
    const want = __counterMode(mode), old = skip ? want : this.mode();
    if (old !== want) this.setMode(want);
    try { return fn(); } finally { if (old && old !== want) this.setMode(old); }
  },
  selection() {
    return { selectionStart: this.read("Edit Selection Start"), selectionEnd: this.read("Edit Selection End"),
             selectionLength: this.read("Edit Selection Length"), mainCounter: this.read("Main Counter") };
  },
  setSelection(values) {
    for (const [key, field] of __selectionFields) if (values[key] !== undefined && values[key] !== null && values[key] !== "") this.write(field, values[key]);
  },
  wholeSamples(values) {
    const out = {};
    for (const [key] of __selectionFields) if (values[key] !== undefined && values[key] !== null) {
      const n = Number(values[key]);
      if (!Number.isInteger(n) || n < 0) throw new Error(`${key} should be a whole number of samples, not ${values[key]}.`);
      out[key] = String(n);
    }
    return out;
  },
  samples() { const s = this.selection(); return { start: __samples(s.selectionStart), end: __samples(s.selectionEnd), length: __samples(s.selectionLength) }; },
  // One step of a clip loop: Control-Tab selects the next clip. Null once a clip starts past `end` or nothing moved.
  nextClip(end, last) {
    __sync("keys.press", { app: this.app, key: "ctrl+tab" });
    __sync("wait.time", { ms: 60 });
    const s = this.samples();
    return s.start === null || s.end === null || s.start >= end || s.start <= last ? null : s;
  },
  at(start, end) { this.setSelection({ selectionStart: String(start), selectionEnd: String(end) }); },
  // The clips from `from` to `end` (in samples, on the selected track), one at a time: the cursor goes to `from`, then
  // Control-Tab selects each next clip until one starts at or past `end`, or the selection stops moving. Each clip
  // is selected again before the next step, so whatever runs on it may change the selection. Counter in Samples.
  *clips(from, end, o) {
    const shortest = Number(o.minimumLength) || 0, most = Number(o.maxClips) || 500;
    this.at(from, from);
    let last = -1, index = 0;
    for (let n = 0; n < most; n++) {
      const c = this.nextClip(end, last);
      if (!c) return;
      last = c.start;
      if (c.end - c.start < shortest) continue;
      yield { index: index++, start: c.start, end: c.end };
      this.at(c.start, c.end);
    }
  },
  // Where a clip loop runs: the selection (which must not be empty), or the whole track from its start.
  scope(saved, scope) {
    if (scope === "track") return [0, Infinity];
    if (saved.start === null || saved.end === null || saved.end <= saved.start) throw new Error("Select the clips first: the selection is empty.");
    return [saved.start, saved.end];
  },
  restore(saved) { if (saved && saved.start !== null && saved.end !== null && saved.end >= saved.start) this.at(saved.start, saved.end); },
};
// Track selection in the Edit window. A track is selected by a real click near the top-left of its name, since
// pressing the name opens Rename; Command-click adds one. The Track List shows which are selected.
const __ptTracks = {
  app: "com.avid.ProTools",
  header: (name) => String(name).replace(/[*?]/g, "?") + " - * Track",
  selected() {
    const rows = __sync("ui.list", { app: this.app, target: { role: "button", label: "Selected. *", window: "Edit: *", within: "Track List" } }) || [];
    return rows.map((r) => String(r.title || r.label).replace(/^((Selected|Open)\. )+/, ""));
  },
  select(names, add) {
    names.map(String).forEach((n, i) => {
      const click = { app: this.app, target: { role: "popUpButton", window: "Edit: *", within: this.header(n) }, mouse: true, offsetX: 5, offsetY: 5 };
      if (add || i > 0) click.modifiers = "cmd";
      __sync("ui.click", click);
    });
  },
};
// The Edit window's Grid/Nudge controls. The cluster has the "Grid Value" and "Nudge value" pop-ups and, first among
// its text fields, the nudge value. The titles are from SoundFlow users' scripts; check them with the pt-edit-window probe.
const __ptNudge = {
  app: "com.avid.ProTools",
  cluster: { role: "group", label: "Grid/Nudge Cluster", window: "Edit: *" },
  part(t) { return Object.assign({ window: "Edit: *", within: "Grid/Nudge Cluster" }, t); },
  check() {
    if (__sync("ui.exists", { app: this.app, target: this.cluster }) !== true)
      throw new Error("Pro Tools' Grid and Nudge controls aren't showing. Turn on Grid/Nudge in the Edit window's toolbar menu, then try again.");
  },
  // The time scale a value is written in, or null when it isn't clear, so the scale is left as it is.
  scale(v) {
    const t = String(v).trim();
    if (/^\d+:\d{2}:\d{2}:\d{2}(\.\d{1,2})?$/.test(t)) return "Timecode";
    if (/^\d+:\d{2}(\.\d{1,3})?$/.test(t)) return "Min:Secs";
    if (/^\d+\|\d+(\|\d+)?$/.test(t)) return "Bars|Beats";
    if (/^\d+\+\d+(\.\d+)?$/.test(t)) return "Feet+Frames";
    if (/^\d+$/.test(t)) return "Samples";
    return null;
  },
  read() { this.check(); const v = __sync("ui.getValue", { app: this.app, target: this.part({ role: "textField" }) }); return v === null || v === undefined ? null : String(v).trim(); },
  set(value, scale) {
    const v = String(value === undefined || value === null ? "" : value).trim();
    if (!v) throw new Error("Give a nudge value, such as \"00:00:00:01.00\" for one frame or \"0:01.000\" for a second.");
    this.check();
    const want = scale ? __counterMode(scale) : this.scale(v);
    if (want) __sync("ui.select", { app: this.app, target: this.part({ role: "popUpButton", label: "Nudge value" }), value: want });
    __sync("ui.click", { app: this.app, target: this.part({ role: "textField" }) });
    __sync("keys.type", { app: this.app, text: v });
    __sync("keys.press", { app: this.app, key: "return" });
    return this.read();
  },
  grid(name) {
    const n = String(name === undefined || name === null ? "" : name).trim();
    if (!n) throw new Error("Give a grid value, as Pro Tools' Grid pop-up names it, such as \"1/16 note\" or \"1 frame\".");
    this.check();
    __sync("ui.select", { app: this.app, target: this.part({ role: "popUpButton", label: "Grid Value" }), value: n });
  },
};
// Markers from Window > Memory Locations, the only list Pro Tools shows through Accessibility. The window has a
// header table and a table of rows, all titled "Memory Locations"; columns are found by their titles, which changed
// in 2023.6 and 2023.12 ("Name", then "Marker Name"). The window is opened for the read and closed again.
const __ptMarkers = {
  app: "com.avid.ProTools",
  title: "Memory Locations",
  parse(t) {
    const cols = (t && t.columns) || [], find = (names) => names.map((n) => cols.findIndex((c) => String(c).toLowerCase() === n)).find((i) => i >= 0);
    const num = find(["numeration", "number", "#"]), name = find(["marker name", "name"]), time = find(["main counter", "start", "location"]);
    const missing = [num === undefined && "Numeration", name === undefined && "Name"].filter((x) => x);
    if (missing.length) throw new Error(`The Memory Locations window shows no ${missing.join(" or ")} column. Turn it on in the window's pop-up menu, then try again.`);
    const out = [];
    for (const r of (t.rows || [])) {
      const value = (i, title) => { const v = r.values && title !== undefined ? r.values[cols[i]] : undefined; return String(v !== undefined ? v : (r.cells || [])[i] || "").trim(); };
      const n = Number(value(num, cols[num]));
      if (!Number.isInteger(n) || n <= 0) continue;
      out.push({ number: n, name: value(name, cols[name]), time: time === undefined ? "" : value(time, cols[time]), selected: r.selected === true });
    }
    return out;
  },
  read() {
    const titles = __sync("window.list", { app: this.app }) || [];
    const wasOpen = titles.some((w) => String(w) === this.title);
    if (!wasOpen) {
      __sync("menu.click", { app: this.app, path: ["Window", "Memory Locations"] });
      __sync("wait.window", { app: this.app, title: this.title, timeoutMs: 3000 });
    }
    try {
      return this.parse(__sync("ui.table", { app: this.app, target: { role: "table", label: this.title, window: this.title } }));
    } finally {
      if (!wasOpen) __sync("window.close", { app: this.app, title: this.title });
    }
  },
  go(number) {
    const n = String(number === undefined || number === null ? "" : number).trim();
    if (!/^[0-9]{1,5}$/.test(n)) throw new Error("A memory location is a number, such as 3.");
    __sync("keys.press", { app: this.app, key: "num." });
    for (const d of n) __sync("keys.press", { app: this.app, key: "num" + d });
    __sync("keys.press", { app: this.app, key: "num." });
  },
  // Goes to a location and extends the selection to take it in: the selection is read in samples first, the location
  // recalled (which moves the cursor, or selects a selection location's range), and then the selection set from the
  // earliest start to the latest end of the two.
  goExtending(number, step) {
    return __ptCounter.withMode("Samples", () => {
      const before = __ptCounter.samples();
      const to = step ? step() : this.go(number);
      const at = __ptCounter.samples();
      const starts = [before.start, at.start].filter((x) => x !== null), ends = [before.end, at.end, at.start].filter((x) => x !== null);
      if (!starts.length || !ends.length) throw new Error("Couldn't read the selection in samples to extend it.");
      __ptCounter.at(Math.min(...starts), Math.max(...ends));
      return to;
    });
  },
  // Steps from the current location (the row Memory Locations has selected) by delta, in number order.
  step(delta) {
    const d = Number(delta);
    if (!Number.isInteger(d) || d === 0) throw new Error("Step by a whole number of locations, such as 1 or -1.");
    const all = this.read().sort((a, b) => a.number - b.number), at = all.findIndex((m) => m.selected);
    if (!all.length) throw new Error("The session has no memory locations yet.");
    if (at < 0) throw new Error("No memory location is current yet: go to one first.");
    const to = all[at + d];
    if (!to) throw new Error(d > 0 ? "There's no location after the last one." : "There's no location before the first one.");
    this.go(to.number);
    return to;
  },
  // Keypad Enter adds a location at the playhead and opens New Memory Location, where the number and name are
  // typed and OK clicked. The number is the dialog's first text field and the name its second.
  create(o) {
    o = o || {};
    const dialog = "New Memory Location", field = (index) => ({ role: "textField", window: dialog, index });
    __sync("keys.press", { app: this.app, key: "enter" });
    __sync("wait.window", { app: this.app, title: dialog, timeoutMs: 3000 });
    if (o.number !== undefined && o.number !== null && String(o.number) !== "") {
      const n = String(o.number).trim();
      if (!/^[0-9]{1,5}$/.test(n)) throw new Error("A memory location is a number, such as 3.");
      __sync("ui.setValue", { app: this.app, target: field(0), value: n });
    }
    if (o.name !== undefined && o.name !== null && String(o.name) !== "") __sync("ui.setValue", { app: this.app, target: field(1), value: String(o.name) });
    __sync("ui.click", { app: this.app, target: { role: "button", label: "OK", window: dialog } });
  },
  // Opens the window if it's closed, runs fn, and closes it again if it was closed and restore isn't false.
  withWindow(fn, restore) {
    const wasOpen = (__sync("window.list", { app: this.app }) || []).some((w) => String(w) === this.title);
    if (!wasOpen) {
      __sync("menu.click", { app: this.app, path: ["Window", "Memory Locations"] });
      __sync("wait.window", { app: this.app, title: this.title, timeoutMs: 3000 });
    }
    try {
      return typeof fn === "function" ? fn() : undefined;
    } finally {
      if (!wasOpen && restore !== false) __sync("window.close", { app: this.app, title: this.title });
    }
  },
};
const __ptClipLoop = async (fn, o, scope, name) => {
  o = o || {};
  if (typeof fn !== "function") throw new Error(name + " needs a function to run for each clip.");
  const old = __ptCounter.mode();
  if (old !== "Samples") __ptCounter.setMode("Samples");
  let count = 0, saved = null;
  try {
    saved = __ptCounter.samples();
    const [from, end] = __ptCounter.scope(saved, scope);
    for (const clip of __ptCounter.clips(from, end, o)) { await fn(clip); count += 1; }
  } finally {
    __ptCounter.restore(saved);
    if (old && old !== "Samples") __ptCounter.setMode(old);
  }
  return count;
};

const __ptNames = (names) => {
  const list = (Array.isArray(names) ? names : [names]).filter((n) => n !== undefined && n !== null && String(n) !== "").map(String);
  if (!list.length) throw new Error("Name one or more tracks.");
  return list;
};
const __ptOnOff = (v) => (v === undefined || v === true ? "On" : v === false ? "Off" : String(v).toLowerCase() === "toggle" ? "Toggle" : String(v));

// Pro Tools helpers for SonicFlow scripts. Most work through the Edit window, which must be open; sdk, tracks,
// sdkSelectTracks, setTrackState, mute and solo use Pro Tools' scripting interface instead (Pro Tools 2023.3 or later).
const proTools = {
  counterMode: () => __ptCounter.mode(),
  setCounterMode: (mode) => { const want = __counterMode(mode), old = __ptCounter.mode(); if (old !== want) __ptCounter.setMode(want); return old; },
  withCounter: async (mode, fn) => {
    const want = __counterMode(mode), old = __ptCounter.mode();
    if (old !== want) __ptCounter.setMode(want);
    try { return await fn(); } finally { if (old && old !== want) __ptCounter.setMode(old); }
  },
  selection: () => {
    const s = __ptCounter.selection(), t = (v) => (v === null ? null : v.trim());
    return { start: t(s.selectionStart), end: t(s.selectionEnd), length: t(s.selectionLength), counter: t(s.mainCounter) };
  },
  setSelection: (o) => { o = o || {}; __ptCounter.setSelection({ selectionStart: o.start, selectionEnd: o.end, selectionLength: o.length }); },
  selectionInSamples: () => __ptCounter.withMode("Samples", () => __ptCounter.samples()),
  setSelectionInSamples: (o) => {
    o = o || {};
    const v = __ptCounter.wholeSamples({ selectionStart: o.start, selectionEnd: o.end, selectionLength: o.length });
    __ptCounter.withMode("Samples", () => __ptCounter.setSelection(v));
  },
  // Runs fn({ index, start, end }) for each clip in the selection on one track, then puts the selection back.
  forEachSelectedClip: (fn, o) => __ptClipLoop(fn, o, "selection", "forEachSelectedClip"),
  // The same for every clip on the selected track, from the session start.
  forEachClipInTrack: (fn, o) => __ptClipLoop(fn, o, "track", "forEachClipInTrack"),
  // The selection in timecode, whatever the counter shows: it switches to Timecode for the read or write and back.
  setSelectionInTimecode: (o) => { o = o || {}; __ptCounter.withMode("Timecode", () => __ptCounter.setSelection({ selectionStart: o.start, selectionEnd: o.end, selectionLength: o.length })); },
  nudge: () => __ptNudge.read(),
  setNudge: (value, scale) => __ptNudge.set(value, scale),
  setGrid: (name) => __ptNudge.grid(name),
  // Markers and other memory locations: [{ number, name, time, selected }], from Window > Memory Locations.
  markers: () => __ptMarkers.read(),
  goToMarker: (number, o) => ((o || {}).extend ? __ptMarkers.goExtending(number) : __ptMarkers.go(number)),
  stepMarker: (delta) => __ptMarkers.step(delta === undefined ? 1 : delta),
  addMarker: (name, o) => __ptMarkers.create(Object.assign({}, o, { name })),
  selectedTrackNames: () => __ptTracks.selected(),
  selectTracks: (names, o) => {
    const list = (Array.isArray(names) ? names : [names]).filter((n) => n !== undefined && n !== null && String(n) !== "");
    if (!list.length) throw new Error("selectTracks needs one or more track names.");
    __ptTracks.select(list, (o || {}).add === true);
  },
  // Pro Tools' scripting interface (Avid's Pro Tools Scripting SDK): no clicks, no keys, nothing needs to be on screen.
  sdk: (command, body, o) => __sync("ptsl.send", __clean({ command: String(command), body: body || {}, timeoutMs: (o || {}).timeoutMs })),
  tracks: (only) => __sync("ptsl.tracks", { only: only || "All" }),
  session: () => __sync("ptsl.session", {}),
  nextSession: (o) => __sync("ptsl.nextSession", __clean({ skipLabel: (o || {}).skipLabel })),
  sdkSelectTracks: (names, o) => { __sync("ptsl.selectTracks", { tracks: __ptNames(names), mode: (o || {}).add ? "Add" : "Replace" }); },
  setTrackState: (names, state, value) => __sync("ptsl.trackState", { tracks: __ptNames(names), state: String(state), value: __ptOnOff(value) }),
  mute: (names, value) => __sync("ptsl.trackState", { tracks: __ptNames(names), state: "Mute", value: __ptOnOff(value) }),
  solo: (names, value) => __sync("ptsl.trackState", { tracks: __ptNames(names), state: "Solo", value: __ptOnOff(value) }),
  // Selects each selected track on its own in turn and runs fn(name, index) with the same time selection on it,
  // then selects them all again and puts the time selection back. With forEachSelectedClip inside, it covers the
  // clips on several tracks.
  forEachSelectedTrack: async (fn) => {
    if (typeof fn !== "function") throw new Error("forEachSelectedTrack needs a function to run for each track.");
    const names = __ptTracks.selected();
    if (!names.length) throw new Error("Select the tracks first: no track is selected.");
    const saved = __ptCounter.withMode("Samples", () => __ptCounter.samples());
    let count = 0;
    try {
      for (const name of names) {
        __ptTracks.select([name]);
        __ptCounter.withMode("Samples", () => __ptCounter.restore(saved));
        await fn(name, count);
        count += 1;
      }
    } finally {
      __ptTracks.select(names);
      __ptCounter.withMode("Samples", () => __ptCounter.restore(saved));
    }
    return count;
  },
};
"""#
}
