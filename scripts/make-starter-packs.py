#!/usr/bin/env python3
"""Writes the starter packs in Packs/. Re-run after editing this file. The JSON it writes is the source of truth in git."""
import json, os, re, shutil

ROOT = os.path.join(os.path.dirname(__file__), "..", "Packs")
PT = "com.avid.ProTools"
LOGIC = "com.apple.logic10"
LIVE = "com.ableton.live"

def menu(*path): return {"action": "menu.click", "path": list(path)}
def key(k): return {"action": "keys.press", "key": k}
def click(role, label, window=None):
    t = {"role": role, "label": label}
    if window: t["window"] = window
    return {"action": "ui.click", "target": t}

# Save as next version: opens the DAW's Save As window, reads the name it suggests, adds one to its last number
# (Mix v12 becomes Mix v13) and saves. The name field is found by the "Save As:" label of macOS's own Save window;
# that label hasn't been checked in each DAW yet.
# Pro Tools shows it as a separate window titled "Save", and scripts for it use its first text field, so that's the
# fallback when no field is labelled "Save As:" (which may change in macOS 26).
SAVE_FIELD = {"role": "textField", "label": "Save As:"}
FIRST_FIELD = {"role": "textField", "window": "Save", "index": 0}
# Last, the first text field of whatever dialog or sheet is open, for a Save sheet with no label and another title.
DIALOG_FIELD = {"role": "textField", "window": "@dialog", "index": 0}
def next_name(field):
    return [{"action": "wait.element", "target": field, "timeoutMs": 3000},
            {"action": "ui.getValue", "target": field, "saveAs": "name"},
            {"action": "text.nextNumber", "text": "{{name}}", "saveAs": "name"},
            {"action": "ui.setValue", "target": field, "value": "{{name}}"},
            # Some Save windows ignore a value set from outside: check, and type it if it didn't take.
            {"action": "ui.getValue", "target": field, "saveAs": "typed"},
            {"action": "flow.if", "condition": {"var": "typed", "notEquals": "{{name}}"},
             "then": [{"action": "ui.click", "target": field}, key("cmd+a"), {"action": "keys.type", "text": "{{name}}"}]}]
def save_next(id, app, menu_path, desc):
    return cmd(id, "Save as next version", [
        menu(*menu_path),
        {"action": "flow.try", "steps": next_name(SAVE_FIELD), "catch": [
            {"action": "flow.try", "steps": next_name(FIRST_FIELD), "catch": next_name(DIALOG_FIELD)}]},
        click("button", "Save")], app=app, tags=["delivery"], version=4,
        desc=desc + " Reads the name the Save window suggests and adds one to its last number: Mix v12 becomes Mix v13, "
                    "and a name with no number gets 2. It looks for the field labelled Save As:, then the first text field "
                    "of a window titled Save, then the first text field of whatever dialog or sheet is open. If none is found, "
                    "edit step 2 to match.")

def rep(step):
    """Repeats a step once per dial click. Run from anywhere else, it runs once."""
    return {"action": "flow.repeat", "times": "{{dialSteps ?? 1}}", "steps": [step]}

def bounce_done():
    """Waits for a bounce to finish: the Bounce Mix dialog closes, then the menus come back when Pro Tools is done."""
    return [{"action": "wait.elementGone", "target": {"role": "button", "label": "Bounce", "window": "Bounce Mix"}, "timeoutMs": 10000},
            {"action": "wait.condition", "condition": {"action": "menu.isEnabled", "path": ["File", "Bounce Mix..."]}, "timeoutMs": 3600000}]

def cmd(id, name, steps, app=PT, tags=(), desc=None, inputs=(), **kw):
    c = {"schemaVersion": 1, "id": id, "name": name, "app": app, "version": 1, "tags": list(tags), "steps": steps, "onError": "stop"}
    if desc: c["description"] = desc
    if inputs: c["inputs"] = list(inputs)
    c.update(kw)
    return c

pro_tools = [
    {"schemaVersion": 1, "id": "01J8Z3K9Q2", "name": "New vocal track", "app": PT, "version": 3,
     "tags": ["tracking", "vocals"],
     "inputs": [{"key": "trackName", "type": "text", "prompt": "Track name", "default": "Lead Vox"}],
     "steps": [
        menu("Track", "New..."),
        {"action": "wait.window", "title": "New Tracks", "timeoutMs": 3000},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Track Format"}, "value": "Mono"},
        # The dialog reads "Create [1] new [Mono] [Audio Track] in [Samples] named [Audio 1]": the name is the second field.
        {"action": "ui.setValue", "target": {"role": "textField", "window": "New Tracks", "index": 1}, "value": "{{trackName}}"},
        click("button", "Create")],
     "onError": "stop", "requires": {"appVersion": ">=2024.3"},
     "presets": [{"id": "backing-vocal", "name": "Backing vocal", "inputs": {"trackName": "BV"}}, {"id": "talkback", "name": "Talkback", "inputs": {"trackName": "TB"}}]},
    cmd("pt-new-stereo-aux", "New stereo aux", [menu("Track", "New..."), {"action": "wait.window", "title": "New Tracks", "timeoutMs": 3000},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Track Format"}, "value": "Stereo"},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Track Type"}, "value": "Aux Input"},
        click("button", "Create")], tags=["tracking", "mixing"]),
    cmd("pt-record-arm", "Record arm selected", [key("shift+r")], tags=["tracking"]),
    cmd("pt-punch", "Quick punch", [key("cmd+shift+p")], tags=["tracking"]),
    cmd("pt-playlist-new", "New playlist", [key("ctrl+backslash")], tags=["tracking", "editing"]),
    cmd("pt-loop", "Loop on", [{"action": "flow.if", "condition": {"not": {"action": "menu.isChecked", "path": ["Options", "Loop Playback"]}},
                                "then": [menu("Options", "Loop Playback")]}], tags=["tracking", "editing"],
        desc="Turns Loop Playback on. Does nothing if it's already on."),
    cmd("pt-click", "Click off", [{"action": "flow.if", "condition": {"action": "menu.isChecked", "path": ["Options", "Click"]},
                                   "then": [menu("Options", "Click")]}], tags=["tracking"],
        desc="Turns the click off. Does nothing if it's already off."),
    cmd("pt-marker", "Marker", [key("enter"), {"action": "wait.window", "title": "New Memory Location", "timeoutMs": 2000}, key("return")], tags=["editing"]),
    cmd("pt-strip-silence", "Strip silence", [key("cmd+u")], tags=["editing"]),
    cmd("pt-consolidate", "Consolidate clip", [key("alt+shift+3")], tags=["editing"]),
    cmd("pt-fade", "Fade selection", [key("cmd+f"), {"action": "wait.window", "title": "Fades", "timeoutMs": 2000}, key("return")], tags=["editing"]),
    # RX Connect is "RX 11 Connect", "RX 12 Connect" and so on, under Noise Reduction when plug-in menus are organised by
    # category (RX 11 manual, ch. 68), and under iZotope by manufacturer. Choosing Repair, not Reference, sends it to fix.
    cmd("pt-send-rx", "Send to RX", [
        {"action": "flow.try", "steps": [menu("AudioSuite", "Noise Reduction", "RX * Connect")], "catch": [
            {"action": "flow.try", "steps": [menu("AudioSuite", "Noise Reduction", "iZotope", "RX * Connect")],
             "catch": [menu("AudioSuite", "iZotope", "RX * Connect")]}]},
        {"action": "wait.element", "target": {"role": "button", "label": "Send"}, "timeoutMs": 5000},
        {"action": "flow.try", "steps": [{"action": "ui.click", "target": {"label": "Repair"}}], "catch": []},
        click("button", "Send")], tags=["editing"], version=2,
        desc="Sends the selected clips to iZotope RX for repair through RX Connect (RX 10 and later), however your AudioSuite "
             "menu is organised. Fix them in RX, use Send back to Pro Tools there, then Render RX Connect here. Not yet tried in Pro Tools."),
    cmd("pt-render-rx", "Render RX Connect", [
        {"action": "wait.element", "target": {"role": "button", "label": "Render"}, "timeoutMs": 5000},
        click("button", "Render")], tags=["editing"],
        desc="Renders what came back from iZotope RX in the RX Connect window, after Send back to Pro Tools in RX. Not yet tried in Pro Tools."),
    cmd("pt-color-tracks", "Color palette", [menu("Window", "Color Palette")], tags=["mixing"],
        desc="Opens the Color Palette window to color the selected tracks."),
    cmd("pt-route-bus", "Route to bus", [{"action": "input.choose", "prompt": "Which bus?", "options": ["Drum Bus", "Vocal Bus", "FX Bus"], "saveAs": "bus"},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Audio Output Path selector"}, "value": ["bus", "{{bus}}"]}], tags=["mixing"],
        desc="Sets the output of the first track shown in the Edit window. To change the list of buses, duplicate it and edit step 1."),
    cmd("pt-add-send", "Add send", [{"action": "input.choose", "prompt": "Send to which bus?", "options": ["Reverb", "Delay", "Parallel Comp"], "saveAs": "bus"},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Send selector A"}, "value": ["bus", "{{bus}}"]}], tags=["mixing"],
        desc="Sets send A on the first track shown in the Edit window. To change the list of buses, duplicate it and edit step 1."),
    cmd("pt-print-mix", "Print mix", [menu("File", "Bounce Mix..."), {"action": "wait.window", "title": "Bounce Mix", "timeoutMs": 4000},
        click("button", "Bounce")], tags=["mixing", "delivery"], destructive=False),
    cmd("pt-print-stems", "Print stems", [{"action": "flow.forEach", "items": "{{stems}}", "as": "stem", "steps": [
            menu("File", "Bounce Mix..."), {"action": "wait.window", "title": "Bounce Mix", "timeoutMs": 4000},
            {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Bounce Source"}, "value": ["bus", "{{stem}}"]},
            {"action": "ui.setValue", "target": {"role": "textField", "label": "File Name", "window": "Bounce Mix"}, "value": "{{stem}}"},
            click("button", "Bounce"),
            *bounce_done()]}],
        tags=["mixing", "delivery"],
        inputs=[{"key": "stems", "type": "text", "prompt": "Stem buses, separated by commas", "default": "Drums, Bass, Music, Vocals"}],
        desc="Bounces each stem bus in turn, naming each file after its bus. Waits for each bounce to finish before starting the next."),
    cmd("pt-alt-versions", "Alt versions", [{"action": "flow.forEach", "items": ["Vocal up", "Vocal down", "Instrumental", "TV mix"], "as": "version",
        "steps": [{"action": "input.confirm", "prompt": "Set up the {{version}} mix, then choose Yes to bounce it."},
                  menu("File", "Bounce Mix..."), {"action": "wait.window", "title": "Bounce Mix", "timeoutMs": 4000},
                  {"action": "ui.setValue", "target": {"role": "textField", "label": "File Name", "window": "Bounce Mix"}, "value": "{{version}}"},
                  click("button", "Bounce"),
                  *bounce_done()]}],
        tags=["delivery"],
        desc="Walks through each alternate version: you set up the mix, then it bounces and names the file. To change the list of versions, duplicate it and edit step 1."),
    cmd("pt-save-copy", "Save copy", [menu("File", "Save Copy In..."), {"action": "wait.window", "title": "Save Copy In", "timeoutMs": 3000},
        click("button", "OK")], tags=["delivery"]),
    cmd("pt-stop-all", "Play or stop", [key("space")], tags=["transport"],
        desc="Presses Space, which starts playback when stopped and stops it when playing."),
    # Round 2 of the library: standard shortcuts and stable menu items.
    cmd("pt-solo-selected", "Solo selected tracks", [key("shift+s")], tags=["tracking", "mixing"]),
    cmd("pt-mute-selected", "Mute selected tracks", [key("shift+m")], tags=["tracking", "mixing"]),
    cmd("pt-input-monitor", "Input monitor selected", [key("shift+i")], tags=["tracking"],
        desc="Turns input monitoring on or off for the selected tracks."),
    cmd("pt-duplicate-track", "Duplicate track", [menu("Track", "Duplicate..."), {"action": "wait.window", "title": "Duplicate Tracks", "timeoutMs": 3000},
        click("button", "OK")], tags=["tracking", "mixing"]),
    cmd("pt-make-inactive", "Make track inactive", [menu("Track", "Make Inactive")], tags=["mixing"],
        desc="Frees the DSP and voices of the selected tracks."),
    cmd("pt-split-mono", "Split into mono", [menu("Track", "Split into Mono")], tags=["editing", "mixing"]),
    cmd("pt-separate", "Separate clip", [key("cmd+e")], tags=["editing"]),
    cmd("pt-heal", "Heal separation", [key("cmd+h")], tags=["editing"]),
    cmd("pt-duplicate", "Duplicate selection", [key("cmd+d")], tags=["editing"]),
    cmd("pt-repeat", "Repeat selection", [key("alt+r"), {"action": "wait.window", "title": "Repeat", "timeoutMs": 2000},
        {"action": "keys.type", "text": "{{times}}"}, key("return")], tags=["editing"],
        inputs=[{"key": "times", "type": "number", "prompt": "How many times", "default": 4}],
        presets=[{"id": "twice", "name": "Twice", "inputs": {"times": 2}}, {"id": "four", "name": "Four times", "inputs": {"times": 4}},
                 {"id": "eight", "name": "Eight times", "inputs": {"times": 8}}]),
    cmd("pt-mute-clip", "Mute clip", [key("cmd+m")], tags=["editing"]),
    cmd("pt-insert-silence", "Insert silence", [key("cmd+shift+e")], tags=["editing"]),
    cmd("pt-rename-clip", "Rename clip", [key("cmd+shift+r"), {"action": "wait.window", "title": "Name", "timeoutMs": 2000},
        {"action": "keys.press", "key": "cmd+a"}, {"action": "keys.type", "text": "{{name}}"}, key("return")], tags=["editing"],
        inputs=[{"key": "name", "type": "text", "prompt": "Clip name"}]),
    cmd("pt-group", "Group tracks", [key("cmd+g"), {"action": "wait.window", "title": "Create Group", "timeoutMs": 2000},
        {"action": "keys.type", "text": "{{name}}"}, key("return")], tags=["mixing"],
        inputs=[{"key": "name", "type": "text", "prompt": "Group name", "default": "Drums"}],
        presets=[{"id": "drums", "name": "Drums", "inputs": {"name": "Drums"}}, {"id": "vocals", "name": "Vocals", "inputs": {"name": "Vocals"}},
                 {"id": "guitars", "name": "Guitars", "inputs": {"name": "Guitars"}}]),
    cmd("pt-mix-edit", "Mix or Edit window", [key("cmd+equal")], tags=["mixing", "editing"],
        desc="Switches between the Mix and Edit windows."),
    cmd("pt-memory-locations", "Memory Locations", [menu("Window", "Memory Locations")], tags=["editing"]),
    cmd("pt-import-audio", "Import audio", [menu("File", "Import", "Audio...")], tags=["tracking", "editing"]),
    cmd("pt-import-session-data", "Import session data", [menu("File", "Import", "Session Data...")], tags=["mixing"]),
    cmd("pt-save", "Save session", [key("cmd+s")], tags=["delivery"]),
    save_next("pt-save-next-version", PT, ["File", "Save As..."], "Saves the session under the next version's name, through File > Save As."),
    cmd("pt-undo", "Undo", [key("cmd+z")], tags=["editing"]),
    # For Stream Deck + dials: each runs once per turn event and repeats for fast turns.
    cmd("pt-zoom-in", "Zoom in", [rep(key("cmd+]"))], tags=["editing"]),
    cmd("pt-zoom-out", "Zoom out", [rep(key("cmd+["))], tags=["editing"]),
    cmd("pt-nudge-later", "Nudge later", [rep(key("num+"))], tags=["editing"]),
    cmd("pt-nudge-earlier", "Nudge earlier", [rep(key("num-"))], tags=["editing"]),
    cmd("pt-redo", "Redo", [key("cmd+shift+z")], tags=["editing"]),
    cmd("pt-next-edge", "Next clip edge", [rep(key("tab"))], tags=["editing"]),
    cmd("pt-previous-edge", "Previous clip edge", [rep(key("alt+tab"))], tags=["editing"]),
    # Control-Shift-Up and Down nudge clip gain by the amount set in Preferences > Editing.
    cmd("pt-clip-gain-up", "Clip gain up", [rep(key("ctrl+shift+up"))], tags=["editing", "mixing"],
        desc="Raises the gain of the selected clips by the clip gain nudge amount set in Preferences > Editing."),
    cmd("pt-clip-gain-down", "Clip gain down", [rep(key("ctrl+shift+down"))], tags=["editing", "mixing"],
        desc="Lowers the gain of the selected clips by the clip gain nudge amount set in Preferences > Editing."),
]

# AudioSuite: opens the plug-in from the AudioSuite menu (plug-ins listed by category, Pro Tools' default) and
# renders the selection with its current settings.
def audiosuite(id, name, category, plugin, desc):
    return cmd(id, name, [
        menu("AudioSuite", category, plugin),
        {"action": "wait.element", "target": {"role": "button", "label": "Render"}, "timeoutMs": 5000},
        {"action": "ui.click", "target": {"role": "button", "label": "Render"}},
    ], tags=["editing"], desc=desc + " Select the clips first. The AudioSuite window stays open.")

pro_tools += [
    audiosuite("pt-as-reverse", "Reverse clip", "Other", "Reverse", "Reverses the selected audio with AudioSuite Reverse."),
    audiosuite("pt-as-normalize", "Normalize clip", "Other", "Normalize", "Normalizes the selected audio with AudioSuite Normalize, using its last settings."),
    audiosuite("pt-as-invert", "Invert clip polarity", "Other", "Invert", "Flips the polarity of the selected audio with AudioSuite Invert."),
]

# Pro Tools Search (Window > Pro Tools Search, or Control+Shift+S; Pro Tools 2022.4 and later) finds commands,
# tracks, clips, memory locations, track groups and AudioSuite plug-ins by name, and Return runs or selects the
# highlighted result. The menu goes first, since the shortcut can be reassigned. Not tried in Pro Tools yet:
# whether the first result is highlighted without pressing Down, and what Return does on an AudioSuite result.
PT_SEARCH_SRC = "From Avid's Pro Tools Reference Guide 2025.10, p. 31-32. Needs Pro Tools 2022.4 or later. Not yet tried in Pro Tools."
def pt_search(id, name, prompt, desc, presets=None, default=None):
    i = {"key": "name", "type": "text", "prompt": prompt}
    if default: i["default"] = default
    c = cmd(id, name, [
        {"action": "flow.try", "steps": [menu("Window", "Pro Tools Search")], "catch": [key("ctrl+shift+s")]},
        {"action": "wait.time", "ms": 300},
        {"action": "keys.type", "text": "{{name}}"},
        {"action": "wait.time", "ms": 400},
        key("return")], tags=["editing"], desc=desc + " " + PT_SEARCH_SRC, inputs=[i], requires={"appVersion": ">=2022.4"})
    if presets: c["presets"] = presets
    return c

pro_tools += [
    pt_search("pt-search", "Pro Tools Search", "Command, track, clip, memory location, group or AudioSuite plug-in",
              "Opens Pro Tools Search, types a name and presses Return, which runs that command or selects that track, clip, memory location or group, or opens that AudioSuite plug-in.",
              presets=[{"id": p.lower().replace(" ", "-"), "name": f"AudioSuite {p}", "inputs": {"name": p}}
                       for p in ("Reverse", "Normalize", "Gain", "Time Shift", "Pitch Shift")]),
    pt_search("pt-select-track-by-name", "Select track by name", "Track name",
              "Selects a track by name through Pro Tools Search. It asks for the name, unless a key or preset gives it."),
    pt_search("pt-go-to-marker-by-name", "Go to marker by name", "Memory location name",
              "Goes to a memory location by name through Pro Tools Search. It asks for the name, unless a key or preset gives it."),
]

# Open insert 1-10 on the selected track, like SoundFlow's default 1-0 keys. A script, because it needs the
# selected track's name: the Track List row says which, and the insert is found inside that track's header.
for n, slot in enumerate("ABCDEFGHIJ", start=1):
    pro_tools.append(cmd(f"pt-open-insert-{n}", f"Open insert {n}", [], tags=["mixing"],
        desc=f"Opens the plug-in in insert {slot} of the selected track. The track must be on screen with Inserts {'A-E' if n <= 5 else 'F-J'} shown in the Edit window.",
        script=f"""
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
track.buttons.whoseTitle.is("Insert Assignment {slot}").first.elementClick();
"""))

# Plug-ins onto an insert of the selected track, found by name with ui.popUpFind, which reads the insert menu one
# submenu at a time and folds "plugin" and "plug-in", so it works before and after Pro Tools 2024.10 and with any
# Organize Plugin Menus setting. A mono track lists (mono) plug-ins and a stereo track (stereo) ones.
def insert_script(plugin_expr):
    return f"""
const plugin = String({plugin_expr}).trim();
if (!plugin) throw new Error("Name the plug-in to insert, such as EQ3 7-Band.");
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
const wanted = String(input.slot || "First free");
const slot = wanted === "First free"
  ? ["A", "B", "C", "D", "E"].find((s) => track.buttons.whoseTitle.is("Insert Assignment " + s).first.value.value === "unassigned")
  : wanted;
if (!slot) throw new Error("Inserts A to E are all used on " + track.normalizedTrackName + ".");
const selector = track.buttons.whoseTitle.is("Insert selector " + slot).first;
// Finds it by name in the insert menu, however Pro Tools arranges it (Flat List, Category, Manufacturer or both),
// under plugin, multichannel plugin or multi-mono plugin for the track's width.
const path = await action("ui.popUpFind", selector._p({{ name: plugin, replace: input.replace === true }}));
log("Inserted " + path[path.length - 1] + " on insert " + slot + ".");
"""

INSERT_HELP = ("Finds the plug-in by name wherever your insert menu keeps it, by category, by maker or in a flat list. "
               "The track must be on screen with Inserts A-E shown in the Edit window. A plug-in already on a chosen "
               "insert stays unless Replace is on.")
for pid, name, plugin in [("pt-insert-eq3", "Insert EQ3", "EQ3 7-Band"),
                          ("pt-insert-dyn3", "Insert Dyn3 compressor", "Dyn3 Compressor/Limiter")]:
    pro_tools.append(cmd(pid, name, [], tags=["mixing"],
        desc=f"Puts {plugin} on the first free insert, A to E, of the selected track. " + INSERT_HELP,
        script=insert_script(repr(plugin).replace("'", '"')), version=3))

# Buffer size: Setup > Playback Engine, its H/W Buffer Size pop-up, then OK (Avid's Reference Guide 2025.10). The pop-up
# is found by its value ending in Samples, as scripts for it do, so a window laid out differently (HDX) or a size
# the interface doesn't offer stops the command before anything changes. The item titles ("1024 Samples") come
# from 2023 scripts and aren't checked on current versions.
pro_tools.append(cmd("pt-buffer-size", "Buffer size", [
        menu("Setup", "Playback Engine..."),
        {"action": "wait.window", "title": "Playback Engine", "timeoutMs": 5000},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "window": "Playback Engine", "value": "* Samples"}, "value": "{{size}} Samples"},
        click("button", "OK", window="Playback Engine")],
    tags=["tracking", "mixing"], version=1,
    desc="Sets the hardware buffer size in Setup > Playback Engine: small for tracking, so what you hear isn't late, large for "
         "mixing, so plug-ins have room. If the window doesn't show a size in samples, or not the one asked for, it stops with "
         "the window open and nothing changed.",
    inputs=[{"key": "size", "type": "choice", "prompt": "Buffer size in samples", "default": "1024",
             "options": ["32", "64", "128", "256", "512", "1024", "2048"]}],
    presets=[{"id": "tracking", "name": "Tracking buffer (64)", "inputs": {"size": "64"}},
             {"id": "mixing", "name": "Mixing buffer (1024)", "inputs": {"size": "1024"}}]))

# Tracks deck: Refresh reads the track names the Edit window shows into state; each name's key selects that track.
pro_tools.append(cmd("pt-track-names", "Refresh track names", [], tags=["mixing"],
    desc="Reads the names of the tracks shown in the Edit window, and which is selected, for the Tracks deck. Hidden tracks aren't "
         "listed. Run it again after adding, renaming, hiding or showing tracks.",
    script="""
const names = sf.ui.proTools.visibleTrackNames;
await state.set("protools.trackNames", names);
await state.set("protools.selectedTrack", sf.ui.proTools.selectedTrackNames[0] || "");
log(names.length === 1 ? "1 track." : `${names.length} tracks.`);
"""))
pro_tools.append(cmd("pt-select-track", "Select track", [], tags=["mixing"],
    desc="Selects a track by name by clicking its name in the Edit window, so it works in any Pro Tools version. The track must be "
         "on screen; Select track by name finds tracks that aren't, through Pro Tools Search.",
    inputs=[{"key": "track", "type": "text", "prompt": "Track name"}],
    script="""
const name = String(input.track || "").trim();
if (!name) throw new Error("Name the track.");
sf.ui.proTools.trackSelectByName({ names: [name] });
await state.set("protools.selectedTrack", name);
"""))

# Markers deck: Refresh reads Window > Memory Locations into state; each marker's key recalls it by number.
pro_tools.append(cmd("pt-marker-names", "Refresh markers", [], tags=["editing", "mixing"],
    desc="Reads the session's markers and memory locations from Window > Memory Locations, for the Markers deck: each gets a key "
         "with its name that goes to it. The window opens for a moment and closes again if it was closed. Run it again after "
         "adding or renaming markers. Not yet tried in Pro Tools.",
    script="""
const markers = proTools.markers();
await state.set("protools.markers", markers.map((m) => ({ title: m.name || `Location ${m.number}`, number: m.number })));
const selected = markers.find((m) => m.selected);
await state.set("protools.selectedMarker", selected ? selected.number : 0);
log(markers.length === 1 ? "1 marker." : `${markers.length} markers.`);
"""))

# Nudge: the Edit window's Grid/Nudge cluster. The time scale follows the value's format, then it's typed into the nudge field.
pro_tools.append(cmd("pt-choose-marker", "Go to marker by name", [], tags=["editing"],
    desc="Reads the session's markers from Window > Memory Locations, asks which one by name and goes to it. Not yet tried in Pro Tools.",
    script="""
const markers = proTools.markers();
await state.set("protools.markers", markers.map((m) => ({ title: m.name || `Location ${m.number}`, number: m.number })));
const marker = await choose("Go to which marker?", [], { fromState: "protools.markers" });
proTools.goToMarker(marker.number);
await state.set("protools.selectedMarker", marker.number);
"""))
for _id, _name, _delta, _word in [("pt-next-marker", "Next marker", 1, "after"), ("pt-previous-marker", "Previous marker", -1, "before")]:
    pro_tools.append(cmd(_id, _name, [], tags=["editing"],
        desc=f"Goes to the marker or memory location {_word} the current one, in number order, which Window > Memory Locations "
             "shows: the window opens for a moment and closes again if it was closed. Not yet tried in Pro Tools.",
        script=f"""
const to = proTools.stepMarker({_delta});
await state.set("protools.selectedMarker", to.number);
log(to.name || `Location ${{to.number}}`);
"""))

