import Foundation

/// The JavaScript side of the script API. Every call becomes one engine step, so scripts get the same
/// waits, retries, timeouts and run log as macros. Type definitions: ScriptAPI/types/automation.d.ts.
public enum ScriptPrelude {
    public static let source = #"""
"use strict";
const __call = (action, params) =>
  __native(action, JSON.stringify(params || {})).then((r) => (r === "" || r === undefined ? undefined : JSON.parse(r)));
// Runs one step and waits for it. Used by confirm() and by the SoundFlow layer, whose calls return values directly.
const __sync = (action, params) => {
  const r = JSON.parse(__nativeSync(action, JSON.stringify(params || {})));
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
  list: (path, pattern) => __call("files.list", __clean({ path, pattern })),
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
const log = Object.assign((...m) => __log("info", m.map(String).join(" ")),
  { info: (m) => __log("info", String(m)), warn: (m) => __log("warn", String(m)), error: (m) => __log("error", String(m)) });
const state = { set: (key, value) => __call("state.set", { key: String(key), value: value === undefined ? true : value }) };
const vars = { get: (k) => { const v = __getVar(String(k)); return v === "" ? undefined : JSON.parse(v); }, set: (k, v) => __setVar(String(k), JSON.stringify(v === undefined ? null : v)) };
"""#
}
