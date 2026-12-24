// Type definitions for SonicFlow scripts. Editors use these for completion.
// Every call that touches an app is one step in the run log, with the same waits, retries and timeouts as macro steps.
// Scripts run inside an async function: use `await` at the top level.

/** Options every step accepts. */
interface StepOptions {
  /** How long to keep looking before failing. Defaults to the action's timeout, usually 5000. */
  timeoutMs?: number;
  /** Extra tries after a failure. */
  retries?: number;
  /** Don't stop the script if this step fails. */
  optional?: boolean;
}

/** Find a control by what it is and what it's called. Labels match exactly, or use * as a wildcard. */
interface TargetQuery {
  role?: "button" | "popUpButton" | "checkBox" | "radioButton" | "textField" | "slider" | "staticText" | "menuButton" | "row" | string;
  label?: string;
  identifier?: string;
  /** Index path from the window, as saved by the UI inspector. Used when a control has no label. */
  path?: number[];
  window?: string;
  /** Which match to use when several controls match. Zero-based. */
  index?: number;
}

type JSONValue = null | boolean | number | string | JSONValue[] | { [key: string]: JSONValue };

interface Control {
  click(options?: StepOptions): Promise<boolean>;
  doubleClick(options?: StepOptions): Promise<boolean>;
  rightClick(options?: StepOptions): Promise<boolean>;
  /** Pick from a pop-up, tick or untick a box, type into a field or move a slider. */
  set(value: string | number | boolean, options?: StepOptions): Promise<JSONValue>;
  select(value?: string, options?: StepOptions): Promise<JSONValue>;
  /** Opens a pop-up menu and chooses an item by name, however its submenus are arranged. Returns the path chosen. */
  find(name: string, options?: StepOptions & { width?: "mono" | "stereo"; replace?: boolean; prefer?: string[] }): Promise<string[]>;
  get(options?: StepOptions): Promise<JSONValue>;
  scrollTo(options?: StepOptions): Promise<boolean>;
  /** Checks once, without waiting. */
  exists(): Promise<boolean>;
  /** A table's columns and rows of cell text. Every table the target matches is read, so a header table and its rows come back as one. */
  read(options?: StepOptions): Promise<TableContents>;
  /** Waits until the control appears. */
  wait(options?: StepOptions): Promise<Control>;
  waitGone(options?: StepOptions): Promise<boolean>;
}

interface ControlFinder {
  element(target: TargetQuery): Control;
  button(label: string): Control;
  popUp(label: string): Control;
  checkBox(label: string): Control;
  radio(label: string): Control;
  textField(label: string): Control;
  slider(label: string): Control;
  text(label: string): Control;
  tab(label: string): Control;
  table(label: string): Control;
}

/** A table, from control.read(). A row whose cells Pro Tools marks "Selected. " is selected, without the prefix. */
interface TableContents {
  columns: string[];
  rows: { cells: string[]; selected: boolean; values: Record<string, string> }[];
}

/** A marker or other memory location, from proTools.markers(). time is the Main Counter column as the window shows it. */
interface Marker {
  number: number;
  name: string;
  time: string;
  selected: boolean;
}

interface AppWindow extends ControlFinder {
  readonly title: string;
  /** Waits until a window with this title is open. Title can use * as a wildcard. */
  wait(options?: StepOptions): Promise<AppWindow>;
  focus(): Promise<boolean>;
  close(): Promise<boolean>;
  move(x: number, y: number): Promise<boolean>;
  resize(width: number, height: number): Promise<boolean>;
}

interface AppMenu {
  click(options?: StepOptions): Promise<boolean>;
  isEnabled(): Promise<boolean>;
  isChecked(): Promise<boolean>;
}

interface App extends ControlFinder {
  readonly bundleID: string;
  activate(): Promise<boolean>;
  launch(options?: StepOptions): Promise<boolean>;
  quit(): Promise<boolean>;
  isRunning(): Promise<boolean>;
  /** A menu item by its path: menu("Track", "New..."). "..." matches "…". */
  menu(...path: string[]): AppMenu;
  window(title: string): AppWindow;
  windows(): Promise<string[]>;
  /** Brings the app forward, then presses a shortcut such as "cmd+shift+n". */
  press(shortcut: string): Promise<string>;
  type(text: string): Promise<string>;
}

/** An app by bundle ID, such as "com.avid.ProTools" or "com.apple.logic10". */
declare function app(bundleID: string): App;

declare const keys: {
  press(shortcut: string): Promise<string>;
  type(text: string): Promise<string>;
  hold(key: string): Promise<boolean>;
  release(key: string): Promise<boolean>;
};

interface PointOptions { relativeTo?: "screen" | "window"; window?: string; app?: string }
declare const mouse: {
  click(x: number, y: number, options?: PointOptions & { button?: "left" | "right"; count?: number }): Promise<boolean>;
  move(x: number, y: number, options?: PointOptions): Promise<boolean>;
  drag(fromX: number, fromY: number, toX: number, toY: number, options?: PointOptions): Promise<boolean>;
  scroll(dx: number, dy: number): Promise<boolean>;
};