pro_tools.append(cmd("pt-set-nudge", "Set nudge", [], tags=["editing"],
    desc="Sets the nudge value in the Edit window's Grid/Nudge controls, which must be showing. The time scale follows how the "
         "value is written: 00:00:00:01.00 is Timecode, 0:00.100 is Min:Secs, 0|0|240 is Bars|Beats and a plain number is samples. "
         "Not yet tried in Pro Tools.",
    inputs=[{"key": "value", "type": "text", "prompt": "Nudge value", "default": "00:00:00:01.00"}],
    presets=[{"id": "frame", "name": "Nudge 1 frame", "inputs": {"value": "00:00:00:01.00"}},
             {"id": "second", "name": "Nudge 1 second", "inputs": {"value": "0:01.000"}},
             {"id": "100ms", "name": "Nudge 100 ms", "inputs": {"value": "0:00.100"}},
             {"id": "10ms", "name": "Nudge 10 ms", "inputs": {"value": "0:00.010"}}],
    script="""
await app("com.avid.ProTools").activate();
const now = proTools.setNudge(input.value);
log(`Nudge is ${now}`);
"""))

PT_PLUGINS = [("eq3", "EQ3 7-Band"), ("dyn3", "Dyn3 Compressor/Limiter"), ("channel-strip", "Channel Strip"),
              ("d-verb", "D-Verb"), ("mod-delay", "Mod Delay III"), ("trim", "Trim")]
# Key labels on the Plug-ins deck.
PT_PLUGIN_KEYS = {"eq3": "EQ3", "dyn3": "Dyn3", "channel-strip": "Channel Strip", "d-verb": "D-Verb", "mod-delay": "Mod Delay", "trim": "Trim"}
pro_tools.append(cmd("pt-insert-plugin", "Insert plug-in", [], tags=["mixing"],
    desc="Puts any plug-in on the selected track: the first free insert, A to E, or the one you choose. " + INSERT_HELP,
    inputs=[{"key": "plugin", "type": "text", "prompt": "Plug-in name", "default": "EQ3 7-Band"},
            {"key": "slot", "type": "choice", "prompt": "Insert", "default": "First free", "options": ["First free", "A", "B", "C", "D", "E"]},
            {"key": "replace", "type": "bool", "prompt": "Replace a plug-in already there", "default": False}],
    presets=[{"id": i, "name": n, "inputs": {"plugin": n}} for i, n in PT_PLUGINS],
    script=insert_script("input.plugin")))

# Copy inserts A-E by plug-in name from the first selected track (Track List order) to the other selected tracks,
# through the same menu search as Insert plug-in. Settings don't come along: Pro Tools carries them with Option-drag,
# Duplicate or track presets, whose dialogs haven't been probed yet. The plug-in's name is read from its selector.
pro_tools.append(cmd("pt-copy-inserts", "Copy inserts to selected tracks", [], tags=["mixing"],
    desc="Puts the plug-ins on inserts A to E of the first selected track onto the same inserts of the other selected "
         "tracks, by name. Their settings aren't copied. The tracks must be on screen with Inserts A-E shown in the Edit "
         "window. A plug-in already on a target insert stays unless Replace is on. Not yet tried in Pro Tools.",
    inputs=[{"key": "replace", "type": "bool", "prompt": "Replace plug-ins already there", "default": False}],
    script="""
const pt = sf.ui.proTools;
const names = pt.selectedTrackNames;
if (names.length < 2) throw new Error("Select the track to copy from first, then the tracks to copy to.");
const from = pt.trackGetByName({ name: names[0] }).track;
if (!from) throw new Error(names[0] + " isn't on screen. Scroll to it first.");
const slots = ["A", "B", "C", "D", "E"].map((s) => {
  const state = from.buttons.whoseTitle.is("Insert Assignment " + s).first.value.value;
  const name = from.buttons.whoseTitle.is("Insert selector " + s).first.value.value.trim();
  return { slot: s, name: state === "unassigned" ? "" : name };
}).filter((x) => x.name);
if (!slots.length) throw new Error(names[0] + " has no plug-ins on inserts A to E.");
let copied = 0;
for (const name of names.slice(1)) {
  const to = pt.trackGetByName({ name }).track;
  if (!to) { log(name + " isn't on screen, so it was skipped."); continue; }
  for (const { slot, name: plugin } of slots) {
    const busy = to.buttons.whoseTitle.is("Insert Assignment " + slot).first.value.value !== "unassigned";
    if (busy && input.replace !== true) { log(name + " already has a plug-in on insert " + slot + "; left as it is."); continue; }
    await action("ui.popUpFind", to.buttons.whoseTitle.is("Insert selector " + slot).first._p({ name: plugin, replace: input.replace === true }));
    copied += 1;
  }
}
log("Copied " + copied + " insert" + (copied === 1 ? "" : "s") + " from " + names[0] + ".");
"""))

# Freeze is one Track menu item that reads Freeze or Unfreeze for the selected tracks (Reference Guide 2025.10,
# p. 1323), so the script chooses whichever is there and enabled.
pro_tools.append(cmd("pt-freeze", "Freeze or unfreeze tracks", [], tags=["mixing"],
    desc="Freezes the selected tracks with Track > Freeze, or unfreezes them if they're frozen. Not yet tried in Pro Tools.",
    script="""
const pt = sf.ui.proTools;
for (const name of ["Freeze", "Unfreeze"]) {
  const item = pt.getMenuItem("Track", name);
  if (item.exists && item.isEnabled) { item.elementClick(); log("Chose Track > " + name + "."); return; }
}
throw new Error("Track > Freeze is greyed out. Select the tracks to freeze first.");
"""))

# Commit or Freeze Up To This Insert: right-click the insert, then choose the item (Reference Guide 2025.10, pp. 1321
# and 1325). Which control takes the right-click hasn't been probed, so the assignment button is tried, then the selector.
def up_to_insert(item):
    return """
const n = Number(input.insert);
if (!(n >= 1 && n <= 10)) throw new Error("Choose an insert from 1 to 10.");
const slot = "ABCDEFGHIJ"[n - 1];
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
for (const title of ["Insert Assignment " + slot, "Insert selector " + slot]) {
  try {
    track.buttons.whoseTitle.is(title).first.popupMenuSelect({ isRightClick: true, menuPath: ["%s"] });
    log("Chose %s on insert " + n + " of " + track.name + ".");
    return;
  } catch (e) {}
}
throw new Error("Couldn't find %s on insert " + n + ". It needs a plug-in on that insert, with Inserts " + (n <= 5 ? "A-E" : "F-J") + " shown in the Edit window.");
""" % (item, item, item)

UP_TO_INPUTS = [{"key": "insert", "type": "number", "prompt": "Insert (1 to 10)", "default": 1}]
pro_tools.append(cmd("pt-commit-up-to-insert", "Commit up to insert", [], tags=["mixing"],
    desc="Commits the selected track up to an insert, 1 to 10, with Commit Up To This Insert on that insert's menu. "
         "Pro Tools then opens Commit Tracks, with your last settings. The track must be on screen with that insert's row "
         "shown in the Edit window. Not yet tried in Pro Tools.",
    inputs=UP_TO_INPUTS, presets=[{"id": str(n), "name": f"Up to insert {n}", "inputs": {"insert": n}} for n in range(1, 6)],
    script=up_to_insert("Commit Up To This Insert")))
pro_tools.append(cmd("pt-freeze-up-to-insert", "Freeze up to insert", [], tags=["mixing"],
    desc="Freezes the selected track up to an insert, 1 to 10, with Freeze Up To This Insert on that insert's menu; the "
         "inserts after it stay live. The track must be on screen with that insert's row shown in the Edit window. "
         "Not yet tried in Pro Tools.",
    inputs=UP_TO_INPUTS, presets=[{"id": str(n), "name": f"Up to insert {n}", "inputs": {"insert": n}} for n in range(1, 6)],
    script=up_to_insert("Freeze Up To This Insert")))

# Commit with the Commit Tracks window's settings filled in (Reference Guide 2025.10, pp. 1319-1321; titles as SoundFlow
# scripts find them, forum -5020). Its two pop-ups have no description, so they're told apart by order.
COMMIT_BOXES = [("consolidate", "Consolidate Clips", "Consolidate clips", False), ("volumeMute", "Volume and Mute", "Render volume and mute automation", False),
                ("pan", "Pan", "Render pan automation", False), ("sends", "Sends", "Copy sends", True),
                ("groups", "Group Assignments", "Copy group assignments", True), ("insertAfter", "Insert After Last Selected Track", "Insert after the last selected track", True),
                ("offline", "Offline", "Commit offline", False)]
pro_tools.append(cmd("pt-commit-settings", "Commit with settings", [], tags=["mixing"],
    desc="Commits the selected tracks or the edit selection with the Commit Tracks settings you choose, then clicks OK. "
         "Source Tracks set to Delete removes the originals. Not yet tried in Pro Tools.",
    inputs=[{"key": "commit", "type": "choice", "prompt": "Commit", "default": "Selected Tracks", "options": ["Selected Tracks", "Edit Selection"]},
            {"key": "source", "type": "choice", "prompt": "Source tracks", "default": "Hide and Make Inactive",
             "options": ["Hide and Make Inactive", "Make Inactive", "Delete", "Do Nothing"]}]
           + [{"key": k, "type": "bool", "prompt": prompt, "default": d} for k, _, prompt, d in COMMIT_BOXES],
    presets=[{"id": "hide", "name": "Commit and hide the source", "inputs": {"source": "Hide and Make Inactive"}},
             {"id": "keep", "name": "Commit and keep the source", "inputs": {"source": "Do Nothing"}},
             {"id": "selection", "name": "Commit the edit selection", "inputs": {"commit": "Edit Selection", "consolidate": True}}],
    script="""
const pt = sf.ui.proTools;
const item = pt.getMenuItem("Track", "Commit...");
if (!item.exists || !item.isEnabled) throw new Error("Track > Commit is greyed out. Select the tracks to commit first.");
item.elementClick();
const win = pt.windows.whoseTitle.is("Commit Tracks").first;
win.elementWaitFor({ timeout: 3000 });
const pops = win.popupButtons.allItems;
if (pops.length < 2) throw new Error("Commit Tracks didn't show its Commit and Source Tracks menus.");
pops[0].popupMenuSelect({ menuPath: [input.commit] });
pops[1].popupMenuSelect({ menuPath: [input.source] });
const boxes = %s;
for (const [key, title] of boxes) {
  const box = win.checkBoxes.whoseTitle.is(title).first;
  if (!box.exists) { log(title + " isn't in this Commit Tracks window, so it was left as it is."); continue; }
  box.checkboxSet({ targetValue: input[key] === true ? "Enable" : "Disable" });
}
win.buttons.whoseTitle.is("OK").first.elementClick();
log("Committed with " + input.commit + ", source tracks: " + input.source + ".");
""" % json.dumps([[k, title] for k, title, _, _ in COMMIT_BOXES])))

# Bypass insert 1-10 on the selected track: Command-click on an insert toggles its bypass.
pro_tools.append(cmd("pt-bypass-insert", "Bypass insert", [], tags=["mixing"],
    desc="Turns bypass on or off for an insert, 1 to 10, on the selected track. The track must be on screen with that insert's row (A-E or F-J) shown in the Edit window.",
    inputs=[{"key": "insert", "type": "number", "prompt": "Insert (1 to 10)", "default": 1}],
    presets=[{"id": str(n), "name": f"Insert {n}", "inputs": {"insert": n}} for n in range(1, 11)],
    script="""
const n = Number(input.insert);
if (!(n >= 1 && n <= 10)) throw new Error("Choose an insert from 1 to 10.");
const slot = "ABCDEFGHIJ"[n - 1];
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
track.buttons.whoseTitle.is("Insert Assignment " + slot).first.mouseClickElement({ isCommand: true });
"""))

# Memory locations: period, the number and period on the numeric keypad recall one.
pro_tools.append(cmd("pt-memory-location", "Go to memory location", [], tags=["editing", "mixing"],
    desc="Recalls a memory location by number, as typing period, the number and period on the numeric keypad does.",
    inputs=[{"key": "location", "type": "number", "prompt": "Memory location number", "default": 1}],
    presets=[{"id": str(n), "name": f"Location {n}", "inputs": {"location": n}} for n in range(1, 10)],
    script="""
const n = String(input.location).trim();
if (!/^[0-9]{1,5}$/.test(n)) throw new Error("A memory location is a number, such as 3.");
const pt = app("com.avid.ProTools");
await pt.press("num.");
for (const digit of n) await pt.press("num" + digit);
await pt.press("num.");
"""))

# Session housekeeping: Avid's Pro Tools Shortcuts guide 2025.10 (Mac column), Track, Window, Clip List and Edit
# sections. Window > Hide All Floating Windows is a menu path, so a different title stops the step rather than
# pressing keys. Clearing unused clips stops at Pro Tools' Clear dialog: its buttons aren't checked yet, so you choose.
AVID_SRC = "From Avid's Pro Tools Shortcuts guide 2025.10."
pro_tools += [
    # Hide All Floating Windows is a toggle: choosing it again shows them, so only choose it when it's off.
    cmd("pt-hide-floating", "Hide floating windows", [{"action": "flow.if", "condition": {"not": {"action": "menu.isChecked", "path": ["Window", "Hide All Floating Windows"]}},
                                                      "then": [menu("Window", "Hide All Floating Windows")]}], tags=["mixing", "editing"],
        desc="Hides plug-in and other floating windows with Window > Hide All Floating Windows. Does nothing if they're already hidden; "
             "choose the menu item again to show them."),
    cmd("pt-move-to-folder", "Move to new folder", [key("cmd+alt+shift+n")], tags=["mixing", "editing"],
        desc="Opens Track > Move To New Folder for the selected tracks, where you pick Basic or Routing Folder, name it and click Create. " + AVID_SRC),
    cmd("pt-scroll-to-track", "Scroll to track", [key("cmd+alt+f")], tags=["mixing", "editing"],
        desc="Opens Scroll to Track, where you type a track's number or name. " + AVID_SRC),
    cmd("pt-commit", "Commit track", [key("alt+shift+c")], tags=["mixing"],
        desc="Commits the selected tracks, opening Pro Tools' Commit dialog first. " + AVID_SRC),
    cmd("pt-batch-rename-clips", "Rename clips", [key("ctrl+shift+r")], tags=["editing"],
        desc="Opens Batch Clip Rename for the selected clips, where Numbering adds 1, 2, 3 to their names. " + AVID_SRC),
    cmd("pt-select-unused-clips", "Select unused clips", [key("cmd+shift+u")], tags=["editing", "delivery"],
        desc="Selects the clips in the Clip List that aren't used on any track. Clear (Cmd+Shift+B) then asks whether to "
             "remove them from the session or delete their files, so nothing goes without you choosing. " + AVID_SRC),
    cmd("pt-clear-clip-gain", "Clear clip gain", [key("ctrl+shift+b")], tags=["editing", "mixing"], destructive=True,
        desc="Resets clip gain to 0 dB on the selected clips, removing any clip gain line. Marked destructive, so SonicFlow "
             "saves first when undo safety is on; Pro Tools' Undo also reverses it. " + AVID_SRC),
]
pro_tools.append(cmd("pt-window-config", "Window layout", [], tags=["mixing", "editing"],
    desc="Recalls a window configuration by number, as typing period, the number and asterisk on the numeric keypad does. "
         "Save one first in Window > Configurations. " + AVID_SRC,
    inputs=[{"key": "layout", "type": "number", "prompt": "Window configuration number", "default": 1}],
    presets=[{"id": str(n), "name": f"Layout {n}", "inputs": {"layout": n}} for n in range(1, 6)],
    script="""
const n = String(input.layout).trim();
if (!/^[0-9]{1,2}$/.test(n) || Number(n) < 1) throw new Error("A window configuration is a number from 1 to 99.");
const pt = app("com.avid.ProTools");
await pt.press("num.");
for (const digit of n) await pt.press("num" + digit);
await pt.press("num*");
"""))

# Window configurations by name: Window > Configurations lists saved ones as "N: Name" (round 17 research, from
# Avid's guide and the SoundFlow forum). A wildcard matches the number and any mark Pro Tools puts on the active one.
# "New Configuration" may end in "...", so it's matched with a wildcard too. Not yet tried in Pro Tools.
WINCONF_SRC = "From Avid's Pro Tools Reference Guide 2025.10. Not yet tried in Pro Tools."
pro_tools += [
    cmd("pt-window-config-by-name", "Window layout by name", [menu("Window", "Configurations", "*: {{name}}")], tags=["mixing", "editing"],
        inputs=[{"key": "name", "type": "text", "prompt": "Window configuration name", "default": "Mix"}],
        desc="Recalls a window configuration by its name, from Window > Configurations, where saved ones are listed as number: name. "
             "No numeric keypad needed. " + WINCONF_SRC),
    cmd("pt-window-config-list", "Window configuration list", [key("cmd+alt+j")], tags=["mixing", "editing"],
        desc="Opens the Window Configuration List, where you recall, rename and arrange saved layouts. " + WINCONF_SRC),
    cmd("pt-window-config-new", "New window configuration", [menu("Window", "Configurations", "New Configuration*")], tags=["mixing", "editing"],
        desc="Saves the current window layout as a new configuration, in Pro Tools' New Window Configuration dialog. " + WINCONF_SRC),
    cmd("pt-window-config-update", "Update window configuration", [menu("Window", "Configurations", "Update Active Configuration")], tags=["mixing", "editing"],
        desc="Saves the current window layout into the configuration you last recalled. " + WINCONF_SRC),
]

# Edit modes, tools, track height and track view: Avid's Pro Tools Shortcuts guide 2025.10 (Mac column),
# pages 24, 25, 28 and 37. The guide's computer-keyboard alternatives are used instead of F1-F10, so they
# work whatever the Mac's function-key setting is. See docs/research/daw-shortcuts.md.
GUIDE = "From Avid's Pro Tools Shortcuts guide."
pro_tools += [
    cmd("pt-mode-shuffle", "Shuffle mode", [key("opt+1")], tags=["editing"], desc="Edit mode: Shuffle. Clips close up when you move or remove one. " + GUIDE),
    cmd("pt-mode-slip", "Slip mode", [key("opt+2")], tags=["editing"], desc="Edit mode: Slip. Clips move freely. " + GUIDE),
    cmd("pt-mode-spot", "Spot mode", [key("opt+3")], tags=["editing"], desc="Edit mode: Spot. Clicking a clip asks where to put it. " + GUIDE),
    cmd("pt-mode-grid", "Grid mode", [key("opt+4")], tags=["editing"], desc="Edit mode: Grid. Clips and selections snap to the grid. " + GUIDE),
    cmd("pt-tool-zoomer", "Zoomer tool", [key("cmd+1")], tags=["editing"], desc=GUIDE),
    cmd("pt-tool-trim", "Trim tool", [key("cmd+2")], tags=["editing"], desc=GUIDE),
    cmd("pt-tool-selector", "Selector tool", [key("cmd+3")], tags=["editing"], desc=GUIDE),
    cmd("pt-tool-grabber", "Grabber tool", [key("cmd+4")], tags=["editing"], desc=GUIDE),
    cmd("pt-tool-scrubber", "Scrubber tool", [key("cmd+5")], tags=["editing"], desc=GUIDE),
    cmd("pt-tool-pencil", "Pencil tool", [key("cmd+6")], tags=["editing"], desc=GUIDE),
    cmd("pt-tool-smart", "Smart tool", [key("cmd+7")], tags=["editing"], desc=GUIDE),
    cmd("pt-track-taller", "Track taller", [key("ctrl+up")], tags=["editing", "mixing"],
        desc="Makes the tracks with the Edit cursor or selection taller. macOS uses Control-Up for Mission Control; turn that off in System Settings > Keyboard > Keyboard Shortcuts, as Avid's guide says."),
    cmd("pt-track-shorter", "Track shorter", [key("ctrl+down")], tags=["editing", "mixing"],
        desc="Makes the tracks with the Edit cursor or selection shorter. macOS uses Control-Down for App Exposé; turn that off in System Settings > Keyboard > Keyboard Shortcuts, as Avid's guide says."),
    cmd("pt-track-view-next", "Next track view", [key("ctrl+cmd+right")], tags=["editing", "mixing"],
        desc="Shows the next view (waveform, volume, pan and so on) on the selected tracks. " + GUIDE),
    cmd("pt-track-view-previous", "Previous track view", [key("ctrl+cmd+left")], tags=["editing", "mixing"],
        desc="Shows the previous view on the selected tracks. " + GUIDE),
]

pt_fixes = [{"app": PT, "versions": "<2024.10", "from": f"{w}plugin", "to": f"{w}plug-in",
             "note": "Pro Tools before 2024.10 spells it plug-in"} for w in ["", "multichannel ", "multi-mono "]]

# SF Symbols for starter deck keys, by label. Names from SF Symbols 1 to 3, so they draw on macOS 14.
# Lint checks deck icons in packs against Engine/SFSymbols.swift, which lists every name used here.
ICONS = {
    "Save as next version": "square.and.arrow.down",
    **{f"Screenset {n}": "rectangle.3.group" for n in range(1, 6)},
    "Hide floating windows": "macwindow.on.rectangle", "Move to new folder": "folder", "Scroll to track": "arrow.down",
    "Commit track": "square.stack", "Commit up to insert": "square.stack.3d.down.right", "Freeze up to insert": "snowflake", "Commit with settings": "slider.horizontal.3", "Rename clips": "pencil", "Layout 1": "rectangle.3.group", "Layout 2": "rectangle.3.group",
    "Layout 3": "rectangle.3.group", "Layout 4": "rectangle.3.group", "Memory Locations": "flag",
    "Select unused clips": "checkmark", "Clear clip gain": "xmark.circle",
    "EQ3": "slider.horizontal.3", "Dyn3": "waveform.path", "Channel Strip": "slider.vertical.3",
    "D-Verb": "waveform.circle", "Mod Delay": "repeat", "Trim": "speaker.wave.2",
    "Channel EQ": "slider.horizontal.3", "Compressor": "waveform.path", "ChromaVerb": "waveform.circle", "Tape Delay": "repeat",
    "Limiter": "speaker.wave.3", "Gain": "speaker.wave.2", "EQ Eight": "slider.horizontal.3", "Glue Compressor": "waveform.path",
    "Reverb": "waveform.circle", "Delay": "repeat", "Utility": "slider.vertical.3",
    "Add locator": "flag", "Marker": "flag", "Add send": "arrow.turn.down.right", "Alt versions": "square.on.square",
    "Arrangement record": "record.circle", "Record": "record.circle", "Record arm selected": "record.circle", "Record enable track": "record.circle",
    "Bounce project": "square.and.arrow.down", "Bounce regions in place": "arrow.down.doc", "Bounce track in place": "arrow.down.doc",
    "Click off": "metronome", "Click on or off": "metronome", "Metronome on or off": "metronome", "Count-in on or off": "timer",
    "Color palette": "paintpalette", "Consolidate": "rectangle.compress.vertical", "Consolidate clip": "rectangle.compress.vertical",
    "Create track stack": "square.stack.3d.up", "Cycle on or off": "repeat", "Loop on": "repeat", "Loop selection": "repeat",
    "Duplicate": "plus.square.on.square", "Duplicate selection": "plus.square.on.square", "Duplicate track": "plus.square.on.square",
    "Fade selection": "line.diagonal", "Grabber tool": "hand.raised", "Grid mode": "grid", "Heal separation": "bandage",
    "Import audio": "square.and.arrow.down.on.square", "Import session data": "square.and.arrow.down.on.square",
    "Input monitor selected": "headphones", "Insert MIDI track": "pianokeys", "New instrument track": "pianokeys",
    "Insert audio track": "waveform", "New audio track": "waveform", "Join regions": "link",
    "Mix or Edit window": "rectangle.2.swap", "Session or Arrangement": "rectangle.2.swap",
    "Mute clip": "speaker.slash", "Mute selected track": "speaker.slash", "Mute selected tracks": "speaker.slash",
    "New playlist": "list.bullet", "New stereo aux": "arrow.triangle.branch", "Route to bus": "arrow.triangle.branch", "New vocal track": "mic",
    "Next track view": "chevron.right", "Previous track view": "chevron.left", "Normalize region gain": "speaker.wave.3",
    "Play or stop": "playpause", "Print mix": "square.and.arrow.up", "Print stems": "square.stack", "Quantize": "squareshape.split.2x2",
    "Quick punch": "bolt", "Save Live Set": "square.and.arrow.down", "Save project": "square.and.arrow.down", "Save session": "square.and.arrow.down",
    "Save copy": "doc.on.doc", "Selector tool": "character.cursor.ibeam", "Send to RX": "wand.and.stars",
    "Separate clip": "scissors", "Split at playhead": "scissors", "Split clip": "scissors", "Show editors": "square.and.pencil",
    "Show mixer": "slider.vertical.3", "Shuffle mode": "shuffle", "Slip mode": "arrow.left.and.right", "Smart tool": "cursorarrow.rays",
    "Solo selected track": "s.circle", "Solo selected tracks": "s.circle", "Spot mode": "scope", "Strip silence": "waveform.path",
    "Track shorter": "arrow.down.right.and.arrow.up.left", "Track taller": "arrow.up.left.and.arrow.down.right", "Trim tool": "crop",
    "Undo": "arrow.uturn.backward",
    **{f"Open insert {n}": f"{n}.square" for n in range(1, 11)},
}
# Logic Pro starter 1.2 keys.
ICONS.update({'Play from selection': 'play', 'Go to beginning': 'backward.end.fill', 'Set cycle to selection': 'repeat', 'Autopunch on or off': 'record.circle', 'Previous marker': 'chevron.left', 'Next marker': 'chevron.right', 'Marker from selection': 'flag', 'Rename marker': 'pencil', 'Open or close take folder': 'folder', 'Flatten take folder': 'square.stack', 'New track alternative': 'plus.square.on.square', 'Duplicate track alternative': 'square.on.square', 'Flex on or off': 'waveform', 'Crop outside locators': 'crop', 'Automation off or read': 'eye', 'Groups on or off': 'link', 'Copy channel strip setting': 'doc.on.doc', 'Next channel strip setting': 'chevron.right', 'Previous channel strip setting': 'chevron.left', 'Clear or recall solo': 'headphones', 'Rewind': 'backward.fill', 'Forward': 'forward.fill', 'Go to left locator': 'arrow.left.to.line', 'Go to right locator': 'arrow.right.to.line', 'Capture as recording': 'clock.arrow.circlepath', 'Quick swipe comping': 'hand.draw', 'Previous take': 'chevron.up', 'Next take': 'chevron.down', 'Flatten and merge takes': 'square.stack.3d.down.right', 'Next track alternative': 'arrow.up', 'Previous track alternative': 'arrow.down', 'Convert to new audio files': 'waveform.badge.plus', 'Remove overlaps': 'rectangle.split.3x1', 'Default crossfade': 'arrow.left.arrow.right', 'Show automation': 'point.topleft.down.curvedto.point.bottomright.up', 'Automation latch or read': 'pencil.and.outline', 'Create group': 'rectangle.3.group', 'Paste channel strip setting': 'doc.on.clipboard', 'Unmute all': 'speaker.wave.2', 'Input monitoring': 'ear', 'Show plug-in windows': 'macwindow.on.rectangle', 'Track on or off': 'power'})

