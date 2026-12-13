#!/usr/bin/env python3
"""Writes the starter packs in Packs/. Re-run after editing this file. The JSON it writes is the source of truth in git."""
import json, os, shutil

ROOT = os.path.join(os.path.dirname(__file__), "..", "Packs")
PT = "com.avid.ProTools"

def menu(*path): return {"action": "menu.click", "path": list(path)}
def key(k): return {"action": "keys.press", "key": k}
def click(role, label, window=None):
    t = {"role": role, "label": label}
    if window: t["window"] = window
    return {"action": "ui.click", "target": t}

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
        click("button", "Create"),
        {"action": "keys.type", "text": "{{trackName}}"},
        key("return")],
     "onError": "stop", "requires": {"appVersion": ">=2024.3"},
     "presets": [{"id": "backing-vocal", "name": "Backing vocal", "inputs": {"trackName": "BV"}}, {"id": "talkback", "name": "Talkback", "inputs": {"trackName": "TB"}}]},
    cmd("pt-new-stereo-aux", "New stereo aux", [menu("Track", "New..."), {"action": "wait.window", "title": "New Tracks", "timeoutMs": 3000},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Track Format"}, "value": "Stereo"},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Track Type"}, "value": "Aux Input"},
        click("button", "Create")], tags=["tracking", "mixing"]),
    cmd("pt-record-arm", "Record arm selected", [key("shift+r")], tags=["tracking"]),
    cmd("pt-punch", "Quick punch", [key("cmd+shift+p")], tags=["tracking"]),
    cmd("pt-playlist-new", "New playlist", [key("ctrl+backslash")], tags=["tracking", "editing"]),
    cmd("pt-loop", "Loop on", [menu("Options", "Loop Playback")], tags=["tracking", "editing"]),
    cmd("pt-click", "Click off", [menu("Options", "Click")], tags=["tracking"]),
    cmd("pt-marker", "Marker", [key("enter"), {"action": "wait.window", "title": "New Memory Location", "timeoutMs": 2000}, key("return")], tags=["editing"]),
    cmd("pt-strip-silence", "Strip silence", [key("cmd+u")], tags=["editing"]),
    cmd("pt-consolidate", "Consolidate clip", [key("alt+shift+3")], tags=["editing"]),
    cmd("pt-fade", "Fade selection", [key("cmd+f"), {"action": "wait.window", "title": "Fades", "timeoutMs": 2000}, key("return")], tags=["editing"]),
    cmd("pt-send-rx", "Send to RX", [menu("AudioSuite", "Other", "RX Connect"), {"action": "wait.window", "title": "RX Connect", "timeoutMs": 3000},
        click("button", "Send")], tags=["editing"]),
    cmd("pt-color-tracks", "Color tracks", [{"action": "ui.click", "target": {"role": "button", "label": "Color Palette"}}], tags=["mixing"]),
    cmd("pt-route-bus", "Route to bus", [{"action": "input.choose", "prompt": "Which bus?", "options": ["Drum Bus", "Vocal Bus", "FX Bus"], "saveAs": "bus"},
        {"action": "ui.setValue", "target": {"role": "popUpButton", "label": "Audio Output Path selector"}, "value": "{{bus}}"}], tags=["mixing"]),
    cmd("pt-add-send", "Add send", [{"action": "ui.click", "target": {"role": "popUpButton", "label": "Send selector A"}}], tags=["mixing"]),
    cmd("pt-print-mix", "Print mix", [menu("File", "Bounce Mix..."), {"action": "wait.window", "title": "Bounce Mix", "timeoutMs": 4000},
        click("button", "Bounce")], tags=["mixing", "delivery"], destructive=False),
    cmd("pt-print-stems", "Print stems", [{"action": "flow.runCommand", "command": "pt-print-mix"}], tags=["mixing", "delivery"],
        desc="Bounces each stem bus in turn. Edit the list of buses in step 1."),
    cmd("pt-alt-versions", "Alt versions", [{"action": "flow.forEach", "items": ["Vocal up", "Vocal down", "Instrumental", "TV mix"], "as": "version",
        "steps": [{"action": "system.log", "message": "Printing {{version}}"}, {"action": "flow.runCommand", "command": "pt-print-mix"}]}], tags=["delivery"]),
    cmd("pt-save-copy", "Save copy", [menu("File", "Save Copy In..."), {"action": "wait.window", "title": "Save Copy In", "timeoutMs": 3000},
        click("button", "OK")], tags=["delivery"]),
    cmd("pt-stop-all", "Stop all", [key("space")], tags=["transport"]),
]

def deck(id, name, labels, rows=3, columns=4, parent=None):
    lookup = {c["name"]: c["id"] for c in pro_tools}
    buttons = []
    for i, l in enumerate(labels):
        if l is None: continue
        b = {"id": f"{id}-{i}", "position": i, "label": l, "stateRules": []}
        if l in lookup:
            b["commandID"] = lookup[l]
            b["stateRules"] = [{"key": f"command.{lookup[l]}.running", "equals": True, "color": "#1F3B35", "textColor": "#4FD1B5"}]
        buttons.append(b)
    d = {"schemaVersion": 1, "id": id, "name": name, "rows": rows, "columns": columns, "app": PT, "buttons": buttons}
    if parent: d["parentID"] = parent
    return d

decks = [
    ("1-tracking", deck("pt-tracking", "Tracking", ["New vocal track", "New stereo aux", "Record arm selected", "Quick punch",
                                                     "New playlist", "Loop on", "Click off", "Marker", None, None, None, "Stop all"])),
    ("2-editing", deck("pt-editing", "Editing", ["Strip silence", "Consolidate clip", "Fade selection", "Marker",
                                                  "New playlist", "Loop on", "Send to RX", None, None, None, None, "Stop all"])),
    ("3-mixing", deck("pt-mixing", "Mixing", ["Print mix", "Print stems", "Alt versions", "Route to bus",
                                               "Color tracks", "Add send", "Loop on", "Click off",
                                               "Marker", "Send to RX", "Save copy", "Stop all"])),
    ("4-delivery", deck("pt-delivery", "Delivery", ["Print mix", "Print stems", "Alt versions", "Save copy",
                                                     None, None, None, None, None, None, None, "Stop all"])),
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

def write(pack_id, manifest, commands, decks=()):
    base = os.path.join(ROOT, pack_id)
    shutil.rmtree(base, ignore_errors=True)
    os.makedirs(os.path.join(base, "commands"))
    with open(os.path.join(base, "pack.json"), "w") as f: json.dump(manifest, f, indent=2); f.write("\n")
    for c in commands:
        with open(os.path.join(base, "commands", c["id"] + ".json"), "w") as f: json.dump(c, f, indent=2); f.write("\n")
    if decks:
        os.makedirs(os.path.join(base, "decks"))
        for fname, d in decks:
            with open(os.path.join(base, "decks", fname + ".json"), "w") as f: json.dump(d, f, indent=2); f.write("\n")

write("pro-tools-starter", {"schemaVersion": 1, "id": "pro-tools-starter", "name": "Pro Tools starter", "app": PT, "version": "1.0.0",
      "author": "SonicFlow", "description": "Tracking, editing, mixing and delivery commands and decks for Pro Tools.", "permissions": []},
      pro_tools, decks)
write("studio-utilities", {"schemaVersion": 1, "id": "studio-utilities", "name": "Studio utilities", "version": "1.0.0", "author": "SonicFlow",
      "description": "Session folders, archiving and test commands. Work with any DAW.", "permissions": ["shell"]}, utilities)
print("ok")