declare const files: {
  exists(path: string): Promise<boolean>;
  list(folder: string, pattern?: string, options?: { recursive?: boolean }): Promise<string[]>;
  createFolder(path: string): Promise<string>;
  readText(path: string): Promise<string>;
  writeText(path: string, text: string, options?: { append?: boolean }): Promise<string>;
  move(path: string, to: string): Promise<string>;
  copy(path: string, to: string): Promise<string>;
  rename(path: string, newName: string): Promise<string>;
  zip(path: string, to?: string): Promise<string>;
  reveal(path: string): Promise<string>;
};

declare const clipboard: { get(): Promise<string>; set(text: string): Promise<string> };
declare const midi: {
  note(note: number, options?: { velocity?: number; channel?: number; durationMs?: number }): Promise<boolean>;
  cc(controller: number, value: number, options?: { channel?: number }): Promise<boolean>;
};
declare const osc: { send(host: string, port: number, address: string, ...args: (string | number | boolean)[]): Promise<boolean> };

/** Runs a shell command with zsh and returns what it printed. Imported packs ask before running these. */
declare function shell(command: string, options?: { cwd?: string } & StepOptions): Promise<string>;
declare function appleScript(source: string): Promise<string>;
declare function notify(message: string, title?: string): Promise<boolean>;
declare function openURL(url: string): Promise<string>;
/** Shows a deck, by ID or name, on every Stream Deck and phone, or on the one named as in Settings and Connections. A designed surface shows on phones only. */
declare function showDeck(deck: string, device?: string): Promise<null>;
/** Pauses. Prefer waiting for a window or control. */
declare function wait(ms: number): Promise<null>;
declare function prompt(question: string, defaultValue?: string): Promise<string>;
/** Asks to pick one. Pass { onStreamDeck: true } to show the choices on a Stream Deck's keys, with « and » pages and Cancel. */
declare function choose(question: string, options: string[], where?: { onStreamDeck?: boolean; device?: string }): Promise<string>;
/** Chooses from a list in live state, such as "protools.markers": the choices are its items' titles, and the answer is the chosen item, with its own fields and itemTitle, itemIndex (from 1) and itemIndex0. Pass [] as the options. */
declare function choose(question: string, options: [], where: { fromState: string; onStreamDeck?: boolean; device?: string }): Promise<{ itemTitle: string; itemIndex: number; itemIndex0: number; [field: string]: unknown }>;
/** Resolves to false when the person says no. */
/** Answers right away; `await confirm(...)` works too. */
declare function confirm(question: string): boolean;
/** Runs another command from the library. */
declare function run(commandID: string, inputs?: Record<string, JSONValue>): Promise<JSONValue>;
/** Any action by name, with the same parameters as a macro step. */
declare function action(name: string, params: Record<string, JSONValue>): Promise<JSONValue>;

declare const log: ((...message: unknown[]) => void) & { info(message: unknown): void; warn(message: unknown): void; error(message: unknown): void };
/** Variables shared with macro steps, such as values saved with saveAs. */
declare const vars: { get(name: string): JSONValue | undefined; set(name: string, value: JSONValue): void };
declare const state: { set(key: string, value?: JSONValue): Promise<JSONValue> };