# Keys that show app state read by the pack's state watches. The first matching rule wins, so a running
# command still shows as running.
APP_STATE = {
    "Loop on": {"key": "protools.loop", "equals": True, "label": "Loop is on", "color": "#1F3B35", "textColor": "#4FD1B5"},
    "Loop playback on or off (SDK)": {"key": "protools.loop", "equals": True, "label": "Loop is on", "color": "#1F3B35", "textColor": "#4FD1B5"},
    "Click off": {"key": "protools.click", "equals": True, "label": "Click is on", "color": "#3A2E12", "textColor": "#F2B84B"},
}

def relabel(d, names, icons={}):
    for b in d["buttons"]:
        if b["label"] in icons: b["icon"] = "sf:" + icons[b["label"]]
        b["label"] = names.get(b["label"], b["label"])
    return d

def deck(id, name, labels, rows=3, columns=4, parent=None, commands=None, app=PT, default=False):
    lookup = {c["name"]: c["id"] for c in (commands or pro_tools)}
    buttons = []
    for i, l in enumerate(labels):
        if l is None: continue
        b = {"id": f"{id}-{i}", "position": i, "label": l, "stateRules": []}
        if l in ICONS: b["icon"] = "sf:" + ICONS[l]
        if l in lookup:
            b["commandID"] = lookup[l]
            b["stateRules"] = [{"key": f"command.{lookup[l]}.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5"}]
            if app == PT and l in APP_STATE: b["stateRules"].append(dict(APP_STATE[l]))
        buttons.append(b)
    d = {"schemaVersion": 1, "id": id, "name": name, "rows": rows, "columns": columns, "app": app, "buttons": buttons}
    if parent: d["parentID"] = parent
    if default: d["isAppDefault"] = True
    return d

def dials(d, specs):
    d["dials"] = [{"index": i, "label": label, **({"left": left} if left else {}), **({"right": right} if right else {}), **({"press": press} if press else {})}
                  for i, (label, left, right, press) in enumerate(specs)]
    return d

decks = [
    ("1-tracking", deck("pt-tracking", "Tracking", ["New vocal track", "New stereo aux", "Record arm selected", "Quick punch",
                                                     "New playlist", "Loop on", "Click off", "Marker",
                                                     "Input monitor selected", "Solo selected tracks", "Mute selected tracks", "Play or stop"])),
    ("2-editing", deck("pt-editing", "Editing", ["Strip silence", "Consolidate clip", "Fade selection", "Marker",
                                                  "Separate clip", "Heal separation", "Duplicate selection", "Mute clip",
                                                  "New playlist", "Loop on", "Send to RX", "Undo"])),
    ("3-mixing", deck("pt-mixing", "Mixing", ["Print mix", "Print stems", "Alt versions", "Route to bus",
                                               "Color palette", "Add send", "Loop on", "Click off",
                                               "Marker", "Send to RX", "Save copy", "Play or stop"])),
    ("5-stream-deck-plus", dials(deck("pt-plus", "Stream Deck +", ["Play or stop", "Record arm selected", "Loop on", "Marker",
                                                                 "Separate clip", "Undo", "Save session", "Mix or Edit window"], rows=2, columns=4),
        [("Zoom", "pt-zoom-out", "pt-zoom-in", None), ("Nudge", "pt-nudge-earlier", "pt-nudge-later", None),
         ("Clip gain", "pt-clip-gain-down", "pt-clip-gain-up", None), ("Clip edges", "pt-previous-edge", "pt-next-edge", None)])),
    ("7-tools", deck("pt-tools", "Tools", ["Shuffle mode", "Slip mode", "Spot mode", "Grid mode",
                                          "Smart tool", "Selector tool", "Grabber tool", "Trim tool",
                                          "Previous track view", "Next track view", "Track shorter", "Track taller"])),
    ("6-inserts", deck("pt-inserts", "Inserts", [f"Open insert {n}" for n in range(1, 11)], rows=2, columns=5)),
    # For the Stream Deck Pedal: left, middle and right pedal, hands-free while tracking.
    ("8-pedal", deck("pt-pedal", "Pedal", ["Play or stop", "Quick punch", "Marker"], rows=1, columns=3)),
    ("9-session", deck("pt-session", "Session", ["Hide floating windows", "Move to new folder", "Scroll to track", "Commit track",
                                                  "Layout 1", "Layout 2", "Layout 3", "Layout 4",
                                                  "Rename clips", "Select unused clips", "Clear clip gain", "Memory Locations"],
        commands=pro_tools + [{"name": f"Layout {n}", "id": f"pt-window-config#{n}"} for n in range(1, 5)])),
    # Insert plug-in's presets, each found by name in the insert menu.
    ("9b-plugins", deck("pt-plugins", "Plug-ins", list(PT_PLUGIN_KEYS.values()), rows=2, columns=3,
        commands=pro_tools + [{"name": PT_PLUGIN_KEYS[i], "id": f"pt-insert-plugin#{i}"} for i, _ in PT_PLUGINS])),
    # A key for each track the Edit window shows, by name, lit while it's selected. Refresh reads the names again.
    ("9c-tracks", dict(relabel(deck("pt-tracks", "Tracks", ["Refresh track names"], rows=3, columns=5), {"Refresh track names": "Refresh"}, {"Refresh track names": "arrow.clockwise"}),
        list={"stateKey": "protools.trackNames", "commandID": "pt-select-track", "icon": "sf:music.note.list",
              "inputs": {"track": "{{itemTitle}}"}, "emptyLabel": "No tracks yet: press Refresh",
              "selectedKey": "protools.selectedTrack", "selectedValue": "{{itemTitle}}"})),
    # A key for each marker or memory location, by name, that goes to it. Refresh reads them again.
    ("9d-markers", dict(relabel(deck("pt-markers", "Markers", ["Refresh markers", "Marker", "Memory Locations", "Previous marker", "Next marker"], rows=3, columns=5),
                                {"Refresh markers": "Refresh", "Marker": "Add marker", "Memory Locations": "Window", "Previous marker": "Previous", "Next marker": "Next"},
                                {"Refresh markers": "arrow.clockwise", "Previous marker": "chevron.left", "Next marker": "chevron.right"}),
        list={"stateKey": "protools.markers", "commandID": "pt-memory-location", "icon": "sf:flag",
              "inputs": {"location": "{{number}}"}, "emptyLabel": "No markers yet: press Refresh",
              "selectedKey": "protools.selectedMarker", "selectedValue": "{{number}}"})),
    ("4-delivery", deck("pt-delivery", "Delivery", ["Print mix", "Print stems", "Alt versions", "Save copy",
                                                     "Save session", "Import audio", "Import session data", "Mix or Edit window",
                                                     "Save as next version", "Bounce queue", None, "Play or stop"])),
]

utilities = [
    cmd("util-session-folders", "Make session folders", [
        {"action": "input.prompt", "prompt": "Artist and song", "saveAs": "song"},
        {"action": "system.shell", "command": "mkdir -p \"$HOME/Sessions/{{song}}/\"{Audio,Bounces,Stems,Notes} && echo \"$HOME/Sessions/{{song}}\"", "saveAs": "folder"},
        {"action": "system.log", "message": "Made {{folder}}"}], app=None, tags=["setup"]),
    cmd("util-archive-bounces", "Archive today's bounces", [
        {"action": "files.list", "path": "~/Sessions/Bounces", "pattern": "*.wav", "saveAs": "files"},
        {"action": "flow.if", "condition": {"var": "files", "exists": True}, "then": [
            {"action": "files.zip", "path": "~/Sessions/Bounces", "to": "~/Sessions/Bounces archive.zip"}],
         "else": [{"action": "system.log", "message": "Nothing to archive."}]}], app=None, tags=["delivery"]),
    cmd("util-hello", "Say hello", [{"action": "system.log", "message": "Hello from {{room}}"}, {"action": "wait.time", "ms": 400}],
        app=None, tags=["test"], desc="A harmless command for checking that a surface or trigger works."),
    cmd("util-finder-test", "Open my home folder", [
            {"action": "app.activate", "app": "com.apple.finder"},
            {"action": "menu.click", "app": "com.apple.finder", "path": ["Go", "Home"]},
            {"action": "wait.time", "ms": 300},
            {"action": "system.log", "message": "SonicFlow clicked Finder's Go menu. Commands drive your DAW the same way."}],
        app="com.apple.finder", tags=["test"],
        desc="Clicks Go > Home in Finder, the same way commands click menus in your DAW. A safe first run that checks Accessibility permission."),
]

# Logic Pro: default key commands (U.S. preset) and menu items from Apple's Logic Pro User Guide, checked
# against both 11.2 and 13.0. Key commands only work while the Tracks area has focus.
def lk(id, name, k, tags, desc=None): return cmd(id, name, [key(k)], app=LOGIC, tags=tags, desc=desc)
logic = [
    lk("logic-new-tracks", "New tracks", "opt+cmd+n", ["tracking"], "Opens the New Tracks dialog."),
    lk("logic-new-audio-track", "New audio track", "opt+cmd+a", ["tracking"]),
    lk("logic-new-instrument-track", "New instrument track", "opt+cmd+s", ["tracking"]),
    lk("logic-duplicate-track", "Duplicate track", "cmd+d", ["tracking", "mixing"], "New track with the same settings."),
    lk("logic-record", "Record", "r", ["tracking", "transport"]),
    lk("logic-play-stop", "Play or stop", "space", ["transport"]),
    lk("logic-cycle", "Cycle on or off", "c", ["tracking", "editing"]),
    lk("logic-metronome", "Click on or off", "k", ["tracking"]),
    lk("logic-count-in", "Count-in on or off", "shift+k", ["tracking"]),
    lk("logic-record-enable", "Record enable track", "ctrl+r", ["tracking"]),
    lk("logic-solo", "Solo selected track", "s", ["tracking", "mixing"]),
    lk("logic-mute", "Mute selected track", "m", ["tracking", "mixing"]),
    lk("logic-marker", "Marker", "opt+'", ["editing"]),
    lk("logic-split", "Split at playhead", "cmd+t", ["editing"]),
    cmd("logic-join", "Join regions", [menu("Edit", "Bounce or Join", "Join")], app=LOGIC, tags=["editing"],
        desc="Logic 11 calls the submenu Bounce and Join. The pack's fixes.json handles that."),
    lk("logic-quantize", "Quantize", "q", ["editing"]),
    lk("logic-normalize", "Normalize region gain", "ctrl+opt+g", ["editing"]),
    lk("logic-track-stack", "Create track stack", "shift+cmd+d", ["mixing"]),
    lk("logic-bounce-regions", "Bounce regions in place", "ctrl+b", ["editing", "mixing"]),
    lk("logic-bounce-track", "Bounce track in place", "ctrl+cmd+b", ["mixing"]),
    lk("logic-bounce", "Bounce project", "cmd+b", ["delivery"], "Opens the Bounce dialog for the project or cycle area."),
    lk("logic-export-tracks", "Export all tracks", "shift+cmd+e", ["delivery"], "Exports every track as an audio file."),
    lk("logic-show-mixer", "Show mixer", "x", ["mixing"]),
    cmd("logic-mixer-window", "Open mixer window", [menu("Window", "Open Mixer")], app=LOGIC, tags=["mixing"]),
    lk("logic-show-editors", "Show editors", "e", ["editing"]),
    lk("logic-import-audio", "Import audio", "shift+cmd+i", ["tracking", "editing"]),
    lk("logic-save", "Save project", "cmd+s", ["delivery"]),
    save_next("logic-save-next-version", LOGIC, ["File", "Save As..."], "Saves the project under the next version's name, through File > Save As."),
    lk("logic-undo", "Undo", "cmd+z", ["editing"]),
]
logic_fixes = [{"app": LOGIC, "versions": "<12", "from": "Bounce or Join", "to": "Bounce and Join",
                "note": "Logic Pro 11 calls this submenu Bounce and Join"}]
# Logic Pro starter 1.2: Apple's default key commands (U.S. preset), from the Logic Pro User Guide's key
# command tables. Keys that differ between Apple's 11.2 and 13.0 tables, or that Apple gives to two
# commands, are left out. See docs/research/logic-key-commands.md.
APPLE = "From Apple's Logic Pro key commands (U.S. preset)."
OWN_KEY = "Presses the key your Logic has for it, or Apple's default if you never changed or carried over your keys."
def ak(id, name, k, tags, desc=None): return lk(id, name, k, tags, (desc + " " if desc else "") + APPLE)
logic += [
    ak("logic-play-from-selection", "Play from selection", "shift+space", ["transport"]),
    ak("logic-rewind", "Rewind", ",", ["transport"]),
    ak("logic-forward", "Forward", ".", ["transport"]),
    ak("logic-go-to-start", "Go to beginning", "return", ["transport"]),
    ak("logic-left-locator", "Go to left locator", "ctrl+shift+,", ["transport"]),
    ak("logic-right-locator", "Go to right locator", "ctrl+shift+.", ["transport"]),
    ak("logic-cycle-to-selection", "Set cycle to selection", "u", ["editing", "transport"], "Sets the cycle area to the selected regions and turns cycle on."),
    ak("logic-autopunch", "Autopunch on or off", "ctrl+opt+cmd+p", ["tracking"]),
    ak("logic-capture-recording", "Capture as recording", "shift+r", ["tracking"], "Keeps what you just played while Logic wasn't recording."),
    ak("logic-previous-marker", "Previous marker", "opt+,", ["editing", "transport"]),
    ak("logic-next-marker", "Next marker", "opt+.", ["editing", "transport"]),
    ak("logic-marker-from-selection", "Marker from selection", "opt+shift+'", ["editing"]),
    ak("logic-delete-marker", "Delete marker", "opt+delete", ["editing"]),
    ak("logic-rename-marker", "Rename marker", "shift+'", ["editing"]),
    ak("logic-unmute-all", "Unmute all", "ctrl+shift+m", ["mixing"]),
    cmd("logic-clear-solo", "Clear or recall solo", [dict(key("opt+s"), logicKey="1040")], app=LOGIC, tags=["mixing"], desc=OWN_KEY),
    ak("logic-input-monitoring", "Input monitoring", "ctrl+i", ["tracking"], "Turns input monitoring on or off for the selected track."),
    ak("logic-piano-roll", "Show piano roll", "p", ["editing"]),
    ak("logic-plugin-windows", "Show plug-in windows", "v", ["mixing"], "Shows or hides every open plug-in window."),
    ak("logic-audio-file-editor", "Show audio file editor", "w", ["editing"]),
    ak("logic-score-editor", "Show score editor", "n", ["editing"]),
    ak("logic-colors", "Show colors", "opt+c", ["editing", "mixing"]),
    ak("logic-settings", "Logic settings", "cmd+,", ["setup"]),
    ak("logic-project-settings", "Project settings", "opt+p", ["setup"]),
    ak("logic-key-commands", "Key commands", "opt+k", ["setup"], "Opens Key Command Assignments, to check or change these keys."),
    ak("logic-tempo-list", "Tempo list", "opt+shift+t", ["editing"]),
    ak("logic-show-automation", "Show automation", "a", ["mixing"]),
    ak("logic-automation-off-read", "Automation off or read", "ctrl+cmd+o", ["mixing"], "Toggles the selected tracks between Off and Read."),
    ak("logic-automation-latch-read", "Automation latch or read", "ctrl+cmd+a", ["mixing"], "Toggles the selected tracks between Latch and Read."),
    ak("logic-create-group", "Create group", "ctrl+cmd+g", ["mixing"], "Makes a group of the selected tracks."),
    ak("logic-groups-on-off", "Groups on or off", "shift+g", ["mixing"]),
    ak("logic-redo", "Redo", "shift+cmd+z", ["editing"]),
    ak("logic-copy-channel-strip", "Copy channel strip setting", "opt+cmd+c", ["mixing"]),
    ak("logic-paste-channel-strip", "Paste channel strip setting", "opt+cmd+v", ["mixing"]),
    ak("logic-next-channel-strip", "Next channel strip setting", "shift+]", ["mixing"]),
    ak("logic-previous-channel-strip", "Previous channel strip setting", "shift+[", ["mixing"]),
    ak("logic-new-midi-track", "New external MIDI track", "opt+cmd+x", ["tracking"]),
    ak("logic-new-track-duplicate", "New track with same content", "opt+shift+cmd+d", ["tracking"], "A new track with the selected track's settings and regions."),
    ak("logic-delete-track", "Delete track", "cmd+delete", ["editing"], "Deletes the selected tracks. Undo brings them back."),
    ak("logic-find-track", "Find track", "ctrl+cmd+t", ["editing", "mixing"], "Search and select a track by name."),
    ak("logic-rename-track", "Rename track", "shift+return", ["tracking", "editing"]),
    ak("logic-hide-selected", "Hide selected tracks", "ctrl+h", ["editing"]),
    ak("logic-hide-view", "Hidden tracks on or off", "h", ["editing"]),
    ak("logic-unhide-all", "Unhide all tracks", "ctrl+shift+h", ["editing"]),
    ak("logic-track-on-off", "Track on or off", "opt+m", ["mixing"], "Turns the selected track off to free the CPU, or back on."),
    cmd("logic-folder-stack", "Create folder stack", [dict(key("shift+cmd+h"), appVersions="<13"),
        dict(menu("Track", "Create Track Stack*"), appVersions=">=13"),
        {"action": "ui.click", "target": {"role": "radioButton", "label": "Folder stack"}, "appVersions": ">=13"},
        {"action": "ui.click", "target": {"role": "button", "label": "Create"}, "appVersions": ">=13"}], app=LOGIC, tags=["mixing"],
        desc="Uses the Track menu in Logic Pro 13, so it works whatever your keys are."),
    ak("logic-summing-stack", "Create summing stack", "shift+cmd+g", ["mixing"]),
    ak("logic-flatten-stack", "Flatten stack", "shift+cmd+u", ["mixing"]),
    ak("logic-open-stack", "Open track stack", "ctrl+cmd+right", ["editing", "mixing"]),
    ak("logic-close-stack", "Close track stack", "ctrl+cmd+left", ["editing", "mixing"]),
    ak("logic-waveform-taller", "Waveform zoom in", "cmd+=", ["editing"]),
    ak("logic-waveform-shorter", "Waveform zoom out", "cmd+-", ["editing"]),
    ak("logic-select-following", "Select all following", "shift+f", ["editing"]),
    ak("logic-select-in-locators", "Select inside locators", "shift+l", ["editing"]),
    ak("logic-split-at-locators", "Split at locators", "opt+cmd+t", ["editing"], "Splits regions at the locators or the marquee selection."),
    ak("logic-mute-regions", "Mute regions", "ctrl+m", ["editing"]),
    ak("logic-reverse", "Reverse on or off", "ctrl+shift+r", ["editing"]),
    ak("logic-dequantize", "Dequantize", "opt+cmd+q", ["editing"]),
    ak("logic-nudge-right", "Nudge right", "opt+right", ["editing"], "Moves the selection right by the nudge value."),
    ak("logic-nudge-left", "Nudge left", "opt+left", ["editing"], "Moves the selection left by the nudge value."),
    ak("logic-start-to-playhead", "Start to playhead", "cmd+[", ["editing"], "Moves the selected regions' start to the playhead."),
    ak("logic-end-to-playhead", "End to playhead", "cmd+]", ["editing"], "Moves the selected regions' end to the playhead."),
    ak("logic-move-to-playhead", "Move to playhead", ";", ["editing"]),
    ak("logic-snap", "Snap to grid on or off", "cmd+g", ["editing"]),
    ak("logic-shuffle-left", "Shuffle left", "opt+[", ["editing"]),
    ak("logic-shuffle-right", "Shuffle right", "opt+]", ["editing"]),
    ak("logic-remove-overlaps", "Remove overlaps", "\\", ["editing"]),
    ak("logic-crop-outside", "Crop outside locators", "cmd+\\", ["editing"]),
    ak("logic-crossfade", "Default crossfade", "ctrl+opt+x", ["editing"]),
    ak("logic-color-by-track", "Color regions by track", "opt+shift+c", ["editing"]),
    ak("logic-rename-regions", "Rename regions", "shift+n", ["editing"]),
    ak("logic-name-by-track", "Name regions by track", "opt+shift+n", ["editing"]),
    ak("logic-flex", "Flex on or off", "ctrl+f", ["editing"]),
    ak("logic-new-audio-files", "Convert to new audio files", "opt+cmd+f", ["editing"]),
    ak("logic-take-folder", "Open or close take folder", "opt+f", ["tracking", "editing"]),
    ak("logic-flatten-takes", "Flatten take folder", "opt+shift+u", ["editing"]),
    ak("logic-flatten-merge-takes", "Flatten and merge takes", "opt+u", ["editing"]),
    ak("logic-quick-swipe", "Quick swipe comping", "opt+q", ["editing"]),
    ak("logic-previous-take", "Previous take", "shift+cmd+up", ["tracking", "editing"]),
    ak("logic-next-take", "Next take", "shift+cmd+down", ["tracking", "editing"]),
    ak("logic-new-alternative", "New track alternative", "ctrl+opt+cmd+n", ["editing"]),
    ak("logic-duplicate-alternative", "Duplicate track alternative", "ctrl+opt+cmd+d", ["editing"]),
    ak("logic-next-alternative", "Next track alternative", "ctrl+opt+up", ["editing"]),
    ak("logic-previous-alternative", "Previous track alternative", "ctrl+opt+down", ["editing"]),
    # On 13.0.1 this key was Toggle Activation of All Tracks, which turns every track off.
    cmd("logic-time-signature", "Time signature change", [dict(key("ctrl+opt+shift+t"), appVersions="<13"),
        {"action": "flow.stop", "message": "In Logic Pro 13 this key can turn every track off instead. Add the change in the signature track (Track > Global Tracks).", "appVersions": ">=13"}],
        app=LOGIC, tags=["editing"], desc="Before Logic Pro 13. " + APPLE),
]

# Go to marker 1 to 19: Apple's keys are 1-9 on the numeric keypad, and Control with keypad 0-9 for 10-19.
# Buffer size: Logic Pro > Settings > Audio, the Devices tab's I/O Buffer Size pop-up, then Apply when it's offered, since
# Apple says Apply "reloads the audio driver with any adjustments made to settings in this window" (Logic Pro User
# Guide, Audio Devices settings). The tab's control type and whether Apply turns on are for the logic-audio-settings probe.
logic.append(cmd("logic-buffer-size", "Buffer size", [
        {"action": "flow.try", "steps": [menu("Logic Pro", "Settings", "Audio...")], "catch": [key("cmd+,")]},
        {"action": "wait.window", "title": "*", "timeoutMs": 3000},
        {"action": "wait.time", "ms": 400},
        {"action": "flow.try", "steps": [{"action": "ui.click", "target": {"label": "Devices"}}], "catch": []},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "I/O Buffer Size*"}, "value": "{{size}}"},
        {"action": "flow.try", "steps": [{"action": "ui.click", "target": {"role": "button", "label": "Apply"}}], "catch": []},
        {"action": "wait.time", "ms": 300},
        key("cmd+w")],
    app=LOGIC, tags=["tracking", "mixing", "setup"],
    desc="Sets the I/O buffer size in Settings > Audio > Devices: small for recording, so what you hear isn't late, large for "
         "mixing, so plug-ins have room. It clicks Apply when Logic offers it, then closes Settings. If the pop-up isn't "
         "found, or doesn't offer that size, it stops with Settings open and nothing changed.",
    inputs=[{"key": "size", "type": "choice", "prompt": "Buffer size in samples", "default": "1024",
             "options": ["32", "64", "128", "256", "512", "1024"]}],
    presets=[{"id": "tracking", "name": "Recording buffer (64)", "inputs": {"size": "64"}},
             {"id": "mixing", "name": "Mixing buffer (1024)", "inputs": {"size": "1024"}}]))

logic.append(cmd("logic-go-to-marker", "Go to marker", [], app=LOGIC, tags=["editing", "transport"],
    desc="Moves the playhead to marker 1 to 19 and sets the locators, using the numeric keypad keys Apple gives. " + APPLE,
    inputs=[{"key": "marker", "type": "number", "prompt": "Marker number (1 to 19)", "default": 1}],
    presets=[{"id": str(n), "name": f"Marker {n}", "inputs": {"marker": n}} for n in range(1, 10)],
    script="""
const n = Number(input.marker);
if (!(Number.isInteger(n) && n >= 1 && n <= 19)) throw new Error("Choose a marker from 1 to 19.");
await app("com.apple.logic10").press(n < 10 ? "num" + n : "ctrl+num" + (n - 10));
"""))

# Screensets: Apple's global key commands recall screenset 1 to 9 with the number keys, and 11 to 99 with Control and
# the first digit. https://support.apple.com/guide/logicpro/create-recall-and-switch-screensets-lgcp9bbbcb23/mac
logic.append(cmd("logic-screenset", "Screenset", [], app=LOGIC, tags=["editing", "mixing"],
    desc="Recalls screenset 1 to 9 with its number key, as Logic's global key commands do. Make a screenset first: arrange the windows, "
         "then choose it from the Screenset menu. " + APPLE,
    inputs=[{"key": "screenset", "type": "number", "prompt": "Screenset number (1 to 9)", "default": 1}],
    presets=[{"id": str(n), "name": f"Screenset {n}", "inputs": {"screenset": n}} for n in range(1, 6)],
    script="""
const n = Number(input.screenset);
if (!(Number.isInteger(n) && n >= 1 && n <= 9)) throw new Error("Choose a screenset from 1 to 9.");
await app("com.apple.logic10").press(String(n));
"""))

# Every track's automation mode at once: Control-Shift-Command with O, R, T or L.
logic.append(cmd("logic-all-automation", "Automation mode for all tracks", [], app=LOGIC, tags=["mixing"],
    desc="Sets every track's automation to Off, Read, Touch or Latch. " + APPLE,
    inputs=[{"key": "mode", "type": "choice", "prompt": "Automation mode", "default": "Read", "options": ["Off", "Read", "Touch", "Latch"]}],
    presets=[{"id": m.lower(), "name": m, "inputs": {"mode": m}} for m in ["Off", "Read", "Touch", "Latch"]],
    script="""
const keys = { Off: "o", Read: "r", Touch: "t", Latch: "l" };
const k = keys[String(input.mode)];
if (!k) throw new Error("Choose Off, Read, Touch or Latch.");
await app("com.apple.logic10").press("ctrl+shift+cmd+" + k);
"""))

# Nudge value: Control-Option with M, B, D, T, F, S, 1 or 0.
NUDGE = [("Bar", "m"), ("Beat", "b"), ("Division", "d"), ("Tick", "t"), ("Frame", "f"), ("Sample", "s"), ("1 ms", "1"), ("10 ms", "0")]
logic.append(cmd("logic-nudge-value", "Set nudge value", [], app=LOGIC, tags=["editing"],
    desc="Sets how far Nudge left and Nudge right move: a bar, beat, division, tick, SMPTE frame, sample, 1 ms or 10 ms. " + APPLE,
    inputs=[{"key": "value", "type": "choice", "prompt": "Nudge by", "default": "Beat", "options": [n for n, _ in NUDGE]}],
    presets=[{"id": n.lower().replace(" ", "-"), "name": f"Nudge by {n.lower()}" if " " not in n else f"Nudge by {n}", "inputs": {"value": n}} for n, _ in NUDGE],
    script="""
const keys = { "Bar": "m", "Beat": "b", "Division": "d", "Tick": "t", "Frame": "f", "Sample": "s", "1 ms": "1", "10 ms": "0" };
const k = keys[String(input.value)];
if (!k) throw new Error("Choose Bar, Beat, Division, Tick, Frame, Sample, 1 ms or 10 ms.");
await app("com.apple.logic10").press("ctrl+opt+" + k);
"""))

# Logic 11.1 and later: Mix > Search and Add Plug-in (Control-Command-P) adds a plug-in to the first free Audio Effect
# slot of the focused channel strip, or the instrument slot of an empty instrument track (Apple's Logic Pro guide,
# "Search for plug-ins in the Mixer"). Whether Return picks the first result is not yet checked.
LOGIC_PLUGINS = [("channel-eq", "Channel EQ"), ("compressor", "Compressor"), ("chromaverb", "ChromaVerb"),
                 ("tape-delay", "Tape Delay"), ("limiter", "Limiter"), ("gain", "Gain")]
# The search is a window without a title or anything in it that Accessibility shows, so its place in the window list is the
# only sign of it. Without the checks, a save window left open took the typing, and a name Logic doesn't have looked added.
def logic_search(is_open, message, before=[]):
    look = [{"action": "window.list", "saveAs": "windows"}]
    wrong = {"var": "windows.0", "notEquals" if is_open else "equals": ""}
    return look + [{"action": "flow.if", "condition": wrong, "then": [{"action": "wait.time", "ms": 1200}] + look + [
        {"action": "flow.if", "condition": wrong, "then": before + [{"action": "flow.stop", "message": message}]}]}]
logic.append(cmd("logic-insert-plugin", "Insert plug-in", [
        menu("Mix", "Search and Add Plug-in*"),
        {"action": "wait.time", "ms": 350},
        *logic_search(True, "Logic's plug-in search didn't open, so nothing was typed. Close any window or question Logic has open, select a track and try again."),
        {"action": "keys.type", "text": "{{plugin}}"},
        {"action": "wait.time", "ms": 500},
        key("return"),
        {"action": "wait.time", "ms": 350},
        *logic_search(False, "Logic found no plug-in called {{plugin}}, so none was added. Check the name in Logic's own plug-in menu.", [key("escape")])], app=LOGIC, tags=["mixing"],
    desc="Adds a plug-in by name to the first free Audio Effect slot of the selected channel strip, through Mix > Search and "
         "Add Plug-in (Logic Pro 11.1 and later), or to the instrument slot of an empty instrument track.",
    inputs=[{"key": "plugin", "type": "text", "prompt": "Plug-in name", "default": "Channel EQ"}],
    presets=[{"id": i, "name": n, "inputs": {"plugin": n}} for i, n in LOGIC_PLUGINS],
    requires={"appVersion": ">=11.1"}))

# Unattended bounces through Logic's own windows, since Logic has no scripting interface (Actions/LogicBounceRunner.swift).
logic.append(cmd("logic-bounce-queue", "Bounce queue", [
        {"action": "logic.bouncePlan", "projects": "{{projects}}", "which": "{{which}}", "skipLabel": "{{skipLabel}}", "saveAs": "plan"},
        {"action": "input.confirm", "prompt": "{{plan.summary}}\n\nStart?"},
        {"action": "logic.bounceQueue", "plan": "{{plan}}", "saveAs": "bounced"},
        {"action": "system.notify", "title": "Bounce queue finished", "message": "{{bounced.summary}}"}],
    app=LOGIC, tags=["delivery", "mixing"],
    desc="Bounces a folder of projects unattended. It shows the list before it starts, opens each project in turn, bounces it with the settings Logic's Bounce window has now into a Bounces folder next to the project, and closes it without saving. It only starts with no project open in Logic, and leaves out projects with an autosaved version, because Logic asks which to open. If Logic asks something else, it cancels and goes on with the next project, and the run log lists what printed and what didn't. Nothing is replaced: a name that's taken gets a number. It can skip folders and projects with a Finder label you choose, such as green for finished songs. A project with missing audio is named and left out. Short queues have been run in Logic Pro 13.0.1; other versions, real-time bounces, MP3 and M4A haven't been tried.",
    inputs=[{"key": "projects", "type": "file", "prompt": "Folder of projects, or one project"},
            {"key": "which", "type": "choice", "prompt": "Projects to bounce", "default": "Newest in each folder", "options": ["Newest in each folder", "All"]},
            {"key": "skipLabel", "type": "choice", "prompt": "Skip folders and projects with this Finder label", "default": "None", "options": ["None", "Gray", "Green", "Purple", "Blue", "Yellow", "Red", "Orange"]}]))

# Keys that changed between Logic Pro versions: one step per version range, so the command presses the right key
# on either side of the change (Apple's key command tables for 11.2, 12.3 and 13.0, and the Logic Pro 13 notes).
def vk(id, name, variants, tags, desc, app=LOGIC, own=None, **kw):
    return cmd(id, name, [dict({"action": "keys.press", "key": k, "appVersions": r}, **({"logicKey": own} if own else {})) for r, k in variants], app=app, tags=tags, desc=desc, **kw)
logic += [
    vk("logic-smart-controls", "Show Smart Controls", [("<13", "b"), (">=13", "y")], ["mixing"],
       "Shows or hides Smart Controls: B before Logic Pro 13, Y in 13. " + APPLE),
    vk("logic-show-flex", "Show Flex Pitch/Time", [("<13", "cmd+f"), (">=13", "f")], ["editing"],
       "Shows or hides Flex in the tracks area: Command-F before Logic Pro 13, F in 13. " + APPLE),
    cmd("logic-browser", "Show Browser", [key("b")], app=LOGIC, tags=["mixing"],
        desc="Opens or closes Logic Pro 13's Browser. " + APPLE, requires={"appVersion": ">=13"}),
    # Individual track zoom moved from Control-Option-Command to Option-Command in 12.3 (Apple's 12.0, 12.2 and 12.3
    # tables). Toggle stays out from 12.3, where Apple lists Option-Command-Z for Undo History too.
    vk("logic-track-zoom-in", "Track zoom in", [("<12.3", "ctrl+opt+cmd+down"), (">=12.3", "opt+cmd+down")], ["editing"],
       "Makes the selected track taller: Control-Option-Command-Down before Logic Pro 12.3, Option-Command-Down from 12.3. " + OWN_KEY, own="589"),
    vk("logic-track-zoom-out", "Track zoom out", [("<12.3", "ctrl+opt+cmd+up"), (">=12.3", "opt+cmd+up")], ["editing"],
       "Makes the selected track shorter: Control-Option-Command-Up before Logic Pro 12.3, Option-Command-Up from 12.3. " + OWN_KEY, own="590"),
    vk("logic-track-zoom-reset", "Reset track zoom", [("<12.3", "ctrl+opt+cmd+delete"), (">=12.3", "opt+cmd+delete")], ["editing"],
       "Puts the selected track back to the normal height: Control-Option-Command-Delete before Logic Pro 12.3, Option-Command-Delete from 12.3. " + OWN_KEY, own="591"),
    vk("logic-track-zoom-reset-all", "Reset zoom on all tracks", [("<12.3", "ctrl+opt+delete"), (">=12.3", "opt+shift+cmd+delete")], ["editing"],
       "Puts every track back to the normal height: Control-Option-Delete before Logic Pro 12.3, Option-Shift-Command-Delete from 12.3. " + OWN_KEY, own="592"),
    cmd("logic-track-zoom-toggle", "Toggle track zoom", [key("ctrl+opt+cmd+z")], app=LOGIC, tags=["editing"],
        desc="Zooms the selected track in or back out, before Logic Pro 12.3. From 12.3 Apple lists Option-Command-Z for both this and "
             "Undo History, so it isn't offered there until that's tried. " + APPLE, requires={"appVersion": "<12.3"}),
    # L in every version. Apple's 13.0 table gives Control-L, but in 13.0.1 that's Edit > Convert > Loops to Regions, both
    # in the menus and in the U.S. key commands that come with the app.
    cmd("logic-loop-regions", "Loop regions on or off", [dict(key("l"), logicKey="111")], app=LOGIC, tags=["editing"],
        desc="Turns looping on or off for the selected regions. " + OWN_KEY),
]

# Logic starter 1.10: patches. Before 13 they're in the Library (Y); 13 moved them to the Browser (B), where Command-F
# searches and Command-Return loads the chosen patch on the selected track (Apple's Logic Pro 13.0 release notes).
LOGIC13 = "From the Logic Pro 13 release notes."
logic += [
    vk("logic-library", "Show Library", [("<13", "y"), (">=13", "b")], ["mixing"],
       "Opens or closes the patch Library: Y before Logic Pro 13. Logic 13 keeps patches in the Browser, B. " + APPLE),
    cmd("logic-load-patch", "Load patch by name", [
            key("cmd+f"), {"action": "wait.time", "ms": 500},
            # An earlier search stays on as a filter, and a new one would only look inside it. Command-Delete clears it too,
            # but deletes the track if the Browser isn't in focus.
            {"action": "flow.try", "steps": [{"action": "ui.click", "target": {"role": "button", "label": "Remove All Active Filters"}, "timeoutMs": 300},
                                             key("cmd+f"), {"action": "wait.time", "ms": 300}], "catch": []},
            {"action": "keys.type", "text": "{{patch}}"}, {"action": "wait.time", "ms": 900},
            # Logic offers "Sounds like", its search by description, then Name Contains. Down chooses the second.
            key("down"), {"action": "wait.time", "ms": 200}, key("return"), {"action": "wait.time", "ms": 1000},
            # The first Down moves into the list, the second chooses its first patch.
            key("down"), {"action": "wait.time", "ms": 250}, key("down"), {"action": "wait.time", "ms": 250}, key("cmd+return")],
        app=LOGIC, tags=["mixing"], requires={"appVersion": ">=13"},
        desc="Searches the Browser for patches whose name contains what you type, and loads the first on the selected track. Logic Pro 13: "
             "before 13, choose it in the Library (Show Library). From Apple's Logic Pro 13 guide and release notes.",
        inputs=[{"key": "patch", "type": "text", "prompt": "Patch name", "default": "Classic Electric Piano"}]),
    lk("logic-next-patch", "Next patch", "]", ["mixing"], "Loads the next patch, plug-in setting or sampler instrument. " + APPLE),
    lk("logic-previous-patch", "Previous patch", "[", ["mixing"], "Loads the previous patch, plug-in setting or sampler instrument. " + APPLE),
    cmd("logic-save-patch", "Save track as patch", [
            {"action": "app.activate", "app": LOGIC},
            # Logic's name for a header: Track 2 “Vocal”. The track's name alone would match its channel strip too.
            {"action": "ui.rightClick", "target": {"role": "layoutItem", "label": "Track * “{{track}}”"}, "item": "Save as Patch*"}],
        app=LOGIC, tags=["mixing"], requires={"appVersion": ">=13"},
        desc="Right-clicks the header of the track you name and chooses Save as Patch, then Logic asks for a name. "
             "Logic Pro 13; before 13, use the Library's Save button. " + LOGIC13,
        inputs=[{"key": "track", "type": "text", "prompt": "Track name, as its header shows it (* for any characters)", "default": "Audio 1"}]),
]

# Menu items that do what a key command does, as Logic Pro 13.0.1's menus name them (read on a Mac, 24 December 2026).
# People change key commands, and sets carried over from an older Logic keep the old keys, so the menu item goes first and
# the key is for a Logic without it. Commands that also act on notes in an editor keep their key: the menus mean regions.
LOGIC_MENUS = {
    "logic-bounce": "File > Bounce > Project or Section...", "logic-bounce-regions": "File > Bounce > Regions in Place...",
    "logic-bounce-track": "File > Bounce > Tracks in Place...", "logic-export-tracks": "File > Export > All Tracks as Audio Files...",
    "logic-import-audio": "File > Import > Audio File...",
    "logic-split-at-locators": "Edit > Split > Regions at Locators", "logic-new-audio-files": "Edit > Convert > Audio Regions to New Audio Files",
    "logic-new-tracks": "Track > New Tracks...", "logic-new-audio-track": "Track > New Audio Track",
    "logic-new-instrument-track": "Track > New Software Instrument Track", "logic-new-midi-track": "Track > New External MIDI Track",
    "logic-duplicate-track": "Track > Other > New Track With Duplicate Settings",
    "logic-new-track-duplicate": "Track > Other > New Track With Duplicate Settings and Content",
    "logic-rename-track": "Track > Rename Track", "logic-delete-track": "Track > Delete Track", "logic-find-track": "Track > Search and Select Track...",
    "logic-track-stack": "Track > Create Track Stack...", "logic-flatten-stack": "Track > Flatten Stack",
    "logic-hide-selected": "Track > Hide Selected Track*", "logic-hide-view": "Track > Toggle Hide View", "logic-unhide-all": "Track > Unhide All Tracks",
    "logic-left-locator": "Navigate > Go To > Left Locator", "logic-right-locator": "Navigate > Go To > Right Locator",
    "logic-next-marker": "Navigate > Go To > Next Marker", "logic-previous-marker": "Navigate > Go To > Previous Marker",
    "logic-marker": "Navigate > Create Marker", "logic-marker-from-selection": "Navigate > Other > Create Marker for Region/Marquee Selection",
    "logic-rename-marker": "Navigate > Rename Marker", "logic-delete-marker": "Navigate > Delete Marker at Playhead Position",
    "logic-create-group": "Mix > Create Group", "logic-groups-on-off": "Mix > Groups Active",
}
for _c in logic:
    if _path := LOGIC_MENUS.pop(_c["id"], None):
        assert [s["action"] for s in _c["steps"]] == ["keys.press"], _c["id"]
        _c["steps"][0]["menu"] = _path.split(" > ")
assert not LOGIC_MENUS, LOGIC_MENUS

# Commands that haven't been seen to work in Logic Pro 13.0.1 as they are now. Take one off when it has.
LOGIC_UNCONFIRMED = {"logic-record", "logic-capture-recording", "logic-quick-swipe"}
for _c in logic:
    if _c["id"] in LOGIC_UNCONFIRMED:
        _c["description"] = (_c.get("description", "") + " Not yet confirmed in Logic.").strip()

for _label, _icon in {"Load patch by name": "magnifyingglass", "Next patch": "chevron.right", "Previous patch": "chevron.left",
                      "Save track as patch": "square.and.arrow.down", "Show Library": "sidebar.left", "Open mixer window": "macwindow.on.rectangle"}.items():
    ICONS.setdefault(_label, _icon)

logic_decks = [
    ("1-tracking", deck("logic-tracking", "Tracking", ["New audio track", "New instrument track", "Record enable track", "Record",
                                                       "Cycle on or off", "Click on or off", "Count-in on or off", "Marker",
                                                       "Solo selected track", "Mute selected track", "Duplicate track", "Play or stop"],
                        commands=logic, app=LOGIC)),
    ("2-editing", deck("logic-editing", "Editing and mixing", ["Split at playhead", "Join regions", "Quantize", "Normalize region gain",
                                                               "Bounce regions in place", "Bounce track in place", "Create track stack", "Show mixer",
                                                               "Show editors", "Bounce project", "Save project", "Undo"],
                       commands=logic, app=LOGIC)),
    # 5 x 3, the size of a Stream Deck MK.2.
    ("3-transport", deck("logic-transport", "Transport and markers", ["Play from selection", "Rewind", "Forward", "Go to beginning", "Play or stop",
                                                                    "Previous marker", "Next marker", "Marker", "Marker from selection", "Rename marker",
                                                                    "Go to left locator", "Go to right locator", "Set cycle to selection", "Autopunch on or off", "Capture as recording"],
                         rows=3, columns=5, commands=logic, app=LOGIC)),
    ("4-comping", deck("logic-comping", "Comping and alternatives", ["Open or close take folder", "Quick swipe comping", "Previous take", "Next take", "Flatten take folder",
                                                                   "Flatten and merge takes", "New track alternative", "Duplicate track alternative", "Next track alternative", "Previous track alternative",
                                                                   "Flex on or off", "Convert to new audio files", "Remove overlaps", "Crop outside locators", "Default crossfade"],
                       rows=3, columns=5, commands=logic, app=LOGIC)),
    ("5-mixing", deck("logic-mixing", "Mixing", ["Show mixer", "Show automation", "Automation off or read", "Automation latch or read", "Create group",
                                                 "Groups on or off", "Copy channel strip setting", "Paste channel strip setting", "Next channel strip setting", "Previous channel strip setting",
                                                 "Unmute all", "Clear or recall solo", "Input monitoring", "Show plug-in windows", "Track on or off"],
                      rows=3, columns=5, commands=logic, app=LOGIC)),
    ("8-delivery", deck("logic-delivery", "Delivery", ["Bounce queue", "Bounce project", "Export all tracks", "Bounce track in place", "Bounce regions in place", "Save project"],
                        rows=2, columns=3, commands=logic, app=LOGIC)),
    ("7-plugins", deck("logic-plugins", "Plug-ins", [n for _, n in LOGIC_PLUGINS], rows=2, columns=3,
                       commands=logic + [{"name": n, "id": f"logic-insert-plugin#{i}"} for i, n in LOGIC_PLUGINS], app=LOGIC)),
    ("6-screensets", deck("logic-screensets", "Screensets", [f"Screenset {n}" for n in range(1, 6)], rows=1, columns=5,
                          commands=logic + [{"name": f"Screenset {n}", "id": f"logic-screenset#{n}"} for n in range(1, 6)], app=LOGIC)),
]

for _, d in logic_decks:
    for b in d["buttons"]:
        if b["label"] == "Export all tracks": b["icon"] = "sf:square.and.arrow.up"
        if b["label"] == "Bounce queue":
            b["icon"] = "sf:list.bullet"
            b["stateRules"] = [{"key": "command.logic-bounce-queue.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5", "label": "{{bounce.progress}}"}]

# Ableton Live 12: Mac shortcuts and menu items from the Live 12 Reference Manual.
def ak(id, name, k, tags, desc=None): return cmd(id, name, [key(k)], app=LIVE, tags=tags, desc=desc)
live = [
    ak("live-audio-track", "Insert audio track", "cmd+t", ["tracking"]),
    ak("live-midi-track", "Insert MIDI track", "cmd+shift+t", ["tracking"]),
    ak("live-return-track", "Insert return track", "cmd+opt+t", ["mixing"]),
    ak("live-duplicate", "Duplicate", "cmd+d", ["editing"]),
    ak("live-group", "Group tracks", "cmd+g", ["mixing"]),
    ak("live-consolidate", "Consolidate", "cmd+j", ["editing"]),
    ak("live-split", "Split clip", "cmd+e", ["editing"]),
    ak("live-record", "Arrangement record", "f9", ["tracking", "transport"]),
    ak("live-toggle-view", "Session or Arrangement", "tab", ["editing"], "Works while Navigate > Use Tab to Move Focus is off; when it's on, Tab moves focus instead."),
    ak("live-metronome", "Metronome on or off", "o", ["tracking"]),
    ak("live-loop-selection", "Loop selection", "cmd+l", ["editing"]),
    ak("live-freeze", "Freeze track", "cmd+opt+shift+f", ["mixing"]),
    ak("live-bounce", "Bounce to new track", "cmd+b", ["mixing"]),
    ak("live-fades", "Create fades", "cmd+opt+f", ["editing"]),
    ak("live-quantize", "Quantize", "cmd+u", ["editing"]),
    ak("live-insert-silence", "Insert silence", "cmd+i", ["editing"], "In Arrangement View. In Session View the same key inserts a scene."),
    ak("live-mixer", "Mixer on or off", "cmd+opt+m", ["mixing"], "Shows or hides the mixer."),
    cmd("live-locator", "Add locator", [menu("Create", "Add Locator")], app=LIVE, tags=["editing"]),
    ak("live-export", "Export audio", "cmd+shift+r", ["delivery"], "Opens the Export Audio/Video dialog."),
    cmd("live-collect", "Collect all and save", [menu("File", "Collect All and Save")], app=LIVE, tags=["delivery"]),
    ak("live-save", "Save Live Set", "cmd+s", ["delivery"]),
    save_next("live-save-next-version", LIVE, ["File", "Save Live Set As..."], "Saves the Live Set under the next version's name, through File > Save Live Set As."),
    ak("live-undo", "Undo", "cmd+z", ["editing"]),
]

# Live starter 1.2: more of the Live 12 manual's Mac shortcuts (chapter 42, Live Keyboard Shortcuts). Keys the
# manual gives to two different actions are left out, or say in their description which view they're for.
LIVE_SRC = "From Ableton's Live 12 manual, Live Keyboard Shortcuts."
def lak(id, name, k, tags, desc=None): return ak(id, name, k, tags, (desc + " " if desc else "") + LIVE_SRC)
live += [
    lak("live-play", "Play or stop", "space", ["transport"], "Plays from the start marker, or stops."),
    lak("live-continue", "Continue", "shift+space", ["transport"], "Plays on from where it stopped."),
    lak("live-stop-at-end", "Stop at end of selection", "opt+space", ["transport"], "In Arrangement View."),
    lak("live-back-to-arrangement", "Back to arrangement", "f10", ["transport"], "Stops Session clips so the Arrangement plays again."),
    lak("live-arm-arrangement", "Arm arrangement record", "shift+f9", ["tracking", "transport"]),
    lak("live-session-record", "Session record", "cmd+shift+f9", ["tracking", "transport"], "Records into Session View clip slots."),
    lak("live-redo", "Redo", "cmd+shift+z", ["editing"]),
    lak("live-full-screen", "Full screen", "ctrl+cmd+f", ["editing"]),
    lak("live-second-window", "Second window", "cmd+shift+w", ["editing"]),
    lak("live-device-or-clip", "Device or clip", "f12", ["editing"], "Switches the bottom of the window between Device View and Clip View."),
    lak("live-hot-swap", "Hot-swap device", "q", ["editing"], "Needs a device selected."),
    lak("live-info-view", "Info view", "shift+/", ["editing"], "Shows or hides the Info View. Shift and ? on a U.S. keyboard."),
    lak("live-browser", "Browser", "cmd+opt+b", ["editing"], "Shows or hides the browser."),
    lak("live-sends", "Sends", "cmd+opt+s", ["mixing"], "Shows or hides the sends."),
    lak("live-clip-view", "Clip view", "cmd+opt+3", ["editing"], "Shows or hides Clip View."),
    lak("live-device-view", "Device view", "cmd+opt+4", ["editing"], "Shows or hides Device View."),
    lak("live-settings", "Settings", "cmd+,", ["editing"], "Opens Live's Settings."),
    lak("live-save-as", "Save Live Set as", "cmd+shift+s", ["delivery"], "Opens the Save dialog."),
    lak("live-plugin-windows", "Plug-in windows", "cmd+opt+p", ["mixing"], "Shows or hides open plug-in windows."),
    lak("live-automation-mode", "Automation mode", "a", ["mixing"], "In Arrangement View: shows or hides automation."),
    lak("live-start-marker", "Set start marker", "cmd+f9", ["editing"]),
    lak("live-loop-start", "Set loop start", "cmd+f10", ["editing"]),
    lak("live-loop-end", "Set loop end", "cmd+f11", ["editing"]),
    lak("live-end-marker", "Set end marker", "cmd+f12", ["editing"]),
    lak("live-select-loop", "Select loop contents", "cmd+shift+l", ["editing"]),
    vk("live-follow", "Follow playback", [("<12", "cmd+shift+f"), (">=12", "opt+shift+f")], ["editing", "transport"],
       "Scrolls the display to follow playback, or stops following: Command-Shift-F in Live 11, Option-Shift-F in 12. " + LIVE_SRC, app=LIVE),
    lak("live-quantize-settings", "Quantize settings", "cmd+shift+u", ["editing"], "Opens the Quantize Settings dialog."),
    lak("live-zoom-selection", "Zoom to selection", "z", ["editing"], "Letter keys don't reach Live's commands while the Computer MIDI Keyboard is on."),
    lak("live-zoom-back", "Zoom back", "x", ["editing"]),
    lak("live-fit-width", "Fit to width", "w", ["editing"]),
    lak("live-fit-height", "Fit to height", "h", ["editing"]),
    lak("live-draw-mode", "Draw mode", "b", ["editing"]),
    lak("live-narrow-grid", "Narrow grid", "cmd+1", ["editing"]),
    lak("live-widen-grid", "Widen grid", "cmd+2", ["editing"]),
    lak("live-triplet-grid", "Triplet grid", "cmd+3", ["editing"]),
    lak("live-snap", "Snap to grid", "cmd+4", ["editing"]),
    lak("live-launch-sixteenth", "Launch 1/16", "cmd+6", ["tracking"], "Sets global launch quantization to sixteenth notes."),
    lak("live-launch-bar", "Launch 1 bar", "cmd+9", ["tracking"], "Sets global launch quantization to one bar."),
    lak("live-launch-off", "Launch quantize off", "cmd+0", ["tracking"], "Turns global launch quantization off."),
    lak("live-insert-scene", "Insert scene", "cmd+i", ["editing"], "In Session View. In Arrangement View the same key inserts silence."),
    lak("live-insert-midi-clip", "Insert MIDI clip", "cmd+shift+m", ["editing"], "In Session View, in an empty slot of a MIDI track."),
    lak("live-stop-track-clips", "Stop track clips", "cmd+return", ["transport"], "In Session View: stops the clips in the selected slot's track."),
    lak("live-crop-clips", "Crop clips", "cmd+shift+j", ["editing"], "In Arrangement View."),
    lak("live-delete-fades", "Delete fades", "cmd+opt+delete", ["editing"], "Deletes fades and crossfades in the selected clips."),
    lak("live-cut-time", "Cut time", "cmd+shift+x", ["editing"], "In Arrangement View: removes the selected time."),
    lak("live-duplicate-time", "Duplicate time", "cmd+shift+d", ["editing"], "In Arrangement View."),
    lak("live-reverse", "Reverse clip", "r", ["editing"], "In Arrangement View: reverses the selected audio."),
    lak("live-take-lanes", "Take lanes", "cmd+opt+u", ["tracking", "editing"], "Shows take lanes in Arrangement View."),
    lak("live-ungroup", "Ungroup tracks", "cmd+shift+g", ["mixing"]),
    lak("live-returns", "Return tracks", "cmd+opt+r", ["mixing"], "Shows or hides the return tracks."),
    lak("live-arm", "Arm track", "c", ["tracking"], "Arms the selected tracks."),
    lak("live-solo", "Solo track", "s", ["mixing"], "Solos the selected tracks."),
    lak("live-fold", "Fold tracks", "u", ["editing"], "Folds or unfolds the selected tracks."),
    lak("live-midi-map", "MIDI map", "cmd+m", ["tracking"], "MIDI Map Mode on or off."),
]
# Track activators: F1 to F8 turn tracks 1 to 8 on or off.
live.append(cmd("live-track-on-off", "Track on or off", [], app=LIVE, tags=["mixing"],
    desc="Turns track 1 to 8 on or off, with the F1 to F8 keys Live gives. " + LIVE_SRC,
    inputs=[{"key": "track", "type": "number", "prompt": "Track number (1 to 8)", "default": 1}],
    presets=[{"id": str(n), "name": f"Track {n}", "inputs": {"track": n}} for n in range(1, 9)],
    script="""
const n = Number(input.track);
if (!(Number.isInteger(n) && n >= 1 && n <= 8)) throw new Error("Choose a track from 1 to 8.");
await app("com.ableton.live").press("f" + n);
"""))