/** A selection in samples, from proTools.selectionInSamples(). */
interface SampleSelection {
  start: number | null;
  end: number | null;
  length: number | null;
}
/** A clip forEachSelectedClip is on, in samples. */
interface SelectedClip {
  index: number;
  start: number;
  end: number;
}
/** Pro Tools' selection and counters, through the Edit window, which must be open. Not yet tried in Pro Tools. */
/** A track from proTools.tracks(). type is Audio, Midi, Aux, Vca, Master and so on. */
interface ProToolsSession {
  name?: string; path?: string; folder?: string; sampleRate?: number; bitDepth?: string; timecode?: string; summary: string;
}
interface ProToolsTrack {
  name: string; type: string; id?: string; index?: number; color?: string;
  selected: boolean; muted: boolean; soloed: boolean; recordArmed: boolean; hidden: boolean;
  /** These four are missing when Pro Tools doesn't say. isOpen is for folder tracks; selectedState is Pro Tools' own word, such as "SetExplicitly". */
  isHidden?: boolean; isInactive?: boolean; isOpen?: boolean; selectedState?: string;
}
interface ProTools {
  /** The Main Counter's mode: "Bars|Beats", "Min:Secs", "Timecode", "Feet+Frames" or "Samples". */
  counterMode(): string | null;
  /** Switches the Main Counter, and gives the mode it was in. */
  setCounterMode(mode: string): string | null;
  /** Runs fn with the Main Counter in a mode, then puts the old mode back, even if fn throws. */
  withCounter<T>(mode: string, fn: () => T | Promise<T>): Promise<T>;
  /** The edit selection, as the counter shows it. */
  selection(): { start: string | null; end: string | null; length: string | null; counter: string | null };
  /** Types into the selection fields given, in the counter's format; the others don't change. */
  setSelection(selection: { start?: string; end?: string; length?: string }): void;
  /** The edit selection in samples. The counter switches to Samples and back. */
  selectionInSamples(): SampleSelection;
  /** Sets the selection fields given, in samples. */
  setSelectionInSamples(selection: { start?: number; end?: number; length?: number }): void;
  /** Runs fn for each clip in the selection on one track, selecting each with Control-Tab, then puts the selection back. Gives how many ran. */
  forEachSelectedClip(fn: (clip: SelectedClip) => unknown, options?: { minimumLength?: number; maxClips?: number }): Promise<number>;
  /** Runs fn on every clip on the selected track, from the session start, then puts the selection back. Gives how many. */
  forEachClipInTrack(fn: (clip: SelectedClip) => unknown, options?: { minimumLength?: number; maxClips?: number }): Promise<number>;
  /** Sets the selection fields given, in timecode such as "01:00:00:00": the counter switches to Timecode and back. */
  setSelectionInTimecode(selection: { start?: string; end?: string; length?: string }): void;
  /** The nudge value the Edit window's Grid/Nudge controls show. */
  nudge(): string | null;
  /** Sets the nudge value. The time scale follows the value's format ("00:00:00:01.00" Timecode, "0:00.100" Min:Secs, a plain number samples) unless one is given. Gives the value shown after. */
  setNudge(value: string, scale?: string): string | null;
  /** Chooses a grid value from the Grid pop-up, by the name Pro Tools gives it, such as "1/16 note". */
  setGrid(name: string): void;
  /** Markers and memory locations from Window > Memory Locations, which opens for the read and closes again if it was closed. */
  markers(): Marker[];
  /** Goes to memory location N with the numeric keypad: period, the number, period. With extend, the selection grows to take the location in. */
  goToMarker(number: number | string, options?: { extend?: boolean }): void;
  /** Goes to the location delta places after the current one (the row Memory Locations shows as current), in number order: 1 is the next, -1 the previous. Gives the marker gone to. */
  stepMarker(delta?: number): Marker;
  /** Adds a memory location at the playhead with keypad Enter, naming it and, if given, numbering it in the New Memory Location dialog. */
  addMarker(name?: string, options?: { number?: number }): void;
  /** The selected tracks' names, from the Track List. */
  selectedTrackNames(): string[];
  /** Selects tracks by name, the first with a click and the rest with Command-click. add keeps those already selected. */
  selectTracks(names: string | string[], options?: { add?: boolean }): void;
  /** Sends any command from Avid's Pro Tools Scripting SDK, by name ("GetSessionName", "selectTracksByName") or number, and gives Pro Tools' answer. camelCase keys become snake_case. SonicFlow registers and keeps the connection. */
  sdk(command: string | number, body?: object, options?: { timeoutMs?: number }): any;
  /** The session's tracks through the scripting interface: [{ name, type, id, index, selected, muted, soloed, recordArmed, hidden }]. only: "All", "Selected", "Muted", "Soloed", "Hidden" or "VCA". */
  tracks(only?: "All" | "Selected" | "Muted" | "Soloed" | "Hidden" | "VCA"): ProToolsTrack[];
  /** The open session through the scripting interface: name, path, folder, sampleRate (48000), bitDepth ("24-bit"), timecode ("29.97 drop") and summary ("48 kHz · 24-bit · 29.97 fps drop"). */
  session(): ProToolsSession;
  /** The session after the open one, for sessions kept one to a folder, side by side, or null when there's no other. Nothing is opened. skipLabel is a Finder label such as "Green". */
  nextSession(options?: { skipLabel?: string }): { name: string; file: string; folder: string } | null;
  /** Selects tracks by name through the scripting interface, with no clicks. Pro Tools 2023.9 or later. */
  sdkSelectTracks(names: string | string[], options?: { add?: boolean }): void;
  /** Sets "Mute", "Solo", "Record arm", "Hidden" or "Inactive" on tracks, VCA masters included: true, false or "toggle". Gives the new state. */
  setTrackState(names: string | string[], state: string, value?: boolean | "toggle"): boolean;
  /** Mutes tracks (true, the default), unmutes them (false) or toggles them ("toggle"), through the scripting interface. */
  mute(names: string | string[], value?: boolean | "toggle"): boolean;
  /** Solos tracks (true, the default), unsolos them (false) or toggles them ("toggle"), through the scripting interface. */
  solo(names: string | string[], value?: boolean | "toggle"): boolean;
  /** Selects each selected track on its own in turn, with the same time selection, and runs fn(name, index); then selects them all again. Gives how many. */
  forEachSelectedTrack(fn: (name: string, index: number) => unknown): Promise<number>;
}
declare const proTools: ProTools;
/** The command's inputs and per-Mac variables, such as input.trackName or input.room. */
declare const input: Record<string, JSONValue>;

/** SoundFlow's script API, for scripts brought across. See docs/soundflow-scripts.md for what's covered. */
declare const sf: any;
/** A SoundFlow command template's values: the command's inputs. */
declare const event: { props: Record<string, any> };
/** Values kept until SonicFlow quits, shared by every script. */
declare const globalState: Record<string, any>;
declare function alert(message: string): void;