ICONS.update({"Window layout by name": "macwindow.on.rectangle", "Window configuration list": "list.bullet", "New window configuration": "plus.square.on.square", "Update window configuration": "square.and.arrow.down", "Pro Tools Search": "magnifyingglass", "Select track by name": "magnifyingglass", "Go to marker by name": "flag"})
ICONS.update({"Mixer on or off": "slider.vertical.3", "Continue": "play", "Back to arrangement": "arrow.uturn.backward.circle",
    "Arrangement record": "record.circle", "Metronome on or off": "metronome", "Duplicate time": "plus.square.on.square",
    "Delete fades": "line.diagonal", "Crop clips": "crop", "Draw mode": "pencil", "Insert scene": "rectangle.badge.plus",
    "Insert MIDI clip": "pianokeys", "Stop track clips": "stop.fill", "Session record": "record.circle", "Arm track": "record.circle",
    "Solo track": "s.circle", "Launch 1/16": "metronome", "Launch 1 bar": "metronome", "Launch quantize off": "xmark.circle",
    "MIDI map": "pianokeys.inverse", "Browser": "sidebar.left", "Sends": "arrow.triangle.branch", "Return tracks": "arrow.uturn.left",
    "Plug-in windows": "macwindow.on.rectangle", "Clip view": "rectangle.bottomhalf.filled", "Device view": "slider.horizontal.3",
    "Device or clip": "rectangle.2.swap", "Info view": "info.circle", "Full screen": "arrow.up.left.and.arrow.down.right",
    "Group tracks": "rectangle.3.group", "Ungroup tracks": "rectangle.split.3x1", "Freeze track": "snowflake",
    "Bounce to new track": "square.and.arrow.down.on.square", "Export audio": "square.and.arrow.up", "Insert return track": "arrow.uturn.left",
    "Add locator": "flag", "Create fades": "line.diagonal", "Cut time": "scissors", "Follow playback": "arrow.right.to.line",
    "Zoom to selection": "plus.magnifyingglass", "Zoom back": "minus.magnifyingglass", "Redo": "arrow.uturn.forward"})

# Live 12: Cmd+F focuses the browser's search, Down jumps to the results and Return loads the selected item onto the
# selected track (Live 12 manual, "Accessibility and Keyboard Navigation" and "Live Keyboard Shortcuts").
LIVE_DEVICES = [("eq-eight", "EQ Eight"), ("compressor", "Compressor"), ("glue", "Glue Compressor"),
                ("reverb", "Reverb"), ("delay", "Delay"), ("utility", "Utility")]
live.append(cmd("live-load-device", "Load device", [
        key("cmd+f"),
        {"action": "wait.time", "ms": 150},
        {"action": "keys.type", "text": "{{device}}"},
        {"action": "wait.time", "ms": 500},
        key("down"), key("return")], app=LIVE, tags=["mixing"],
    desc="Loads a device or plug-in by name onto the selected track: searches the browser, jumps to the first result and "
         "loads it. Not yet tried in Live.",
    inputs=[{"key": "device", "type": "text", "prompt": "Device name", "default": "EQ Eight"}],
    presets=[{"id": i, "name": n, "inputs": {"device": n}} for i, n in LIVE_DEVICES]))

live_decks = [
    ("1-arrange", deck("live-arrange", "Essentials", ["Insert audio track", "Insert MIDI track", "Arrangement record", "Metronome on or off",
                                                   "Split clip", "Consolidate", "Duplicate", "Loop selection",
                                                   "Add locator", "Session or Arrangement", "Save Live Set", "Undo"],
                       commands=live, app=LIVE)),
    ("2-arrangement", deck("live-arrangement", "Arrangement", ["Play or stop", "Continue", "Arrangement record", "Back to arrangement", "Metronome on or off",
                                                               "Split clip", "Consolidate", "Duplicate time", "Cut time", "Crop clips",
                                                               "Loop selection", "Add locator", "Create fades", "Draw mode", "Undo"],
                           columns=5, commands=live, app=LIVE)),
    ("3-session", deck("live-session", "Session", ["Insert scene", "Insert MIDI clip", "Stop track clips", "Session record", "Session or Arrangement",
                                                   "Insert audio track", "Insert MIDI track", "Insert return track", "Arm track", "Solo track",
                                                   "Launch 1/16", "Launch 1 bar", "Launch quantize off", "MIDI map", "Save Live Set"],
                       columns=5, commands=live, app=LIVE)),
    ("5-devices", deck("live-devices", "Devices", [n for _, n in LIVE_DEVICES], rows=2, columns=3,
                       commands=live + [{"name": n, "id": f"live-load-device#{i}"} for i, n in LIVE_DEVICES], app=LIVE)),
    ("4-mix", deck("live-mix", "Mix and views", ["Mixer on or off", "Browser", "Sends", "Return tracks", "Plug-in windows",
                                                 "Clip view", "Device view", "Device or clip", "Info view", "Full screen",
                                                 "Group tracks", "Ungroup tracks", "Freeze track", "Bounce to new track", "Export audio"],
                   columns=5, commands=live, app=LIVE)),
]
_live_names = {c["name"] for c in live}
for _, d in live_decks:
    missing = [b["label"] for b in d["buttons"] if b.get("commandID") is None]
    assert not missing, f"Live deck {d['name']} has keys with no command: {missing}"

def surface(id, name, title, labels, commands, device="phone", columns=2, width=176, height=96, opens=(), app=None):
    """A phone layout: a title, then big buttons in a grid, each lighting like its deck key."""
    lookup = {c["name"]: c["id"] for c in commands}
    items = [{"id": f"{id}-title", "kind": "label", "x": 16, "y": 16, "width": 360, "height": 48, "label": title}]
    for i, l in enumerate(labels):
        b = {"id": f"{id}-{i}", "kind": "button", "x": 16 + (i % columns) * (width + 8), "y": 72 + (i // columns) * (height + 8),
             "width": width, "height": height, "label": l, "commandID": lookup[l],
             "stateRules": [{"key": f"command.{lookup[l]}.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5"}]}
        if l in ICONS: b["icon"] = "sf:" + ICONS[l]
        if l in APP_STATE: b["stateRules"].append(dict(APP_STATE[l]))
        items.append(b)
    # Keys that show another deck on the phone, across the full width under the grid.
    for j, (label, target, icon) in enumerate(opens):
        row = (len(labels) + columns - 1) // columns + j
        items.append({"id": f"{id}-opens-{j}", "kind": "button", "x": 16, "y": 72 + row * (height + 8), "width": columns * width + (columns - 1) * 8,
                      "height": 64, "label": label, "icon": "sf:" + icon, "opens": target})
    s = {"schemaVersion": 1, "id": id, "name": name, "deckIDs": [], "showTransport": True, "showMixer": False, "device": device, "items": items}
    if app: s["app"] = app
    return s

def lists_phone(id, prefix, name, app, markers, refresh_markers, tracks, refresh_tracks, bottom, last=()):
    """Markers and tracks on a phone: a scrolling list of each, by name, with Refresh keys, a row of three keys and an
    optional row of two under them. markers and tracks are the lists' settings; bottom and last are (label, command, icon)."""
    def key(kid, x, y, w, label, command, icon, h=48):
        return {"id": f"{prefix}-{kid}", "kind": "button", "x": x, "y": y, "width": w, "height": h, "label": label, "commandID": command,
                "icon": "sf:" + icon, "stateRules": [{"key": f"command.{command}.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5"}]}
    def heading(hid, y, text):
        return {"id": f"{prefix}-{hid}", "kind": "label", "x": 16, "y": y, "width": 236, "height": 48, "label": text}
    items = [{"id": f"{prefix}-title", "kind": "label", "x": 16, "y": 16, "width": 360, "height": 48, "label": "Markers and tracks"},
             heading("markers", 72, "Markers"),
             key("refresh-markers", 260, 72, 116, "Refresh", refresh_markers, "arrow.clockwise"),
             {"id": f"{prefix}-marker-list", "kind": "list", "x": 16, "y": 128, "width": 360, "height": 186, "label": "Markers", "list": markers},
             heading("tracks", 322, "Tracks"),
             key("refresh-tracks", 260, 322, 116, "Refresh", refresh_tracks, "arrow.clockwise"),
             {"id": f"{prefix}-track-list", "kind": "list", "x": 16, "y": 378, "width": 360, "height": 186, "label": "Tracks", "list": tracks}]
    items += [key(f"b{i}", 16 + i * 122, 576, 116, l, c, ic, h=56) for i, (l, c, ic) in enumerate(bottom)]
    items += [key(f"l{i}", 16 + i * 184, 640, 176, l, c, ic) for i, (l, c, ic) in enumerate(last)]
    return {"schemaVersion": 1, "id": id, "name": name, "deckIDs": [], "showTransport": True, "showMixer": False,
            "device": "phone", "items": items, "app": app}

def pt_lists_phone():
    return lists_phone("pt-lists-phone", "ptl", "Pro Tools markers and tracks (phone)", PT,
        {"stateKey": "protools.markers", "commandID": "pt-memory-location", "icon": "sf:flag",
         "inputs": {"location": "{{number}}"}, "emptyLabel": "No markers yet: press Refresh",
         "selectedKey": "protools.selectedMarker", "selectedValue": "{{number}}"}, "pt-marker-names",
        {"stateKey": "protools.trackNames", "commandID": "pt-select-track", "icon": "sf:music.note.list",
         "inputs": {"track": "{{itemTitle}}"}, "emptyLabel": "No tracks yet: press Refresh",
         "selectedKey": "protools.selectedTrack", "selectedValue": "{{itemTitle}}"}, "pt-track-names",
        [("Add marker", "pt-marker", "flag"), ("Nudge earlier", "pt-nudge-earlier", "chevron.left"), ("Nudge later", "pt-nudge-later", "chevron.right")],
        [("Nudge 1 frame", "pt-set-nudge#frame", "slider.horizontal.3"), ("Nudge 100 ms", "pt-set-nudge#100ms", "slider.horizontal.3")])

# The All commands deck: a key per kind of command, each opening sub-decks that hold every command in the pack, so any
# command is a few presses away on a phone or Stream Deck. Sub-decks aren't phone tabs; each has a Back key to All
# commands, and a More key when the kind has more commands than one page holds.
# Icons for commands that first went on a deck with the All commands decks. Labels already in ICONS keep theirs.
for _label, _icon in {'Arm arrangement record': 'record.circle.fill', 'Automation mode': 'point.topleft.down.curvedto.point.bottomright.up', 'Automation mode for all tracks': 'point.topleft.down.curvedto.point.bottomright.up', 'Buffer size': 'slider.horizontal.3', 'Bypass insert': 'power', 'Clip gain down': 'minus', 'Clip gain up': 'plus', 'Close track stack': 'folder', 'Collect all and save': 'square.and.arrow.down.on.square', 'Color regions by track': 'paintpalette', 'Create folder stack': 'folder.fill', 'Create summing stack': 'square.stack.3d.up', 'Delete marker': 'flag', 'Delete track': 'trash', 'Dequantize': 'arrow.uturn.backward', 'End to playhead': 'arrow.right.to.line', 'Find track': 'magnifyingglass', 'Fit to height': 'rectangle.compress.vertical', 'Fit to width': 'arrow.left.and.right', 'Flatten stack': 'square.stack.3d.down.right', 'Fold tracks': 'rectangle.compress.vertical', 'Go to marker': 'flag', 'Go to memory location': 'flag', 'Hidden tracks on or off': 'eye.slash', 'Hide selected tracks': 'eye.slash', 'Hot-swap device': 'rectangle.2.swap', 'Insert Dyn3 compressor': 'waveform.path', 'Insert EQ3': 'slider.horizontal.3', 'Insert plug-in': 'plus.square.on.square', 'Insert silence': 'speaker.slash', 'Invert clip polarity': 'line.diagonal', 'Key commands': 'keyboard', 'Load device': 'plus.square.on.square', 'Logic settings': 'gearshape', 'Make track inactive': 'power', 'Move to playhead': 'arrow.turn.down.right', 'Mute regions': 'speaker.slash', 'Name regions by track': 'character.cursor.ibeam', 'Narrow grid': 'grid', 'New external MIDI track': 'pianokeys', 'New track with same content': 'plus.square.on.square', 'New tracks': 'plus', 'Next clip edge': 'chevron.right', 'Normalize clip': 'waveform', 'Nudge earlier': 'chevron.left', 'Nudge later': 'chevron.right', 'Nudge left': 'chevron.left', 'Nudge right': 'chevron.right', 'Open track stack': 'folder', 'Pencil tool': 'pencil', 'Previous clip edge': 'chevron.left', 'Project settings': 'gearshape', 'Quantize settings': 'grid', 'Rename clip': 'character.cursor.ibeam', 'Rename regions': 'character.cursor.ibeam', 'Rename track': 'character.cursor.ibeam', 'Repeat selection': 'repeat', 'Reverse clip': 'arrow.uturn.left', 'Reverse on or off': 'arrow.uturn.left', 'Save Live Set as': 'square.and.arrow.down', 'Screenset': 'macwindow.on.rectangle', 'Scrubber tool': 'hand.draw', 'Second window': 'macwindow.on.rectangle', 'Select all following': 'arrow.turn.down.right', 'Select inside locators': 'arrow.left.and.right', 'Select loop contents': 'repeat', 'Set end marker': 'arrow.right.to.line', 'Set loop end': 'arrow.right.to.line', 'Set loop start': 'arrow.left.to.line', 'Set nudge value': 'slider.horizontal.3', 'Set start marker': 'arrow.left.to.line', 'Settings': 'gearshape', 'Show audio file editor': 'waveform', 'Show colors': 'paintpalette', 'Show piano roll': 'pianokeys', 'Show score editor': 'music.note.list', 'Shuffle left': 'shuffle', 'Shuffle right': 'shuffle', 'Snap to grid': 'grid', 'Snap to grid on or off': 'grid', 'Split into mono': 'square.on.square', 'Start to playhead': 'arrow.left.to.line', 'Stop at end of selection': 'stop.fill', 'Take lanes': 'list.bullet', 'Tempo list': 'metronome', 'Time signature change': 'music.note', 'Triplet grid': 'grid', 'Unhide all tracks': 'eye', 'Waveform zoom in': 'plus.magnifyingglass', 'Waveform zoom out': 'minus.magnifyingglass', 'Widen grid': 'grid', 'Window layout': 'macwindow.on.rectangle', 'Zoom in': 'plus.magnifyingglass', 'Zoom out': 'minus.magnifyingglass', 'Zoomer tool': 'magnifyingglass', 'Copy inserts to selected tracks': 'plus.square.on.square', 'Freeze or unfreeze tracks': 'snowflake', 'Computer MIDI keyboard on or off': 'pianokeys', 'Track zoom in': 'arrow.up.left.and.arrow.down.right', 'Track zoom out': 'arrow.down.right.and.arrow.up.left', 'Reset track zoom': 'rectangle.compress.vertical', 'Reset zoom on all tracks': 'rectangle.compress.vertical', 'Toggle track zoom': 'arrow.up.left.and.arrow.down.right', 'Loop regions on or off': 'repeat', 'Show Smart Controls': 'slider.horizontal.3', 'Show Flex Pitch/Time': 'waveform.path', 'Show Browser': 'sidebar.left'}.items():
    ICONS.setdefault(_label, _icon)
# Without one of its own, a command gets its kind's icon: scissors for a marker, say.
for _label, _icon in {
    "Add marker named (SDK)": "flag", "Go to marker by name (SDK)": "arrow.right.to.line", "Refresh markers": "arrow.clockwise",
    "Refresh markers (SDK)": "arrow.clockwise", "Refresh track names": "arrow.clockwise", "Rename selected track": "character.cursor.ibeam",
    "Render RX Connect": "waveform", "Select tracks by name": "magnifyingglass", "Select track": "cursorarrow",
    "Set nudge": "slider.horizontal.3", "Show all tracks (SDK)": "eye", "Pin and replace": "pin", "Pin or unpin selected track": "pin",
    "Pin track by name": "pin", "Print mix (SDK)": "waveform", "Bounce queue": "list.bullet", "Solo a track from a list": "list.bullet", "Toggle mute by name": "speaker.slash",
    "Toggle solo by name": "s.circle", "Unmute all (SDK)": "speaker.wave.2", "Unsolo all": "s.circle",
    "Consolidate time to new scene": "rectangle.compress.vertical", "Convert drums to new MIDI track": "pianokeys",
    "Convert harmony to new MIDI track": "pianokeys", "Convert melody to new MIDI track": "pianokeys", "Slice to new MIDI track": "pianokeys",
    "Copy time": "doc.on.doc", "Paste time": "doc.on.clipboard", "Link tracks": "link", "Unlink tracks": "link",
    "Undo history": "clock.arrow.circlepath",
}.items():
    ICONS.setdefault(_label, _icon)

GROUP_ORDER = ["tracking", "recording", "editing", "mixing", "transport", "session", "delivery", "setup"]
GROUP_ICONS = {"tracking": "mic", "recording": "record.circle", "editing": "scissors", "mixing": "slider.vertical.3", "transport": "play.fill",
               "session": "folder", "delivery": "square.and.arrow.up", "setup": "gearshape", "other": "square.stack"}

def all_commands(prefix, commands, app, rows=3, columns=5):
    groups = {}
    for c in commands:
        tag = (c.get("tags") or ["other"])[0]
        groups.setdefault(tag if tag in GROUP_ICONS else "other", []).append(c)
    order = [g for g in GROUP_ORDER if g in groups] + (["other"] if "other" in groups else [])
    assert len(order) <= rows * columns, prefix
    per_page = rows * columns - 2  # leaves a key for More and one for Back
    home = {"schemaVersion": 1, "id": f"{prefix}-all", "name": "All commands", "rows": rows, "columns": columns, "app": app, "buttons": []}
    out = [("z-all", home)]
    for gi, g in enumerate(order):
        cs = sorted(groups[g], key=lambda c: c["name"].lower())
        pages = [cs[i:i + per_page] for i in range(0, len(cs), per_page)]
        title = g.capitalize()
        home["buttons"].append({"id": f"{prefix}-all-{gi}", "position": gi, "label": f"{title} ({len(cs)})", "icon": "sf:" + GROUP_ICONS[g],
                                "subDeckID": f"{prefix}-all-{g}-1", "stateRules": []})
        for pi, page in enumerate(pages):
            name = title if len(pages) == 1 else f"{title} {pi + 1} of {len(pages)}"
            d = deck(f"{prefix}-all-{g}-{pi + 1}", name, [c["name"] for c in page], rows=rows, columns=columns,
                     parent=home["id"], commands=commands, app=app)
            for k in d["buttons"]: k.setdefault("icon", "sf:" + GROUP_ICONS[g])  # commands with no icon of their own
            if pi + 1 < len(pages):
                d["buttons"].append({"id": f"{d['id']}-more", "position": rows * columns - 2, "label": "More", "icon": "sf:chevron.right",
                                     "subDeckID": f"{prefix}-all-{g}-{pi + 2}", "stateRules": []})
            out.append((f"z-all-{gi}-{g}-{pi + 1}", d))
    return out

def preset_surface(id, name, title, keys, presets, app, columns=2, width=176, height=96):
    """A phone layout whose keys act on the preset chosen above it: keys are (label, command ref, icon), and
    {{name}} in a label or a command's input takes the chosen preset's value."""
    items = [{"id": f"{id}-title", "kind": "label", "x": 16, "y": 16, "width": 360, "height": 48, "label": title}]
    for i, (label, ref, icon) in enumerate(keys):
        base = ref.split("#")[0]
        items.append({"id": f"{id}-{i}", "kind": "button", "x": 16 + (i % columns) * (width + 8), "y": 72 + (i // columns) * (height + 8),
                      "width": width, "height": height, "label": label, "commandID": ref, "icon": "sf:" + icon,
                      "stateRules": [{"key": f"command.{base}.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5"}]})
    return {"schemaVersion": 1, "id": id, "name": name, "deckIDs": [], "showTransport": False, "showMixer": False, "device": "phone",
            "items": items, "app": app, "presets": [{"name": n, "values": v} for n, v in presets]}

def write(pack_id, manifest, commands, decks=(), fixes=(), surfaces=()):
    base = os.path.join(ROOT, pack_id)
    shutil.rmtree(base, ignore_errors=True)
    os.makedirs(os.path.join(base, "commands"))
    with open(os.path.join(base, "pack.json"), "w") as f: json.dump(manifest, f, indent=2); f.write("\n")
    for c in commands:
        if "script" in c:
            header = {k: v for k, v in c.items() if k not in ("script", "steps", "onError")}
            with open(os.path.join(base, "commands", c["id"] + ".js"), "w") as f:
                f.write("/* @command\n" + json.dumps(header, indent=2, sort_keys=True) + "\n*/\n" + c["script"].strip() + "\n")
            continue
        with open(os.path.join(base, "commands", c["id"] + ".json"), "w") as f: json.dump(c, f, indent=2); f.write("\n")
    if decks:
        os.makedirs(os.path.join(base, "decks"))
        for fname, d in decks:
            # The first deck of each pack is what its app shows when it comes forward.
            if fname.startswith("1-"): d["isAppDefault"] = True
            with open(os.path.join(base, "decks", fname + ".json"), "w") as f: json.dump(d, f, indent=2); f.write("\n")
    if surfaces:
        os.makedirs(os.path.join(base, "surfaces"))
        for d in surfaces:
            with open(os.path.join(base, "surfaces", d["id"] + ".json"), "w") as f: json.dump(d, f, indent=2); f.write("\n")
    if fixes:
        with open(os.path.join(base, "fixes.json"), "w") as f: json.dump(list(fixes), f, indent=2); f.write("\n")

# Through Pro Tools' scripting interface (Avid's Pro Tools Scripting SDK): by track name, nothing on screen.
SDK_TRACK = {"key": "track", "type": "text", "prompt": "Track name", "default": "Drums VCA"}
pro_tools += [
    cmd("pt-sdk-toggle-solo", "Toggle solo by name", [{"action": "ptsl.trackState", "tracks": "{{track}}", "state": "Solo", "value": "Toggle"}],
        tags=["mixing", "sdk"], desc="Solo or unsolo a track by name, VCA masters included, through Pro Tools' scripting interface: no clicks, wherever the track is scrolled to.",
        inputs=[SDK_TRACK], requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-pick-solo", "Solo a track from a list", [
        {"action": "ptsl.tracks", "saveAs": "tracks"},
        {"action": "state.set", "key": "protools.sdkTracks", "value": "{{tracks}}"},
        {"action": "input.choose", "prompt": "Solo or unsolo which track?", "fromState": "protools.sdkTracks", "saveAs": "picked"},
        {"action": "ptsl.trackState", "tracks": "{{picked.itemTitle}}", "state": "Solo", "value": "Toggle"}],
        tags=["mixing", "sdk"], desc="Lists the session's tracks, read from Pro Tools' scripting interface, and solos or unsolos the one you pick. Nothing to type and nothing clicked in Pro Tools.",
        requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-toggle-arm", "Toggle record arm by name", [{"action": "ptsl.trackState", "tracks": "{{track}}", "state": "Record arm", "value": "Toggle"}],
        tags=["tracking", "sdk"], desc="Arm or disarm an audio, instrument or MIDI track for recording by name, through Pro Tools' scripting interface.",
        inputs=[{"key": "track", "type": "text", "prompt": "Track name", "default": "Lead Vox"}], requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-toggle-mute", "Toggle mute by name", [{"action": "ptsl.trackState", "tracks": "{{track}}", "state": "Mute", "value": "Toggle"}],
        tags=["mixing", "sdk"], desc="Mute or unmute a track by name, VCA masters included, through Pro Tools' scripting interface.",
        inputs=[SDK_TRACK], requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-unsolo-all", "Unsolo all", [
        {"action": "ptsl.tracks", "only": "Soloed", "saveAs": "soloed"},
        {"action": "flow.forEach", "items": "{{soloed}}", "as": "t", "steps": [
            {"action": "ptsl.trackState", "tracks": "{{t.name}}", "state": "Solo", "value": "Off"}]}],
        tags=["mixing", "sdk"], desc="Unsolo every soloed track through Pro Tools' scripting interface.", requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-select-tracks", "Select tracks by name", [{"action": "ptsl.selectTracks", "tracks": "{{tracks}}", "mode": "Replace"}],
        tags=["editing", "sdk"], desc="Select tracks by name, separated by commas, through Pro Tools' scripting interface.",
        inputs=[{"key": "tracks", "type": "text", "prompt": "Track names, separated by commas", "default": "Lead Vox, BGV 1"}], requires={"appVersion": ">=2023.9"}),
    # Batch 1 after the forum's most-asked SDK uses. Field and value names are from the SDK's own request types.
    cmd("pt-sdk-export-clips", "Export selected clips to the session", [
        {"action": "ptsl.session", "saveAs": "session"},
        {"action": "flow.if", "condition": {"var": "session.folder", "exists": False}, "then": [
            {"action": "flow.stop", "message": "Pro Tools didn't say where the session is. Save the session first."}]},
        {"action": "ptsl.send", "command": "ExportClipsAsFiles", "timeoutMs": 300000, "saveAs": "exported", "body": {
            "file_path": "{{session.folder}}/Bounced Files", "file_type": "{{fileType}}", "format": "EF_Interleaved",
            "bit_depth": "Bit24", "duplicate_names": "AutoRenaming", "enforce_avid_compatibility": False}},
        {"action": "system.notify", "title": "Clips exported", "message": "To {{session.folder}}/Bounced Files"}],
        tags=["delivery", "sdk"], desc="Exports the selected clips as interleaved 24-bit files into the session's Bounced Files folder, at the session's sample rate, renaming any that would clash.",
        inputs=[{"key": "fileType", "type": "choice", "prompt": "File type", "default": "WAV", "options": ["WAV", "AIFF"]}],
        requires={"appVersion": ">=2023.3"}),
    cmd("pt-sdk-rename-track", "Rename selected track", [
        {"action": "ptsl.tracks", "only": "Selected", "saveAs": "selected"},
        {"action": "flow.if", "condition": {"var": "selected.0.name", "exists": False}, "then": [
            {"action": "flow.stop", "message": "Select a track first."}]},
        {"action": "input.prompt", "prompt": "New name for {{selected.0.name}}", "default": "{{selected.0.name}}", "saveAs": "newName"},
        {"action": "ptsl.send", "command": "RenameTargetTrack", "body": {"current_name": "{{selected.0.name}}", "new_name": "{{newName}}"}}],
        tags=["editing", "sdk"], desc="Renames the first selected track through Pro Tools' scripting interface, with no Rename window.",
        requires={"appVersion": ">=2023.3"}),
    cmd("pt-sdk-refresh-markers", "Refresh markers (SDK)", [
        {"action": "ptsl.send", "command": "GetMemoryLocations", "body": {"pagination_request": {"limit": 1000, "offset": 0}}, "saveAs": "locations"},
        {"action": "state.set", "key": "protools.markers", "value": "{{locations.memory_locations}}"}],
        tags=["editing", "sdk"], desc="Reads every marker and memory location for the Markers deck and phone list, without opening the Memory Locations window.",
        requires={"appVersion": ">=2023.3"}),
    cmd("pt-sdk-go-to-marker", "Go to marker by name (SDK)", [
        {"action": "flow.runCommand", "command": "pt-sdk-refresh-markers"},
        {"action": "input.choose", "prompt": "Go to which marker?", "fromState": "protools.markers", "saveAs": "marker"},
        {"action": "ptsl.send", "command": "SelectMemoryLocation", "body": {"number": "{{marker.number}}"}},
        {"action": "state.set", "key": "protools.selectedMarker", "value": "{{marker.number}}"}],
        tags=["editing", "sdk"], desc="Lists the session's markers by name and goes to the one you choose, through Pro Tools' scripting interface.",
        requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-add-marker", "Add marker named (SDK)", [
        {"action": "input.prompt", "prompt": "Marker name", "default": "Verse", "saveAs": "markerName"},
        {"action": "ptsl.send", "command": "GetTimelineSelection", "body": {"location_type": "TLType_Samples"}, "saveAs": "selection"},
        {"action": "ptsl.send", "command": "CreateMemoryLocation", "body": {
            "name": "{{markerName}}", "start_time": "{{selection.in_time}}", "end_time": "{{selection.in_time}}",
            "time_properties": "TP_Marker", "reference": "MLR_FollowTrackTimebase", "location": "MLC_MainRuler"}},
        {"action": "flow.runCommand", "command": "pt-sdk-refresh-markers"}],
        tags=["editing", "sdk"], desc="Adds a marker with the name you type at the start of the selection, with no dialog, and refreshes the Markers deck.",
        requires={"appVersion": ">=2023.9"}),
    cmd("pt-sdk-session-info", "Session info", [
        {"action": "ptsl.session", "saveAs": "session"},
        {"action": "state.set", "key": "protools.sessionInfo", "value": "{{session.summary}}"},
        {"action": "system.clipboardSet", "text": "{{session.name}}: {{session.summary}}"},
        {"action": "system.notify", "title": "{{session.name}}", "message": "{{session.summary}} (copied)"}],
        tags=["delivery", "sdk"], desc="Shows and copies the session's sample rate, bit depth and timecode rate, such as 48 kHz · 24-bit · 29.97 fps drop, and puts it on a key's label as protools.sessionInfo.",
        requires={"appVersion": ">=2023.3"}),
    cmd("pt-sdk-loop-toggle", "Loop playback on or off (SDK)", [
        {"action": "ptsl.send", "command": "GetPlaybackMode", "saveAs": "playback"},
        {"action": "flow.if", "condition": {"any": [{"var": "playback.current_settings.0", "equals": "PM_Loop"},
                                                    {"var": "playback.current_settings.1", "equals": "PM_Loop"}]},
         "then": [{"action": "ptsl.send", "command": "SetPlaybackMode", "body": {"playback_mode": "PM_Normal"}},
                  {"action": "state.set", "key": "protools.loop", "value": False}],
         "else": [{"action": "ptsl.send", "command": "SetPlaybackMode", "body": {"playback_mode": "PM_Loop"}},
                  {"action": "state.set", "key": "protools.loop", "value": True}]}],
        tags=["tracking", "editing", "sdk"], desc="Turns Loop Playback on or off through Pro Tools' scripting interface, and lights its key at once.",
        requires={"appVersion": ">=2023.3"}),
    cmd("pt-sdk-unmute-all", "Unmute all (SDK)", [
        {"action": "ptsl.tracks", "only": "Muted", "saveAs": "muted"},
        {"action": "flow.forEach", "items": "{{muted}}", "as": "t", "steps": [
            {"action": "ptsl.trackState", "tracks": "{{t.name}}", "state": "Mute", "value": "Off"}]}],
        tags=["mixing", "sdk"], desc="Unmutes every muted track through Pro Tools' scripting interface.", requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-show-all", "Show all tracks (SDK)", [
        {"action": "ptsl.tracks", "only": "Hidden", "saveAs": "hidden"},
        {"action": "flow.forEach", "items": "{{hidden}}", "as": "t", "steps": [
            {"action": "ptsl.trackState", "tracks": "{{t.name}}", "state": "Hidden", "value": "Off"}]}],
        tags=["editing", "mixing", "sdk"], desc="Shows every hidden track through Pro Tools' scripting interface.", requires={"appVersion": ">=2023.12"}),
    cmd("pt-sdk-print-mix", "Print mix (SDK)", [
        {"action": "ptsl.session", "saveAs": "session"},
        {"action": "flow.if", "condition": {"var": "session.sampleRate", "exists": False},
         "then": [{"action": "flow.stop", "message": "Pro Tools didn't give the session's sample rate. Open a session and try again."}]},
        {"action": "ptsl.send", "command": "ExportMix", "timeoutMs": 3600000, "body": {
            "file_name": "{{session.name}} {{fileName}}", "file_type": "EM_{{fileType}}",
            "mix_source_list": [{"source_type": "Output", "name": "{{output}}"}],
            "audio_info": {"compression_type": "CT_PCM", "export_format": "EF_Interleaved", "bit_depth": "Bit24",
                           "sample_rate": "SR_{{session.sampleRate}}", "delivery_format": "EM_DF_FilePerMixSource"},
            "location_info": {"file_destination": "EM_FD_SessionFolder", "import_after_bounce": "TB_False"},
            "offline_bounce": "TB_{{offline}}"}},
        {"action": "system.notify", "title": "Mix printed", "message": "{{session.name}} {{fileName}}, in the session folder"}],
        tags=["mixing", "delivery", "sdk"],
        desc="Bounces the mix through Pro Tools' scripting interface, with no Bounce Mix window: an interleaved 24-bit file at the session's sample rate, named after the session, into the session's folder (Bounced Files, we expect). Faster than real time when offline is on. The output must be named as Pro Tools names it, such as Out 1-2. Not yet tried in Pro Tools.",
        inputs=[{"key": "fileType", "type": "choice", "prompt": "File type", "default": "WAV", "options": ["WAV", "AIFF"]},
                {"key": "fileName", "type": "text", "prompt": "Add to the session's name", "default": "Mix"},
                {"key": "output", "type": "text", "prompt": "Output to print, as Pro Tools names it", "default": "Out 1-2"},
                {"key": "offline", "type": "choice", "prompt": "Offline (faster than real time)", "default": "True", "options": ["True", "False"]}],
        requires={"appVersion": ">=2023.3"}),
    cmd("pt-bounce-queue", "Bounce queue", [
        {"action": "ptsl.bouncePlan", "sessions": "{{sessions}}", "which": "{{which}}", "outputs": "{{outputs}}", "buses": "{{buses}}",
         "fileType": "{{fileType}}", "skipLabel": "{{skipLabel}}", "saveAs": "plan"},
        {"action": "input.confirm", "prompt": "{{plan.summary}}\n\nStart?"},
        {"action": "ptsl.bounceQueue", "plan": "{{plan}}", "offline": "{{offline}}", "closeOpen": True, "saveAs": "bounced"},
        {"action": "system.notify", "title": "Bounce queue finished", "message": "{{bounced.summary}}"}],
        tags=["delivery", "mixing", "sdk"],
        desc="Prints a folder of sessions unattended, through Pro Tools' scripting interface with no Bounce Mix window. It shows every file before it starts, opens each session in turn, prints each output and bus as an interleaved 24-bit file at the session's sample rate into Bounced Files next to the session, and closes the session without saving. If a bounce fails it goes on with the next, and the run log lists what printed and what didn't. Nothing is replaced: a name that's taken gets a number. It can skip folders with a Finder label you choose, such as green for finished songs. Not yet tried in Pro Tools.",
        inputs=[{"key": "sessions", "type": "file", "prompt": "Folder of sessions, or one session"},
                {"key": "which", "type": "choice", "prompt": "Sessions to print", "default": "Newest in each folder", "options": ["Newest in each folder", "All"]},
                {"key": "skipLabel", "type": "choice", "prompt": "Skip folders with this Finder label", "default": "None", "options": ["None", "Gray", "Green", "Purple", "Blue", "Yellow", "Red", "Orange"]},
                {"key": "outputs", "type": "text", "prompt": "Outputs to print, as Pro Tools names them, separated by commas", "default": "Out 1-2"},
                {"key": "buses", "type": "text", "prompt": "Stem buses to print, separated by commas (leave empty for none)", "default": ""},
                {"key": "fileType", "type": "choice", "prompt": "File type", "default": "WAV", "options": ["WAV", "AIFF"]},
                {"key": "offline", "type": "choice", "prompt": "Offline (faster than real time)", "default": "True", "options": ["True", "False"]}],
        requires={"appVersion": ">=2023.3"}),
]

# Track pinning (Pro Tools 2026.4 and later): Pin, Pin and Replace and Unpin are on a track name's right-click menu.
PIN_SRC = "From Avid's Pro Tools 2026.4 What's New guide; not yet tried in Pro Tools."
def pin_script(source, items, done):
    return """
%s
if (!track) throw new Error(%s);
const tried = [];
for (const item of %s) {
  try {
    track.titleButton.popupMenuSelect({ isRightClick: true, menuPath: [item] });
    log(item + ": " + track.name + "%s");
    return;
  } catch (e) { tried.push(item); }
}
throw new Error("The track name's right-click menu has no " + tried.join(" or ") + ". Pinning needs Pro Tools 2026.4 or later, with the track on screen in the Edit window.");
""" % (source[0], json.dumps(source[1]), json.dumps(items), done)
SELECTED = ('const track = sf.ui.proTools.selectedTrack;', "Select a track first.")
BY_NAME = ('const name = String(input.track || "").trim();\nconst track = name ? sf.ui.proTools.trackGetByName({ name }).track : null;',
           "No track by that name is on screen in the Edit window.")
pro_tools += [
    cmd("pt-pin-toggle", "Pin or unpin selected track", [], tags=["mixing", "editing"],
        desc="Pins the selected track at the top of the Edit window, or unpins it if it's pinned, from the track name's right-click menu. " + PIN_SRC,
        script=pin_script(SELECTED, ["Pin", "Unpin"], ""), requires={"appVersion": ">=2026.4"}),
    cmd("pt-pin-track", "Pin track by name", [], tags=["mixing", "editing"],
        desc="Pins a track by name, from its name's right-click menu, so it stays in view while you scroll. The track must be on screen. " + PIN_SRC,
        inputs=[{"key": "track", "type": "text", "prompt": "Track name", "default": "Lead Vox"}],
        script=pin_script(BY_NAME, ["Pin"], ""), requires={"appVersion": ">=2026.4"}),
    cmd("pt-pin-replace", "Pin and replace", [], tags=["mixing", "editing"],
        desc="Pins the selected track in place of the tracks pinned now, with Pin and Replace on the track name's right-click menu. " + PIN_SRC,
        script=pin_script(SELECTED, ["Pin and Replace"], ""), requires={"appVersion": ">=2026.4"}),
]

decks.append(("9e-sdk", relabel(deck("pt-sdk", "Pro Tools SDK", ["Unsolo all", "Unmute all (SDK)", "Show all tracks (SDK)", "Loop playback on or off (SDK)",
                                                         "Add marker named (SDK)", "Go to marker by name (SDK)", "Rename selected track", "Session info",
                                                         "Export selected clips to the session", "Print mix (SDK)", "Refresh markers (SDK)", "Solo a track from a list"]),
                       {"Unmute all (SDK)": "Unmute all", "Show all tracks (SDK)": "Show all", "Loop playback on or off (SDK)": "Loop",
                        "Add marker named (SDK)": "Add marker", "Go to marker by name (SDK)": "Go to marker", "Rename selected track": "Rename track",
                        "Export selected clips to the session": "Export clips", "Print mix (SDK)": "Print mix", "Refresh markers (SDK)": "Refresh markers",
                        "Solo a track from a list": "Solo track…"},
                       {"Solo a track from a list": "list.bullet", "Unsolo all": "s.circle", "Unmute all (SDK)": "speaker.wave.2", "Show all tracks (SDK)": "eye", "Loop playback on or off (SDK)": "repeat",
                        "Add marker named (SDK)": "flag", "Go to marker by name (SDK)": "arrow.right.to.line", "Rename selected track": "pencil",
                        "Session info": "info.circle", "Export selected clips to the session": "square.and.arrow.up", "Print mix (SDK)": "waveform",
                        "Refresh markers (SDK)": "arrow.clockwise"})))

# Track banks: a column per track, with its own solo, mute and record arm, lit as Pro Tools has them.
BANK = {"stateKey": "protools.mixTracks", "commandID": "pt-sdk-toggle-solo", "inputs": {"track": "{{itemTitle}}"},
        "emptyLabel": "Open a session in Pro Tools",
        "parts": [
            {"commandID": "pt-sdk-toggle-solo", "icon": "sf:s.circle", "litBy": "soloed", "litColor": "#5A4A0C", "litTextColor": "#FFD84A"},
            {"commandID": "pt-sdk-toggle-mute", "icon": "sf:m.circle", "litBy": "muted", "litColor": "#4A2A12", "litTextColor": "#FF9A4A"},
            {"commandID": "pt-sdk-toggle-arm", "icon": "sf:r.circle", "litBy": "recordArmed", "litColor": "#4A1F1F", "litTextColor": "#FF8A80", "onlyIf": "armable"}]}
BANK_LABELS = {"Unmute all (SDK)": "Unmute all"}
BANK_ICONS = {"Unsolo all": "s.circle", "Unmute all (SDK)": "speaker.wave.2"}
# Bounce queue is defined after the Delivery deck. While it runs its key counts: "5 of 12, 1 failed".
for _, d in decks:
    for b in d["buttons"]:
        if b["label"] == "Bounce queue":
            b.update({"commandID": "pt-bounce-queue", "icon": "sf:list.bullet", "stateRules": [
                {"key": "command.pt-bounce-queue.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5", "label": "{{bounce.progress}}"}]})
decks.append(("9f-track-bank", dict(relabel(deck("pt-track-bank", "Track bank", [None] * 9 + ["Unsolo all"] + [None] * 4 + ["Unmute all (SDK)"], rows=3, columns=5),
                                            BANK_LABELS, BANK_ICONS), list=BANK)))
decks.append(("9g-track-bank-xl", dict(relabel(deck("pt-track-bank-xl", "Track bank XL", [None] * 26 + ["Unsolo all", "Unmute all (SDK)", "Marker", "Loop playback on or off (SDK)", "Undo", "Play or stop"], rows=4, columns=8),
                                               dict(BANK_LABELS, **{"Loop playback on or off (SDK)": "Loop"}), dict(BANK_ICONS, **{"Loop playback on or off (SDK)": "repeat"})), list=BANK)))

write("pro-tools-starter", {"schemaVersion": 1, "id": "pro-tools-starter", "name": "Pro Tools starter", "app": PT, "version": "1.28.0",
      "author": "SonicFlow", "description": "Tracking, editing, mixing and delivery commands and decks for Pro Tools.", "permissions": [],
      "stateWatches": [
        {"key": "protools.loop", "app": PT, "menu": ["Options", "Loop Playback"], "label": "Loop Playback is on"},
        {"key": "protools.click", "app": PT, "menu": ["Options", "Click"], "label": "Click is on"},
        {"key": "protools.mixTracks", "app": PT, "menu": [], "action": "ptsl.tracks", "params": {"only": "Mix"}, "label": "The session's tracks, with solo, mute and record arm"}],
      "tags": ["tracking", "editing", "mixing", "delivery", "stream-deck", "post"],
      "changes": [
        {"version": "1.28.0", "date": "2026-12-24", "notes": ["Bounce queue can skip folders with a Finder label you choose. It doesn't follow links, and won't search a whole startup disk. Not yet tried in Pro Tools."]},
        {"version": "1.27.0", "date": "2026-12-24", "notes": ["Bounce queue prints a folder of sessions unattended through Pro Tools' scripting interface: it shows the plan first, goes on past a failed bounce and lists what printed. Its key on the Delivery deck counts as it goes. Not yet tried in Pro Tools."]},
        {"version": "1.26.0", "date": "2026-12-24", "notes": ["Icons of their own for 20 commands that showed scissors or a fader, such as a flag for Add marker named and a pin for Pin track by name."]},
        {"version": "1.25.0", "date": "2026-12-23", "notes": ["Track bank and Track bank XL decks: a column of keys per track with its own solo, mute and record arm, lit as Pro Tools has them, four tracks at a time on a 15-key Stream Deck and eight on an XL. They follow changes made in Pro Tools within about two seconds. Needs Pro Tools 2023.12 or later.", "Toggle record arm by name.", "Toggle solo, mute and record arm take a track name with a comma in it. Not yet tried in Pro Tools."]},
        {"version": "1.24.0", "date": "2026-12-16", "notes": ["Print mix (SDK) bounces the mix through Pro Tools' scripting interface, with no Bounce Mix window: interleaved 24-bit WAV or AIFF at the session's sample rate, named after the session, offline if you like. It takes the Select tracks key's place on the Pro Tools SDK deck. Not yet tried in Pro Tools.", "The Pro Tools SDK deck's keys now run their commands: in 1.21.0 to 1.23.0 they had labels and icons but no command.", "Pin or unpin selected track, Pin track by name and Pin and replace, for Pro Tools 2026.4 and later, from the track name's right-click menu. Not yet tried in Pro Tools."]},
        {"version": "1.23.0", "date": "2026-12-15", "notes": ["Solo a track from a list: pick from the session's tracks, read through Pro Tools' scripting interface, on the Pro Tools SDK deck. Not yet tried in Pro Tools."]},
        {"version": "1.22.0", "date": "2026-12-15", "notes": ["Through Pro Tools' scripting interface: Export selected clips to the session (WAV or AIFF into Bounced Files), Rename selected track, Add marker named, Go to marker by name, Refresh markers without opening Memory Locations, Session info (copied and shown on a key), Loop playback on or off with its key lit at once, Unmute all and Show all tracks. Not yet tried in Pro Tools."]},
        {"version": "1.21.0", "date": "2026-12-15", "notes": ["Toggle solo by name, Toggle mute by name, Unsolo all and Select tracks by name work through Pro Tools' scripting interface (Pro Tools 2023.9 or 2023.12 and later): by track name, VCA masters included, with nothing on screen. Not yet tried in Pro Tools."]},
        {"version": "1.20.0", "date": "2026-12-15", "notes": ["Send to RX finds RX Connect by name (RX 10 Connect to RX 12 Connect) under Noise Reduction or iZotope, however the AudioSuite menu is organised, and chooses Repair before Send. Render RX Connect renders what RX sends back. Not yet tried in Pro Tools."]},
        {"version": "1.19.0", "date": "2026-12-15", "notes": ["Commit up to insert and Freeze up to insert choose Commit or Freeze Up To This Insert on an insert's right-click menu. Commit with settings fills in Commit Tracks (what to commit, the source tracks, and its checkboxes) and clicks OK. Not yet tried in Pro Tools."]},
        {"version": "1.18.0", "date": "2026-12-15", "notes": ["Copy inserts to selected tracks puts the plug-ins on inserts A to E of the first selected track onto the same inserts of the others, by name, without their settings. Freeze or unfreeze tracks chooses Track > Freeze or Unfreeze, whichever applies. Not yet tried in Pro Tools."]},
        {"version": "1.17.0", "date": "2026-12-15", "notes": ["A Markers and tracks layout for phones: a scrolling list of markers and one of tracks, by name, each row going to the marker or selecting the track and lit while it's the current one, with Refresh keys, Add marker, Nudge earlier and later, and nudge set to 1 frame or 100 ms.", "Next marker and Previous marker go to the location after or before the current one, in number order; the Markers deck has keys for them. Go to marker by name asks which marker, from the list Memory Locations shows. Not yet tried in Pro Tools."]},
        {"version": "1.16.0", "date": "2026-12-15", "notes": ["A Markers deck, on Stream Decks and phones: a key for each marker and memory location, by name, that goes to it, with Refresh, Add marker and the Memory Locations window. Refresh markers reads them from Window > Memory Locations. Not yet tried in Pro Tools."]},
        {"version": "1.15.0", "date": "2026-12-15", "notes": ["Set nudge sets the Edit window's nudge value, choosing the time scale from how the value is written, with presets for 1 frame, 1 second, 100 ms and 10 ms. Not yet tried in Pro Tools."]},
        {"version": "1.14.0", "date": "2026-12-15", "notes": ["A Tracks deck: a key for each track the Edit window shows, by name, that selects it and lights while it's selected, with More when there are more tracks than keys. Refresh track names reads the names again after tracks change. Not yet tried in Pro Tools."]},
        {"version": "1.13.0", "date": "2026-12-14", "notes": ["Window layout by name recalls a window configuration from Window > Configurations, with no numeric keypad, and Window configuration list, New window configuration and Update window configuration go with it.", "Pro Tools Search, Select track by name and Go to marker by name, through Window > Pro Tools Search (Pro Tools 2022.4 and later), with AudioSuite presets for Reverse, Normalize, Gain, Time Shift and Pitch Shift. Not yet tried in Pro Tools."]},
        {"version": "1.12.0", "date": "2026-12-14", "notes": ["A Pro Tools inserts surface for phones: choose Insert A to E at the top, then bypass it or put EQ3, Dyn3, Channel Strip, D-Verb, Mod Delay or Trim on it."]},
        {"version": "1.11.0", "date": "2026-12-14", "notes": ["An All commands deck: a key for each kind of command (tracking, editing, mixing and so on) opens 5 x 3 pages holding every command in the pack, with More and Back keys. The pages aren't phone tabs. Commands that weren't on a deck before have icons of their own."]},
        {"version": "1.10.0", "date": "2026-12-14", "notes": ["Buffer size sets Playback Engine's H/W Buffer Size, with Tracking (64) and Mixing (1024) presets.",
            "Insert plug-in puts any plug-in on the first free insert, or one you choose, finding it by name however your insert menu is organised. Presets and a Plug-ins deck for EQ3 7-Band, Dyn3 Compressor/Limiter, Channel Strip, D-Verb, Mod Delay III and Trim. Insert EQ3 and Insert Dyn3 compressor find their plug-in the same way.",
            "Select unused clips and Clear clip gain, on the Session deck in place of Save session and Mix or Edit window, which are on the Delivery deck.",
            "Save as next version also checks the name took, and finds the name field in any open dialog or sheet."]},
        {"version": "1.9.0", "date": "2026-12-14", "notes": ["A Session deck: hide floating windows, move to new folder, scroll to track, commit track, rename clips, and window layouts 1 to 4 (Window layout, with presets 1 to 5).",
            "Save as next version: Mix v12 becomes Mix v13, on the Delivery deck."]},
        {"version": "1.8.2", "date": "2026-12-14", "notes": ["Insert EQ3 and Insert Dyn3 compressor look under \"multichannel plugin\" on stereo tracks, where Pro Tools lists stereo plug-ins."]},
        {"version": "1.8.1", "date": "2026-12-14", "notes": ["The tracking surface says it's for Pro Tools, so setup offers it on a phone you pair."]},
        {"version": "1.8.0", "date": "2026-12-14", "notes": ["Loop on and Click off show whether Loop Playback and the click are on, read from Pro Tools' Options menu while it's in front.",
            "A Pedal deck for the Stream Deck Pedal: play or stop, quick punch and marker.",
            "A Pro Tools tracking surface for phones: transport, record arm, loop, click, marker, new playlist, undo and save, as big keys, and a key that shows the Mixing deck."]},
        {"version": "1.7.1", "date": "2026-12-14", "notes": ["Every deck key has an icon, an SF Symbol drawn on the Stream Deck and on phones."]},
        {"version": "1.7.0", "date": "2026-12-13", "notes": [
          "Edit modes (Shuffle, Slip, Spot, Grid) and edit tools (Smart, Selector, Grabber, Trim, Zoomer, Pencil, Scrubber), with a Tools deck.",
          "Track taller and shorter, and next and previous track view, on the selected tracks."]},
        {"version": "1.6.0", "date": "2026-12-13", "notes": [
          "Bypass insert 1 to 10 on the selected track, with a preset for each.",
          "Go to memory location: presets for 1 to 9, or type any number.",
          "Invert clip polarity through AudioSuite."]},
        {"version": "1.5.0", "date": "2026-12-13", "notes": [
          "Clip gain up and down, also on a Stream Deck + dial in place of Undo (still a key).",
          "Reverse clip and Normalize clip through AudioSuite."]},
        {"version": "1.4.0", "date": "2026-12-13", "notes": [
          "Insert EQ3 and Insert Dyn3 compressor put the plug-in on the first free insert of the selected track.",
          "Plug-in menus spelled \"plug-in\" work in Pro Tools before 2024.10."]},
        {"version": "1.3.0", "date": "2026-12-13", "notes": ["The Tracking deck is what Pro Tools shows when it comes forward."]}],
      # Like SoundFlow's default keys: 1-0 open inserts 1-10 on the selected track. Off until turned on in Triggers.
      "shortcuts": [{"key": str(n % 10), "commandID": f"pt-open-insert-{n}", "window": "Edit: *"} for n in range(1, 11)]},
      pro_tools, decks + all_commands("pt", pro_tools, PT), pt_fixes,
      [surface("pt-tracking-phone", "Pro Tools tracking (phone)", "Tracking",
               ["Play or stop", "Record arm selected", "Loop on", "Click off", "Marker", "New playlist", "Undo", "Save session"], pro_tools,
               opens=[("Mixing deck", "pt-mixing", "slider.vertical.3")], app=PT),
       # One layout for inserts A to E: choose the insert above the keys, and every key acts on it.
       preset_surface("pt-inserts-phone", "Pro Tools inserts (phone)", "Insert {{slot}} on the selected track",
                      [("Bypass {{slot}}", "pt-bypass-insert", "power"),
                       ("EQ3 on {{slot}}", "pt-insert-plugin#eq3", "slider.horizontal.3"),
                       ("Dyn3 on {{slot}}", "pt-insert-plugin#dyn3", "waveform.path"),
                       ("Channel Strip on {{slot}}", "pt-insert-plugin#channel-strip", "slider.vertical.3"),
                       ("D-Verb on {{slot}}", "pt-insert-plugin#d-verb", "waveform"),
                       ("Mod Delay on {{slot}}", "pt-insert-plugin#mod-delay", "repeat"),
                       ("Trim on {{slot}}", "pt-insert-plugin#trim", "speaker.wave.2")],
                      [(f"Insert {l}", {"insert": n, "slot": l}) for n, l in enumerate("ABCDE", start=1)], PT),
       pt_lists_phone()])
write("studio-utilities", {"schemaVersion": 1, "id": "studio-utilities", "name": "Studio utilities", "version": "1.0.0", "author": "SonicFlow",
      "description": "Session folders, archiving and test commands. Work with any DAW.", "permissions": ["shell"],
      "tags": ["files", "archiving", "any-daw"],
      "changes": [{"version": "1.0.0", "date": "2026-12-13", "notes": ["First version."]}]}, utilities)
write("logic-pro-starter", {"schemaVersion": 1, "id": "logic-pro-starter", "name": "Logic Pro starter", "app": LOGIC, "version": "1.14.1",
      "author": "SonicFlow", "description": "Tracking, editing and bounce commands for Logic Pro 11 and later, using its default key commands.",
      "permissions": [], "tags": ["tracking", "editing", "bounce"],
      "changes": [{"version": "1.14.1", "date": "2026-12-25", "notes": [
                      "Bounce queue has been run in Logic Pro 13.0.1 with short queues. A project with missing audio no longer stops it: it's named and left out, and the rest still print."]},
                  {"version": "1.14.0", "date": "2026-12-25", "notes": [
                      "Bounce queue bounces a folder of projects while you're away, and its key, on a new Delivery deck, counts as it goes."]},
                  {"version": "1.13.1", "date": "2026-12-25", "notes": [
                      "Insert plug-in stops with a message when Logic's plug-in search doesn't open or has no plug-in by that name. Before, it said it had worked.",
                      "22 more commands were tried in Logic Pro 13.0.1, such as Load patch by name, Buffer size, Go to marker and Screenset. The bounce, export and Save track as patch commands were tried as far as their windows. Record, Capture recording and Quick swipe comping aren't confirmed yet."]},
                  {"version": "1.13.0", "date": "2026-12-24", "notes": [
                      "Most commands run in Logic Pro 13.0.1. Track zoom, Clear or recall solo and Loop regions, which have no menu item, press the key your Logic has for them.",
                      "Fixed: Insert plug-in didn't find its menu item, and Load patch by name didn't load the patch. Create folder stack uses the Track menu in Logic 13.",
                      "Time signature stops on Logic 13, where its key can turn every track off."]},
                  {"version": "1.12.0", "date": "2026-12-24", "notes": [
                      "Checked against Logic Pro 13.0.1's own menus and key commands. 31 commands, such as Find track, Split at locators and Next marker, choose Logic's menu item and only press the key when there is none, so a changed or older set of key commands can't make them do something else.",
                      "Fixed: Create folder stack (Shift-Command-H) and Loop regions (L, in every version). In Logic 13, Loop regions converted loops to regions.",
                      "Buffer size finds its pop-up, which Logic leaves without a name, and Save track as patch right-clicks the track's header instead of the channel strip in the inspector. Not yet tried again in Logic.",
                      "Icons of their own for the patch commands, Show Library and Open mixer window."]},
                  {"version": "1.11.0", "date": "2026-12-15", "notes": ["Next patch and Previous patch press ] and [. Load patch by name chooses Name Contains in Logic 13's Browser search, since Return there searches by description (Sounds like), and Save track as patch chooses Save as Patch by its exact name. Not yet tried in Logic."]},
                  {"version": "1.10.0", "date": "2026-12-15", "notes": ["Show Library opens the patch Library (Y before Logic Pro 13; the Browser, B, in 13). In Logic 13, Load patch by name searches the Browser and loads the first match on the selected track, and Save track as patch right-clicks the track's header. Not yet tried in Logic."]},
                  {"version": "1.9.0", "date": "2026-12-15", "notes": ["Track zoom in, out and reset, Reset zoom on all tracks, and Loop regions on or off press the right key for your Logic Pro: track zoom moved to Option-Command in 12.3, and Loop regions to Control-L in 13. Toggle track zoom is offered before 12.3 only. Not yet tried in Logic Pro."]},
                  {"version": "1.8.0", "date": "2026-12-15", "notes": ["Show Smart Controls and Show Flex Pitch/Time press the right key for your Logic Pro: B and Command-F before 13, Y and F in 13. Show Browser opens Logic Pro 13's Browser. Not yet tried in Logic Pro."]},
                  {"version": "1.7.0", "date": "2026-12-15", "notes": ["Buffer size sets Settings > Audio > Devices' I/O Buffer Size and clicks Apply when Logic offers it, with Recording (64) and Mixing (1024) presets. Not yet tried in Logic Pro."]},
                  {"version": "1.6.0", "date": "2026-12-14", "notes": ["An All commands deck: a key for each kind of command (tracking, editing, mixing and so on) opens 5 x 3 pages holding every command in the pack, with More and Back keys. The pages aren't phone tabs. Commands that weren't on a deck before have icons of their own."]},
        {"version": "1.5.0", "date": "2026-12-14", "notes": ["Insert plug-in adds a plug-in by name through Mix > Search and Add Plug-in (Logic Pro 11.1 and later), with presets and a Plug-ins deck for Channel EQ, Compressor, ChromaVerb, Tape Delay, Limiter and Gain."]},
        {"version": "1.4.1", "date": "2026-12-14", "notes": ["Save as next version checks the name took, and finds the name field in any open dialog or sheet."]},
        {"version": "1.4.0", "date": "2026-12-14", "notes": ["Screenset recalls screenset 1 to 9 with its number key, with presets for 1 to 5 and a Screensets deck.",
            "Save as next version: Mix v12 becomes Mix v13."]},
        {"version": "1.3.0", "date": "2026-12-14", "notes": ["A Logic tracking surface for phones: play, record, cycle, click, count-in, marker, undo and save as big keys, and a key that shows the Mixing deck. Setup offers it on a phone you pair."]},
        {"version": "1.2.0", "date": "2026-12-14", "notes": [
            "About 90 more commands from Apple's default key commands: transport and locators, markers (Go to marker has presets for 1 to 9), take folders and comping, track alternatives, automation modes (one command with presets for every track), channel strip settings, stacks, region edits and nudge values.",
            "Three 5 x 3 decks, the size of a Stream Deck MK.2: Transport and markers, Comping and alternatives, and Mixing.",
            "Keys that differ between Apple's Logic Pro 11.2 and 13.0 tables are left out for now: Browser, Smart Controls, track zoom, region loop and Show Flex."]},
        {"version": "1.1.1", "date": "2026-12-14", "notes": ["Every deck key has an icon, an SF Symbol drawn on the Stream Deck and on phones."]}, {"version": "1.1.0", "date": "2026-12-13", "notes": ["The Tracking deck is what Logic Pro shows when it comes forward."]}]}, logic, logic_decks + all_commands("logic", logic, LOGIC), logic_fixes,
      [surface("logic-tracking-phone", "Logic tracking (phone)", "Tracking",
               ["Play or stop", "Record", "Cycle on or off", "Click on or off", "Count-in on or off", "Marker", "Undo", "Save project"], logic,
               opens=[("Mixing deck", "logic-mixing", "slider.vertical.3")], app=LOGIC)])
# Live starter 1.9: commands with no key, or keys new in Live 12.x, from the Live 12 manual and release notes.
LIVE_RN = "From Ableton's Live 12 manual and release notes."
def lm(id, name, path, tags, desc, **kw): return cmd(id, name, [menu(*path)], app=LIVE, tags=tags, desc=desc + " " + LIVE_RN, **kw)
live += [
    lak("live-undo-history", "Undo history", "cmd+opt+z", ["editing"], "Shows or hides the Undo History, where any earlier step can be gone back to."),
    cmd("live-copy-time", "Copy time", [{"action": "keys.press", "key": "cmd+shift+c", "appVersions": ">=12.4"},
                                        dict(menu("Edit", "Copy Time"), appVersions="<12.4")], app=LIVE, tags=["editing"],
        desc="In Arrangement View: copies the selected time on every track. Command-Shift-C from Live 12.4, where it stopped capturing MIDI; Edit > Copy Time before. " + LIVE_RN),
    lak("live-paste-time", "Paste time", "cmd+shift+v", ["editing"], "In Arrangement View: pastes copied time at the insert marker, moving what follows later."),
    lak("live-delete-time", "Delete time", "cmd+shift+delete", ["editing"], "In Arrangement View: deletes the selected time on every track and closes the gap."),
    lm("live-consolidate-time-scene", "Consolidate time to new scene", ["Create", "Consolidate Time to New Scene"], ["editing"],
       "In Arrangement View: makes a new Session scene from the selected time, one clip per track."),
    lm("live-slice-midi", "Slice to new MIDI track", ["Create", "Slice to New MIDI Track"], ["editing"],
       "Needs an audio clip selected. Live asks how to slice, then makes a Drum Rack track that plays the slices."),
    lm("live-harmony-midi", "Convert harmony to new MIDI track", ["Create", "Convert Harmony to New MIDI Track"], ["editing"],
       "Needs an audio clip selected: chords to MIDI notes on a new track."),
    lm("live-melody-midi", "Convert melody to new MIDI track", ["Create", "Convert Melody to New MIDI Track"], ["editing"],
       "Needs an audio clip selected: a melody to MIDI notes on a new track."),
    lm("live-drums-midi", "Convert drums to new MIDI track", ["Create", "Convert Drums to New MIDI Track"], ["editing"],
       "Needs an audio clip selected: kick, snare and hi-hat hits to MIDI notes on a new track."),
    lm("live-chase-midi", "Chase MIDI notes", ["Options", "Chase MIDI Notes"], ["tracking"],
       "On or off: whether playback starting in the middle of a long MIDI note plays it."),
]
# Track-header context menu commands: Live gives them no key or menu bar item. They right-click the header of the
# track you name, so selected tracks stay selected. The header's accessibility name is a guess until the
# live-track-context probe runs on a Mac.
def ltc(id, name, item, tags, desc, **kw):
    return cmd(id, name, [{"action": "app.activate", "app": LIVE},
                          {"action": "ui.rightClick", "target": {"label": "{{track}}"}, "item": item}],
               app=LIVE, tags=tags, desc=desc + " Not yet tried in Live. " + LIVE_RN,
               inputs=[{"key": "track", "type": "text", "prompt": "Track name, as its header shows it (* for any characters)", "default": "1-Audio"}], **kw)
live += [
    ltc("live-link-tracks", "Link tracks", "Link Tracks", ["editing"],
        "Select the tracks first, then name one of them: chooses Link Tracks on its header, so edits to one track's clips go to the others too."),
    ltc("live-unlink-tracks", "Unlink tracks", "Unlink Track*", ["editing"],
        "Chooses Unlink Track(s) on the named track's header."),
    ltc("live-bounce-in-place", "Bounce track in place", "Bounce Track in Place", ["mixing"],
        "Chooses Bounce Track in Place on the named track's header: renders it to audio on the same track. Live 12.2 and later.",
        requires={"appVersion": ">=12.2"}),
]
# Live 11 has no key for these, or no such view (Live 11 and 12 manuals, and the Live 12.0 release notes).
LIVE_12_ONLY = {"live-metronome", "live-freeze", "live-clip-view", "live-device-view"}
for c in live:
    if c["id"] in LIVE_12_ONLY: c["requires"] = {"appVersion": ">=12"}
    # Bounce to New Track came in Live 12.2 (Live 12 release notes).
    if c["id"] == "live-bounce": c["requires"] = {"appVersion": ">=12.2"}
# With the Computer MIDI Keyboard on (Options > Computer MIDI Keyboard, M), Live plays notes from the letter rows
# instead of running their shortcuts. Live 12 runs them with Shift added (Live 12 manual, Computer MIDI Keyboard),
# except U, where Shift-U is Collapse/Unfold All; Live 11 has no way round it. So each letter command reads the menu
# tick first, and presses the plain letter when the tick can't be read. B, on the bottom row, isn't taken.
MIDI_KEYS_MENU = ["Options", "Computer MIDI Keyboard"]
MIDI_KEYS_OFF = "Turn off Live's Computer MIDI Keyboard (press M) first: while it's on, Live plays this key as a note."
for c in live:
    st = c.get("steps", [])
    if len(st) != 1 or st[0].get("action") != "keys.press" or not re.fullmatch(r"[a-z]", st[0].get("key", "")) or st[0]["key"] == "b":
        continue
    k = st[0]["key"]
    on = ([{"action": "flow.stop", "message": MIDI_KEYS_OFF}] if k == "u" else
          [{"action": "keys.press", "key": "shift+" + k, "appVersions": ">=12"},
           {"action": "flow.stop", "message": MIDI_KEYS_OFF, "appVersions": "<12"}])
    c["steps"] = [
        {"action": "flow.try", "steps": [{"action": "menu.isChecked", "app": LIVE, "path": MIDI_KEYS_MENU, "saveAs": "midiKeyboard"}], "catch": []},
        {"action": "flow.if", "condition": {"var": "midiKeyboard", "equals": True}, "then": on, "else": [key(k)]}]
    c["description"] = (c.get("description") or "") + (" " if c.get("description") else "") + (
        "With the Computer MIDI Keyboard on, it asks you to turn that off first." if k == "u" else
        "With the Computer MIDI Keyboard on, it presses Shift-" + k.upper() + " in Live 12, as Live asks, and asks you to turn the keyboard off in Live 11.")
live.append(cmd("live-midi-keyboard", "Computer MIDI keyboard on or off", [key("m")], app=LIVE, tags=["tracking"],
    desc="Turns Live's Computer MIDI Keyboard on or off (M). While it's on, the letter keys play notes; the pack's letter commands then press Shift with the letter in Live 12."))
write("ableton-live-starter", {"schemaVersion": 1, "id": "ableton-live-starter", "name": "Ableton Live starter", "app": LIVE, "version": "1.10.0",
      "author": "SonicFlow", "description": "Arrangement, Session, editing, mixing and export commands for Ableton Live 12, using its default shortcuts.",
      "permissions": [], "tags": ["arrangement", "session", "editing", "export"],
      "changes": [{"version": "1.10.0", "date": "2026-12-24", "notes": ["Icons of their own for 10 commands that showed scissors, such as a piano for Convert drums to new MIDI track."]},
                  {"version": "1.9.0", "date": "2026-12-15", "notes": ["Undo history, Copy time, Paste time and Delete time, from Live 12's Edit and View menus. Copy time presses Command-Shift-C from Live 12.4 and chooses Edit > Copy Time before.", "Consolidate time to new scene, Slice to new MIDI track, Convert harmony, melody or drums to new MIDI track, and Chase MIDI notes, through Live's menus.", "Link tracks, Unlink tracks and Bounce track in place (Live 12.2) right-click the header of the track you name. Not yet tried in Live."]},
                  {"version": "1.8.0", "date": "2026-12-15", "notes": ["Letter-key commands, such as Solo track and Arm track, check Live's Computer MIDI Keyboard first: while it's on, they press Shift with the letter in Live 12, as Live asks, and ask you to turn it off in Live 11. Computer MIDI keyboard on or off presses M. Bounce to new track says it needs Live 12.2. Not yet tried in Live."]},
                  {"version": "1.7.0", "date": "2026-12-15", "notes": ["Follow playback presses Command-Shift-F on Live 11 and Option-Shift-F on Live 12. Metronome, Freeze track, Clip view and Device view say they need Live 12 instead of pressing a key Live 11 doesn't have."]},
        {"version": "1.6.0", "date": "2026-12-14", "notes": ["An All commands deck: a key for each kind of command (tracking, editing, mixing and so on) opens 5 x 3 pages holding every command in the pack, with More and Back keys. The pages aren't phone tabs. Commands that weren't on a deck before have icons of their own."]},
        {"version": "1.5.0", "date": "2026-12-14", "notes": ["Load device loads a device or plug-in by name from the browser's search onto the selected track, with presets and a Devices deck for EQ Eight, Compressor, Glue Compressor, Reverb, Delay and Utility."]},
        {"version": "1.4.1", "date": "2026-12-14", "notes": ["Save as next version checks the name took, and finds the name field in any open dialog or sheet."]},
        {"version": "1.4.0", "date": "2026-12-14", "notes": ["Save as next version: Mix v12 becomes Mix v13, through File > Save Live Set As."]},
        {"version": "1.3.0", "date": "2026-12-14", "notes": ["A Live arrangement surface for phones: play, record, metronome, loop, locator, Session or Arrangement, undo and save as big keys, and a key that shows the Mix and views deck. Setup offers it on a phone you pair."]},
        {"version": "1.2.1", "date": "2026-12-14", "notes": [
            "The 3 x 4 Arrange deck is now called Essentials, so it isn't mistaken for the 5 x 3 Arrangement deck. It is still what Live shows when it comes forward."]},
        {"version": "1.2.0", "date": "2026-12-14", "notes": [
            "About 55 more commands from the Live 12 manual's keyboard shortcuts: transport, locators and loop, views (browser, sends, returns, clip and device views), zoom and grid, launch quantization, Session View clips and scenes, Arrangement time edits, arm and solo, and Track on or off with presets for tracks 1 to 8.",
            "Three 5 x 3 decks, the size of a Stream Deck MK.2: Arrangement, Session, and Mix and views.",
            "Show mixer is now Mixer on or off, since the key shows or hides it. Session or Arrangement says it needs Use Tab to Move Focus off."]},
        {"version": "1.1.1", "date": "2026-12-14", "notes": ["Every deck key has an icon, an SF Symbol drawn on the Stream Deck and on phones."]}, {"version": "1.1.0", "date": "2026-12-13", "notes": ["The Arrange deck is what Live shows when it comes forward."]}]}, live, live_decks + all_commands("live", live, LIVE),
      surfaces=[surface("live-arrangement-phone", "Live arrangement (phone)", "Arrangement",
               ["Play or stop", "Arrangement record", "Metronome on or off", "Loop selection", "Add locator", "Session or Arrangement", "Undo", "Save Live Set"], live,
               opens=[("Mix and views deck", "live-mix", "slider.vertical.3")], app=LIVE)])
# MARK: Ableton Live over OSC (AbletonOSC)
# AbletonOSC (github.com/ideoforms/AbletonOSC, MIT) listens on UDP 11000 and replies to 11001. Indices are 0-based.
AOSC_SRC = "Needs AbletonOSC chosen as a Control Surface in Live. From AbletonOSC's README and source."
def osc(address, args=None, types=None):
    s = {"action": "osc.send", "host": "127.0.0.1", "port": 11000, "address": address}
    if args is not None: s["args"] = args
    if types: s["types"] = types
    return s
def aosc(id, name, steps, tags, desc, **kw): return cmd(id, name, steps, app=LIVE, tags=tags, desc=desc + " " + AOSC_SRC, **kw)
def calc(expression, save_as): return {"action": "system.calculate", "expression": expression, "saveAs": save_as}
# Track and scene numbers count from 1 in inputs and presets; AbletonOSC counts from 0.
TRACK_INDEX = calc("track - 1", "index")
def toggle(state_key, address, index=None):
    """Reads what Live last reported and sends the opposite."""
    on = ["{{index}}", 0] if index else [0]
    off = ["{{index}}", 1] if index else [1]
    return ([TRACK_INDEX] if index else []) + [{"action": "state.get", "key": state_key, "saveAs": "on"},
            {"action": "flow.if", "condition": {"var": "on"}, "then": [osc(address, on, "ii" if index else "i")],
             "else": [osc(address, off, "ii" if index else "i")]}]
TRACKS = [{"key": "track", "type": "number", "prompt": "Track number (1 is the first track)", "default": 1}]
track_presets = [{"id": str(n), "name": f"Track {n}", "inputs": {"track": n}} for n in range(1, 9)]
aosc_cmds = [
    aosc("aosc-play", "Play", [osc("/live/song/start_playing")], ["transport"], "Starts playback."),
    aosc("aosc-stop", "Stop", [osc("/live/song/stop_playing")], ["transport"], "Stops playback."),
    aosc("aosc-continue", "Continue", [osc("/live/song/continue_playing")], ["transport"], "Continues from where playback stopped."),
    aosc("aosc-record", "Arrangement record", toggle("live.recording", "/live/song/set/record_mode"), ["transport", "recording"],
         "Turns Arrangement record on or off, from what Live last reported."),
    aosc("aosc-session-record", "Session record", [osc("/live/song/trigger_session_record")], ["recording", "session"], "Starts or stops Session record."),
    aosc("aosc-metronome", "Metronome", toggle("live.metronome", "/live/song/set/metronome"), ["transport"], "Turns the metronome on or off."),
    aosc("aosc-loop", "Loop", toggle("live.loop", "/live/song/set/loop"), ["transport"], "Turns the Arrangement loop on or off."),
    aosc("aosc-tap", "Tap tempo", [osc("/live/song/tap_tempo")], ["transport"], "Taps the tempo."),
    aosc("aosc-stop-clips", "Stop all clips", [osc("/live/song/stop_all_clips")], ["session"], "Stops every playing clip."),
    aosc("aosc-undo", "Undo", [osc("/live/song/undo")], ["editing"], "Undoes the last change."),
    aosc("aosc-redo", "Redo", [osc("/live/song/redo")], ["editing"], "Redoes the last undone change."),
    aosc("aosc-scene", "Launch scene", [calc("scene - 1", "index"), osc("/live/scene/fire", ["{{index}}"], "i")], ["session"], "Launches a scene.",
         inputs=[{"key": "scene", "type": "number", "prompt": "Scene number (1 is the first scene)", "default": 1}],
         presets=[{"id": str(n), "name": f"Scene {n}", "inputs": {"scene": n}} for n in range(1, 9)]),
    aosc("aosc-tempo-up", "Tempo up", [{"action": "state.get", "key": "live.tempo", "default": 120, "saveAs": "tempo"},
                                       calc("clamp(round(tempo) + 1, 20, 999)", "tempo"), osc("/live/song/set/tempo", ["{{tempo}}"], "f")],
         ["transport"], "Raises the tempo by 1 BPM from what Live last reported."),
    aosc("aosc-tempo-down", "Tempo down", [{"action": "state.get", "key": "live.tempo", "default": 120, "saveAs": "tempo"},
                                           calc("clamp(round(tempo) - 1, 20, 999)", "tempo"), osc("/live/song/set/tempo", ["{{tempo}}"], "f")],
         ["transport"], "Lowers the tempo by 1 BPM from what Live last reported."),
    aosc("aosc-arm", "Arm track", toggle("live.track.{{index}}.arm", "/live/track/set/arm", index=True), ["recording"],
         "Arms or disarms a track, from what Live last reported.", inputs=TRACKS, presets=track_presets),
    aosc("aosc-mute", "Mute track", toggle("live.track.{{index}}.mute", "/live/track/set/mute", index=True), ["mixing"],
         "Mutes or unmutes a track.", inputs=TRACKS, presets=track_presets),
    aosc("aosc-solo", "Solo track", toggle("live.track.{{index}}.solo", "/live/track/set/solo", index=True), ["mixing"],
         "Solos or unsolos a track.", inputs=TRACKS, presets=track_presets),
    aosc("aosc-volume", "Track volume", [TRACK_INDEX, osc("/live/track/set/volume", ["{{index}}", "{{surfaceValue}}"], "if")], ["mixing"],
         "Sets a track's volume from a phone fader, 0 to 1 as Live's own fader runs.", inputs=TRACKS, presets=track_presets),
    aosc("aosc-pan", "Track pan", [TRACK_INDEX, calc("surfaceValue * 2 - 1", "pan"), osc("/live/track/set/panning", ["{{index}}", "{{pan}}"], "if")], ["mixing"],
         "Pans a track from a phone fader: the left end is hard left, the middle is centre.", inputs=TRACKS, presets=track_presets),
    aosc("aosc-select-track", "Select track", [TRACK_INDEX, osc("/live/view/set/selected_track", ["{{index}}"], "i")], ["mixing"],
         "Selects a track in Live, by number. The Tracks deck has a key for each track by name.", inputs=TRACKS, presets=track_presets),
    aosc("aosc-track-names", "Refresh track names", [osc("/live/song/get/track_names")], ["setup"],
         "Asks Live for its track names, for the Tracks deck. SonicFlow also asks when it starts and when AbletonOSC starts."),
    # Markers are Live's cue points. AbletonOSC has no listener for them, so changing one asks for the list again.
    aosc("aosc-marker", "Go to marker", [calc("marker - 1", "index"), osc("/live/song/cue_point/jump", ["{{index}}"], "i")], ["arrangement"],
         "Moves the playhead to a marker, by number, counting from 1 in the order Live lists them. The Markers deck has a key for each marker by name.",
         inputs=[{"key": "marker", "type": "number", "prompt": "Marker (from 1)", "default": 1}]),
    aosc("aosc-next-marker", "Next marker", [osc("/live/song/jump_to_next_cue")], ["arrangement"], "Moves the playhead to the next marker."),
    aosc("aosc-previous-marker", "Previous marker", [osc("/live/song/jump_to_prev_cue")], ["arrangement"], "Moves the playhead to the previous marker."),
    aosc("aosc-add-marker", "Add or delete marker", [osc("/live/song/cue_point/add_or_delete"), {"action": "wait.time", "ms": 150},
         osc("/live/song/get/cue_points")], ["arrangement"],
         "Adds a marker at the playhead, or deletes the one there, as Live's Add/Delete button does, then asks for the markers again."),
    aosc("aosc-marker-names", "Refresh markers", [osc("/live/song/get/cue_points")], ["setup"],
         "Asks Live for its markers, for the Markers deck. SonicFlow also asks when it starts and when AbletonOSC starts; ask again after renaming or moving markers in Live."),
    aosc("aosc-test", "Check AbletonOSC", [osc("/live/test")], ["setup"],
         "Sends AbletonOSC's test message. Live's status bar says Received OSC OK when AbletonOSC is running."),
    aosc("aosc-listen", "Listen to Live", [{"action": "osc.send", "host": "127.0.0.1", "port": 11000, "address": "/live/song/start_listen/is_playing"},
                                            {"action": "system.log", "message": "Asked Live to send its state again. SonicFlow also asks when it starts and when AbletonOSC starts."}],
         ["setup"], "Asks Live to send whether it's playing again. Use it if keys stop following Live, such as after opening another Set."),
]
SONG = [("is_playing", "live.playing", "Live is playing"), ("metronome", "live.metronome", "The metronome is on"),
        ("record_mode", "live.recording", "Arrangement record is on"), ("session_record", "live.sessionRecord", "Session record is on"),
        ("loop", "live.loop", "Loop is on"), ("tempo", "live.tempo", "Live's tempo")]
TRACK_PROPS = [("arm", "armed"), ("mute", "muted"), ("solo", "soloed"), ("volume", None)]
aosc_feedback = {
    "port": 11001,
    "test": {"name": "AbletonOSC", "address": "/live/test", "reply": "/live/test",
             "fix": "Open Live, then check that AbletonOSC is in Live's Remote Scripts folder and chosen as a Control Surface in Settings, Link, Tempo & MIDI (Tempo & MIDI from Live 12.4)."},
    "rules": [{"address": f"/live/song/get/{p}", "key": k, "label": l} for p, k, l in SONG]
           + [{"address": f"/live/track/get/{p}", "key": f"live.track.$1.{p}"} for p, _ in TRACK_PROPS]
           + [{"address": "/live/song/get/track_names", "key": "live.trackNames", "label": "Live's track names", "list": True},
              {"address": "/live/view/get/selected_track", "key": "live.selectedTrack", "label": "Live's selected track, from 0"},
              {"address": "/live/song/get/cue_points", "key": "live.markers", "label": "Live's markers, by name and time in beats", "fields": ["name", "time"]}]
           + [{"address": "/live/startup", "key": "live.connected", "label": "AbletonOSC has started"}],
    "subscribe": {"port": 11000, "resendOn": ["/live/startup"], "messages":
        [{"address": f"/live/song/start_listen/{p}"} for p, _, _ in SONG]
        + [{"address": f"/live/track/start_listen/{p}", "args": ["*"]} for p in ("arm", "mute", "solo")]
        + [{"address": "/live/track/start_listen/volume", "args": [n], "types": "i"} for n in range(8)]
        + [{"address": "/live/song/get/track_names"}, {"address": "/live/view/start_listen/selected_track"},
           {"address": "/live/song/get/cue_points"}]},
}
# Rebuild the subscribe list in Listen to Live from the same messages, so the two never differ.
aosc_cmds[-1]["steps"] = [dict(osc(m["address"], m.get("args"), m.get("types"))) for m in aosc_feedback["subscribe"]["messages"]] + [aosc_cmds[-1]["steps"][-1]]
aosc_cmds[-1]["desc"] = None
aosc_cmds[-1]["description"] = "Asks Live to send its state again: playing, record, metronome, loop, tempo, each track's arm, mute, solo and volume, the track names and the selected track. Use it if keys stop following Live, such as after opening another Set. " + AOSC_SRC
del aosc_cmds[-1]["desc"]

ON = {"color": "#1F3B35", "textColor": "#4FD1B5"}
RED = {"color": "#5A1F1A", "textColor": "#FF9B8C"}
def lit(key, look=ON): return [{"key": key, "equals": True, **look}]
aosc_ids = {c["name"]: c["id"] for c in aosc_cmds}
def aosc_button(deck_id, pos, label, ref, icon, rules=()):
    return {"id": f"{deck_id}-{pos}", "position": pos, "label": label, "commandID": ref, "icon": "sf:" + icon, "stateRules": list(rules)}
deck_keys = [
    ("Play", "aosc-play", "play.fill", lit("live.playing")), ("Stop", "aosc-stop", "stop.fill", []),
    ("Record", "aosc-record", "record.circle", lit("live.recording", RED)), ("Session rec", "aosc-session-record", "record.circle", lit("live.sessionRecord", RED)),
    ("Metronome", "aosc-metronome", "metronome", lit("live.metronome")),
    ("Scene 1", "aosc-scene#1", "play", []), ("Scene 2", "aosc-scene#2", "play", []), ("Scene 3", "aosc-scene#3", "play", []),
    ("Scene 4", "aosc-scene#4", "play", []), ("Stop clips", "aosc-stop-clips", "stop", []),
    ("Arm 1", "aosc-arm#1", "record.circle", lit("live.track.0.arm", RED)), ("Arm 2", "aosc-arm#2", "record.circle", lit("live.track.1.arm", RED)),
    ("Loop", "aosc-loop", "repeat", lit("live.loop")), ("Tap tempo", "aosc-tap", "hand.point.up.left", []), ("Undo", "aosc-undo", "arrow.uturn.backward", []),
]
aosc_deck = {"schemaVersion": 1, "id": "aosc-main", "name": "Live over OSC", "rows": 3, "columns": 5, "app": LIVE,
             "buttons": [aosc_button("aosc-main", i, l, r, ic, rules) for i, (l, r, ic, rules) in enumerate(deck_keys)]}

# Tracks: a key per track, by the names Live reports, that selects it. Refresh asks again after tracks change.
aosc_tracks = {"schemaVersion": 1, "id": "aosc-tracks", "name": "Tracks", "rows": 3, "columns": 5, "app": LIVE,
               "buttons": [aosc_button("aosc-tracks", 0, "Refresh", "aosc-track-names", "arrow.clockwise")],
               "list": {"stateKey": "live.trackNames", "commandID": "aosc-select-track", "icon": "sf:music.note.list",
                        "inputs": {"track": "{{itemIndex}}"}, "emptyLabel": "No tracks yet: press Refresh",
                        "selectedKey": "live.selectedTrack", "selectedValue": "{{itemIndex0}}"}}

# Markers: previous, next and add along the top, then a key per marker, by name, that jumps to it.
aosc_markers = {"schemaVersion": 1, "id": "aosc-markers", "name": "Markers", "rows": 3, "columns": 5, "app": LIVE,
                "buttons": [aosc_button("aosc-markers", 0, "Previous", "aosc-previous-marker", "chevron.left"),
                            aosc_button("aosc-markers", 1, "Next", "aosc-next-marker", "chevron.right"),
                            aosc_button("aosc-markers", 2, "Add or delete", "aosc-add-marker", "flag"),
                            aosc_button("aosc-markers", 3, "Refresh", "aosc-marker-names", "arrow.clockwise")],
                "list": {"stateKey": "live.markers", "commandID": "aosc-marker", "icon": "sf:flag",
                         "inputs": {"marker": "{{itemIndex}}"}, "emptyLabel": "No markers yet: press Add"}}

# Phone: transport across the top, then four tracks, each a fader that follows Live's own, with arm, mute and solo under it.
items = [{"id": "aosc-phone-title", "kind": "label", "x": 16, "y": 16, "width": 358, "height": 40, "label": "Live"}]
for i, (l, r, ic, rules) in enumerate([deck_keys[0], deck_keys[1], deck_keys[2], deck_keys[4]]):
    items.append({"id": f"aosc-phone-t{i}", "kind": "button", "x": 16 + i * 92, "y": 64, "width": 84, "height": 56, "label": l,
                  "commandID": r, "icon": "sf:" + ic, "stateRules": list(rules)})
for t in range(4):
    x = 16 + t * 92
    items.append({"id": f"aosc-phone-v{t}", "kind": "fader", "x": x, "y": 128, "width": 84, "height": 264, "label": f"Track {t + 1}",
                  "commandID": f"aosc-volume#{t + 1}", "valueFormat": "percent", "touch": "drag", "valueKey": f"live.track.{t}.volume"})
    for j, (what, ref, look, icon) in enumerate([("Arm", "aosc-arm", RED, "record.circle"), ("Mute", "aosc-mute", {"color": "#4A3A12", "textColor": "#F2A93B"}, "speaker.slash"),
                                                 ("Solo", "aosc-solo", {"color": "#12304A", "textColor": "#7CC4FF"}, "s.circle")]):
        items.append({"id": f"aosc-phone-{what.lower()}{t}", "kind": "button", "x": x, "y": 400 + j * 56, "width": 84, "height": 48, "label": what,
                      "commandID": f"{ref}#{t + 1}", "icon": "sf:" + icon, "stateRules": lit(f"live.track.{t}.{ref[5:]}", look)})
for n in range(4):
    items.append({"id": f"aosc-phone-s{n}", "kind": "button", "x": 16 + n * 92, "y": 576, "width": 84, "height": 56, "label": f"Scene {n + 1}",
                  "commandID": f"aosc-scene#{n + 1}", "icon": "sf:play", "stateRules": []})
# A second phone layout: Live's markers and tracks as lists, by name, with Previous, Next and Add or delete under them.
aosc_lists_phone = lists_phone("aosc-lists-phone", "aosc-lists", "Live markers and tracks (phone)", LIVE,
    dict(aosc_markers["list"], emptyLabel="No markers yet: press Refresh"), "aosc-marker-names", aosc_tracks["list"], "aosc-track-names",
    [("Previous", "aosc-previous-marker", "chevron.left"), ("Add or delete", "aosc-add-marker", "flag"), ("Next", "aosc-next-marker", "chevron.right")])
aosc_phone = {"schemaVersion": 1, "id": "aosc-phone", "name": "Live over OSC (phone)", "deckIDs": [], "showTransport": False, "showMixer": False,
              "device": "phone", "app": LIVE, "items": items}

write("ableton-live-osc", {"schemaVersion": 1, "id": "ableton-live-osc", "name": "Ableton Live over OSC", "app": LIVE, "version": "1.4.0",
      "author": "SonicFlow", "description": "Transport, scenes, arm, mute, solo and track volume for Ableton Live 11 and 12 through AbletonOSC, with keys and phone faders that follow Live. Needs AbletonOSC installed in Live.",
      "permissions": ["network"], "tags": ["live", "osc", "session", "mixing"], "oscFeedback": aosc_feedback,
      "changes": [{"version": "1.4.0", "date": "2026-12-15", "notes": ["A Live markers and tracks layout for phones: a scrolling list of Live's markers and one of its tracks, by name, with Refresh keys and Previous, Add or delete and Next under them. A marker's row moves the playhead to it; a track's row selects it and is lit while it's selected. From AbletonOSC's documentation and code; not yet tried with Live."]},
                  {"version": "1.3.0", "date": "2026-12-15", "notes": ["A Markers deck: a key for each of Live's markers, by name, that moves the playhead to it, with Previous, Next, Add or delete and Refresh. Go to marker, Next marker, Previous marker, Add or delete marker and Refresh markers are commands too. From AbletonOSC's documentation and code; not yet tried with Live."]},
                  {"version": "1.2.0", "date": "2026-12-14", "notes": ["A Tracks deck: a key for each of Live's tracks, by name, that selects it and lights while it's selected, with More when there are more tracks than keys. Refresh track names asks Live again after you add or rename tracks."]},
                  {"version": "1.1.0", "date": "2026-12-14", "notes": ["Tempo up, Tempo down and Track pan.", "Track and scene numbers count from 1, as Live shows them."]},
                  {"version": "1.0.1", "date": "2026-12-14", "notes": ["Check my DAW and `sonicflow-cli osc-check` say whether AbletonOSC is answering."]},
                  {"version": "1.0.0", "date": "2026-12-14", "notes": ["First version: 18 commands, a 5 x 3 deck and a phone surface with four track faders, all lit from what Live reports over AbletonOSC."]}]},
      aosc_cmds, [("live-osc", aosc_deck), ("live-tracks", aosc_tracks), ("live-markers", aosc_markers)], surfaces=[aosc_phone, aosc_lists_phone])

# iZotope RX: the Audio Editor's default Mac shortcuts, from the RX 11 manual's shortcut table (ch. 70); RX 12's
# release notes list no shortcut changes. The pack's app is the RX family, so it works with RX 10, 11 or 12.
RX = "com.izotope.RX"
RX_NOTE = " From the RX 11 manual's default shortcuts; not yet tried in RX."
# (name, open key, process key, Advanced only)
RX_MODULES = [("De-clip", "shift+1", "cmd+1", False), ("De-click", "shift+2", "cmd+2", False), ("De-hum", "shift+3", "cmd+3", False),
              ("Voice De-noise", "shift+4", "cmd+4", False), ("De-plosive", "shift+5", "cmd+5", False),
              ("Spectral Repair", "shift+6", "cmd+6", False), ("Deconstruct", "shift+7", "cmd+7", True), ("De-reverb", "shift+8", "cmd+8", False),
              ("Gain", "shift+alt+6", "alt+cmd+6", False), ("EQ", "shift+alt+7", "alt+cmd+7", False), ("Loudness", "shift+alt+4", "alt+cmd+4", False),
              ("Time & Pitch", "shift+alt+3", "alt+cmd+3", False), ("Resample", "shift+alt+9", "alt+cmd+9", False), ("Leveler", "shift+alt+0", "alt+cmd+0", True)]
def rx_id(name): return "rx-" + re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
rx = []
for name, open_key, run_key, adv in RX_MODULES:
    need = " Needs RX Advanced." if adv else ""
    rx.append(cmd(rx_id(name), name, [key(open_key)], app=RX, tags=["editing"],
                  desc=f"Opens the {name} module window." + need + RX_NOTE))
    rx.append(cmd(rx_id(name) + "-render", f"Render {name}", [key(run_key)], app=RX, tags=["editing"],
                  desc=f"Processes the selection with {name}'s current settings, without opening its window." + need + RX_NOTE))
rx += [
    cmd("rx-learn-voice-de-noise", "Learn Voice De-noise", [key("shift+alt+cmd+5")], app=RX, tags=["editing"],
        desc="Learns the noise profile for Voice De-noise from the selection." + RX_NOTE),
    cmd("rx-suggest-de-hum", "Suggest De-hum", [key("shift+alt+cmd+4")], app=RX, tags=["editing"],
        desc="Asks De-hum to suggest settings for the selection." + RX_NOTE),
    cmd("rx-repair-assistant", "Repair Assistant", [click("button", "Repair Assistant")], app=RX, tags=["editing"],
        desc="Opens Repair Assistant from its button at the top right of the window. It has no default key. Not yet tried in RX."),
    cmd("rx-send-back", "Send back to your DAW", [key("cmd+return")], app=RX, tags=["delivery"],
        desc="Sends the RX Connect clips back to Pro Tools or another host. Then render RX Connect there." + RX_NOTE),
    cmd("rx-discard-connect", "Discard Connect clips", [key("cmd+delete")], app=RX, tags=["delivery"],
        desc="Throws away the clips RX Connect sent, without sending them back." + RX_NOTE),
    cmd("rx-batch", "Batch Processor", [key("cmd+b")], app=RX, tags=["delivery"], desc="Opens the Batch Processing window." + RX_NOTE),
    cmd("rx-module-chain", "Module Chain", [key("c")], app=RX, tags=["editing"], desc="Shows or hides the Module Chain window." + RX_NOTE),
    cmd("rx-instant-process", "Instant Process", [key("i")], app=RX, tags=["editing"], desc="Turns Instant Process on or off." + RX_NOTE),
    cmd("rx-find-similar", "Find similar event", [key("cmd+f")], app=RX, tags=["editing"], desc="Opens Find Similar Event for the selection." + RX_NOTE),
    cmd("rx-find-next", "Next similar event", [key("shift+cmd+f")], app=RX, tags=["editing"], desc="Selects the next similar event." + RX_NOTE),
    cmd("rx-find-previous", "Previous similar event", [key("alt+cmd+f")], app=RX, tags=["editing"], desc="Selects the previous similar event." + RX_NOTE),
    cmd("rx-add-marker", "Add marker", [key("m")], app=RX, tags=["editing"], desc="Adds a marker at the cursor, or a region over the selection." + RX_NOTE),
    cmd("rx-trim", "Trim to selection", [key("cmd+t")], app=RX, tags=["editing"], desc="Trims the file to the selection." + RX_NOTE),
    cmd("rx-preview", "Preview", [key("shift+space")], app=RX, tags=["transport"], desc="Previews the open module's processing, or stops." + RX_NOTE),
    cmd("rx-preview-bypass", "Preview bypass", [key("shift+b")], app=RX, tags=["transport"], desc="Hears the selection with and without the module while previewing." + RX_NOTE),
    cmd("rx-play", "Play or stop", [key("space")], app=RX, tags=["transport"], desc="Plays or stops." + RX_NOTE),
    cmd("rx-loop", "Loop on or off", [key("cmd+l")], app=RX, tags=["transport"], desc="Turns looping on or off." + RX_NOTE),
    cmd("rx-zoom-selection", "Zoom to selection", [key("cmd+\\")], app=RX, tags=["editing"], desc="Zooms to the selection." + RX_NOTE),
    cmd("rx-zoom-out", "Zoom out full", [key("cmd+0")], app=RX, tags=["editing"], desc="Zooms out to the whole file." + RX_NOTE),
    cmd("rx-undo", "Undo", [key("cmd+z")], app=RX, tags=["editing"], desc="Undoes the last step." + RX_NOTE),
    cmd("rx-redo", "Redo", [key("shift+cmd+z")], app=RX, tags=["editing"], desc="Redoes it." + RX_NOTE),
    cmd("rx-save", "Save", [key("cmd+s")], app=RX, tags=["delivery"], desc="Saves the file." + RX_NOTE),
    cmd("rx-export", "Export", [key("cmd+e")], app=RX, tags=["delivery"], desc="Opens Export for the file." + RX_NOTE),
    cmd("rx-export-selection", "Export selection", [key("shift+cmd+e")], app=RX, tags=["delivery"], desc="Opens Export for the selection." + RX_NOTE),
    cmd("rx-markers-window", "Markers window", [key("alt+m")], app=RX, tags=["editing"], desc="Shows or hides the Markers window." + RX_NOTE),
    cmd("rx-spectrum", "Spectrum analyzer", [key("alt+r")], app=RX, tags=["editing"], desc="Shows or hides the Spectrum Analyzer." + RX_NOTE),
]
RX_TOOLS = [("Time selection tool", "t"), ("Time-frequency tool", "r"), ("Frequency tool", "f"), ("Lasso tool", "l"), ("Brush tool", "b"), ("Magic wand", "w")]
rx += [cmd("rx-tool-" + k, n, [key(k)], app=RX, tags=["editing"], desc=f"Chooses the {n[0].lower() + n[1:]}." + RX_NOTE) for n, k in RX_TOOLS]
ICONS.update({"De-clip": "waveform.path", "De-click": "bandage", "De-hum": "bolt", "Voice De-noise": "mic", "De-plosive": "speaker.wave.2",
              "Spectral Repair": "wand.and.stars", "De-reverb": "waveform.circle", "Gain": "slider.horizontal.3", "EQ": "slider.horizontal.3",
              "Loudness": "speaker.wave.3", "Time & Pitch": "tuningfork", "Resample": "waveform", "Deconstruct": "rectangle.3.group", "Leveler": "slider.vertical.3",
              "Repair Assistant": "wand.and.stars", "Send back to your DAW": "square.and.arrow.up", "Discard Connect clips": "trash",
              "Batch Processor": "list.bullet", "Module Chain": "link", "Instant Process": "bolt", "Find similar event": "magnifyingglass",
              "Next similar event": "chevron.right", "Previous similar event": "chevron.left", "Trim to selection": "crop", "Preview": "ear",
              "Preview bypass": "eye.slash", "Loop on or off": "repeat", "Zoom to selection": "plus.magnifyingglass", "Zoom out full": "minus.magnifyingglass",
              "Export": "square.and.arrow.up", "Export selection": "square.and.arrow.up", "Markers window": "flag", "Spectrum analyzer": "waveform",
              "Learn Voice De-noise": "ear", "Suggest De-hum": "bolt", "Time selection tool": "arrow.left.and.right", "Time-frequency tool": "crop",
              "Frequency tool": "line.diagonal", "Lasso tool": "hand.draw", "Brush tool": "pencil", "Magic wand": "wand.and.stars"})
# RX starter 1.1: modules with no default key, through the Modules menu's Open Module Window and Render parts (RX 11
# manual, pp. 42-43). The submenu titles aren't in the manual, so each tries Modules > Part > Module, then the module
# straight under Modules, until the rx-menus probe has run on a Mac.
RX_MENU_MODULES = ["Spectral De-noise", "Dialogue Isolate", "Mouth De-click", "Breath Control", "De-ess", "Normalize", "Fade"]
def rx_modules_menu(part, name):
    return [{"action": "flow.try", "steps": [menu("Modules", part, name)], "catch": [menu("Modules", name)]}]
for name in RX_MENU_MODULES:
    rx.append(cmd(rx_id(name), name, rx_modules_menu("Open Module Window", name), app=RX, tags=["editing"],
                  desc=f"Opens the {name} module window, through the Modules menu: it has no default key. Not yet tried in RX."))
    rx.append(cmd(rx_id(name) + "-render", f"Render {name}", [menu("Modules", "Render", name)], app=RX, tags=["editing"],
                  desc=f"Processes the selection with {name}'s current settings, through Modules > Render, without opening its window. Not yet tried in RX."))
rx.append(cmd("rx-learn-spectral-de-noise", "Learn Spectral De-noise", [menu("Modules", "Learn", "Spectral De-noise")], app=RX, tags=["editing"],
              desc="Learns the noise profile for Spectral De-noise from the selection, through Modules > Learn. Not yet tried in RX."))
ICONS.update({"Spectral De-noise": "waveform.badge.minus", "Dialogue Isolate": "person.wave.2", "Mouth De-click": "mouth",
              "Breath Control": "wind", "De-ess": "textformat.size.smaller", "Normalize": "arrow.up.and.down", "Fade": "chart.line.downtrend.xyaxis",
              "Learn Spectral De-noise": "graduationcap"})
for _n in RX_MENU_MODULES: ICONS.setdefault("Render " + _n, ICONS[_n])
for _n, *_ in RX_MODULES: ICONS.setdefault("Render " + _n, ICONS.get(_n, "play.fill"))
rx_decks = [
    ("1-repair", deck("rx-repair", "Repair", ["Repair Assistant", "De-click", "De-hum", "Voice De-noise", "De-plosive",
                                             "Render De-click", "Spectral De-noise", "Dialogue Isolate", "De-reverb", "Spectral Repair",
                                             "Preview", "Preview bypass", "Instant Process", "Undo", "Send back to your DAW"],
                      rows=3, columns=5, commands=rx, app=RX)),
    ("2-edit", deck("rx-edit", "Edit and deliver", ["Time selection tool", "Time-frequency tool", "Frequency tool", "Lasso tool", "Magic wand",
                                                     "Find similar event", "Previous similar event", "Next similar event", "Zoom to selection", "Zoom out full",
                                                     "Gain", "Loudness", "Module Chain", "Batch Processor", "Export"],
                    rows=3, columns=5, commands=rx, app=RX)),
]
write("izotope-rx-starter", {"schemaVersion": 1, "id": "izotope-rx-starter", "name": "iZotope RX starter", "app": RX, "version": "1.1.0",
      "author": "SonicFlow", "description": "Repair, edit and RX Connect commands for the iZotope RX Audio Editor (RX 10, 11 or 12, Standard or Advanced), using its default shortcuts.",
      "permissions": [], "tags": ["repair", "dialogue", "rx-connect"],
      "changes": [{"version": "1.1.0", "date": "2026-12-15", "notes": ["Spectral De-noise, Dialogue Isolate, Mouth De-click, Breath Control, De-ess, Normalize and Fade, which have no default keys, open or render through the Modules menu, and Learn Spectral De-noise learns its noise profile. Not yet tried in RX."]},
                  {"version": "1.0.0", "date": "2026-12-15", "notes": ["First version: open and render 14 modules, Repair Assistant, Send back to your DAW, Batch Processor, Module Chain, Find Similar, the selection tools, preview and transport, with Repair and Edit and deliver decks and an All commands deck. Written from the RX 11 manual's default shortcuts; not yet tried in RX."]}]},
      rx, rx_decks + all_commands("rx", rx, RX))

# Cubase and Nuendo starters (1.0): one command list, written as two packs so each app's decks follow it. Keys from
# Steinberg's Cubase Pro 14 Operation Manual, Key Commands (File, Edit and Transport), which Nuendo shares. Keys only:
# Cubase's menus and windows haven't been read on a Mac. The app IDs match any version (AppFamily.versioned).
CUBASE, NUENDO = "com.steinberg.cubase", "com.steinberg.nuendo"
STEINBERG = "From Steinberg's Cubase Pro 14 manual, Key Commands."
def steinberg(prefix, app, product):
    def sk(id, name, k, tags, desc=None):
        return cmd(prefix + "-" + id, name, [key(k)], app=app, tags=tags, desc=(desc + " " if desc else "") + STEINBERG)
    marker_script = """
const n = Number(input.marker);
if (!(Number.isInteger(n) && n >= 1 && n <= 9)) throw new Error("Choose a marker from 1 to 9.");
await app("%s").press("%s" + n);
"""
    c = [
        sk("play", "Start or stop", "space", ["transport"]),
        sk("record", "Record", "num*", ["tracking", "transport"], "The numeric keypad's * key."),
        sk("stop", "Stop", "num0", ["transport"], "The numeric keypad's 0 key."),
        sk("cycle", "Cycle on or off", "num/", ["transport"], "The numeric keypad's / key."),
        sk("metronome", "Metronome on or off", "c", ["tracking"]),
        sk("punch-in", "Punch in on or off", "i", ["tracking"]),
        sk("punch-out", "Punch out on or off", "o", ["tracking"]),
        sk("locators-to-selection", "Locators to selection", "p", ["editing"]),
        sk("loop-selection", "Loop selection", "opt+p", ["transport"]),
        sk("left-locator", "Go to left locator", "num1", ["transport"]),
        sk("right-locator", "Go to right locator", "num2", ["transport"]),
        sk("previous-marker", "Previous marker", "shift+b", ["transport"]),
        sk("next-marker", "Next marker", "shift+n", ["transport"]),
        sk("tempo", "Enter tempo", "shift+t", ["tracking"], "Opens the tempo field to type a new tempo."),
        sk("record-enable", "Record enable", "r", ["tracking"], "Record-enables the selected tracks."),
        sk("mute", "Mute", "m", ["mixing"], "Mutes the selected events or tracks."),
        sk("solo", "Solo", "s", ["mixing"], "Solos the selected tracks."),
        sk("split", "Split at cursor", "opt+x", ["editing"]),
        sk("split-range", "Split range", "shift+x", ["editing"]),
        sk("duplicate", "Duplicate", "cmd+d", ["editing"]),
        sk("repeat", "Repeat", "cmd+k", ["editing"], "Opens Repeat Events to repeat the selection."),
        sk("snap", "Snap on or off", "j", ["editing"]),
        sk("auto-scroll", "Auto-scroll on or off", "f", ["editing"]),
        sk("rename-events", "Rename selected events", "f2", ["editing"]),
        sk("find-track", "Find track or channel", "cmd+f", ["editing"]),
        sk("group", "Group", "cmd+g", ["editing"], "Groups the selected events."),
        sk("delete-time", "Delete time", "shift+delete", ["editing"], "Removes the selected range on every track and closes the gap."),
        sk("insert-silence", "Insert silence", "shift+cmd+e", ["editing"]),
        sk("undo", "Undo", "cmd+z", ["editing"]),
        sk("redo", "Redo", "shift+cmd+z", ["editing"]),
        sk("save", "Save project", "cmd+s", ["delivery"]),
        sk("save-as", "Save as", "shift+cmd+s", ["delivery"], "Opens the Save As window."),
        sk("save-new-version", "Save new version", "opt+cmd+s", ["delivery"],
           f"{product} saves the project as a new numbered version, as File > Save New Version does."),
        cmd(prefix + "-go-to-marker", "Go to marker", [], app=app, tags=["transport"],
            desc="Moves the playhead to marker 1 to 9, with Shift and the number key. " + STEINBERG,
            inputs=[{"key": "marker", "type": "number", "prompt": "Marker number (1 to 9)", "default": 1}],
            presets=[{"id": str(n), "name": f"Marker {n}", "inputs": {"marker": n}} for n in range(1, 10)],
            script=marker_script % (app, "shift+")),
        cmd(prefix + "-set-marker", "Set marker", [], app=app, tags=["editing"],
            desc="Sets marker 1 to 9 at the playhead, with Command and the number key. " + STEINBERG,
            inputs=[{"key": "marker", "type": "number", "prompt": "Marker number (1 to 9)", "default": 1}],
            presets=[{"id": str(n), "name": f"Set marker {n}", "inputs": {"marker": n}} for n in range(1, 10)],
            script=marker_script % (app, "cmd+")),
    ]
    decks = [
        ("1-essentials", deck(prefix + "-essentials", "Essentials", [
            "Start or stop", "Record", "Stop", "Cycle on or off", "Metronome on or off",
            "Previous marker", "Next marker", "Go to marker", "Set marker", "Locators to selection",
            "Split at cursor", "Duplicate", "Undo", "Save project", "Save new version"],
            columns=5, commands=c, app=app, default=True)),
    ]
    return c, decks + all_commands(prefix, c, app)

ICONS.update({"Start or stop": "playpause", "Stop": "stop.fill", "Cycle on or off": "repeat", "Punch in on or off": "arrow.right.to.line",
              "Punch out on or off": "arrow.left.to.line", "Locators to selection": "arrow.left.and.right", "Go to left locator": "arrow.left.to.line",
              "Go to right locator": "arrow.right.to.line", "Enter tempo": "metronome", "Record enable": "record.circle", "Split at cursor": "scissors",
              "Split range": "scissors", "Snap on or off": "grid", "Auto-scroll on or off": "arrow.turn.down.right", "Rename selected events": "character.cursor.ibeam",
              "Find track or channel": "magnifyingglass", "Save new version": "square.and.arrow.down", "Set marker": "flag", "Group": "link"})
for prefix, app, product, guide in [("cubase", CUBASE, "Cubase", "cubase"), ("nuendo", NUENDO, "Nuendo", "cubase")]:
    commands, decks_ = steinberg(prefix, app, product)
    write(prefix + "-starter", {"schemaVersion": 1, "id": prefix + "-starter", "name": product + " starter", "app": app, "version": "1.0.0",
          "author": "SonicFlow", "description": f"Transport, markers, editing and save commands for Steinberg {product}, any version, using its default key commands.",
          "permissions": [], "tags": ["transport", "editing", "markers"],
          "changes": [{"version": "1.0.0", "date": "2026-12-15", "notes": [f"First version: {len(commands)} commands from Steinberg's default key commands, with an Essentials deck and an All commands deck. It works with any {product} version. Not yet tried in {product}."]}]},
          commands, decks_)

print("ok")
