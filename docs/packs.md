# Making packs

A pack is a folder of commands, decks and icons, zipped into a `.sonicflowpack` file. Anyone can open one; it shows what's inside and what it's allowed to do before anything is installed.

```
my-pack/
  pack.json
  commands/    one .json or .js file per command
  decks/       one .json file per deck
  surfaces/    optional: one .json file per phone or tablet surface
  icons/       PNG or SVG, referenced from deck buttons
  fixes.json   optional: labels the app renamed in an update
```

`pack.json`:

```json
{
  "schemaVersion": 1,
  "id": "my-pack",
  "name": "My pack",
  "app": "com.avid.ProTools",
  "version": "1.0.0",
  "author": "Your name",
  "description": "What it's for.",
  "permissions": ["shell"],
  "tags": ["mixing", "stream-deck"],
  "changes": [
    { "version": "1.0.0", "date": "2026-12-13", "notes": ["First version."] }
  ]
}
```

`permissions` lists what the pack's commands use: `shell`, `appleScript`, `network`, and `files` for writing text files. The app works these out from the commands themselves and warns when the manifest leaves one out. Commands that use them are reviewed once before their first run, and again whenever they change.

`tags` (optional) are up to 8 lowercase words, such as `mixing`, `post` or `any-daw`. The **Packs** screen shows the index's tags as filters, and searching matches them too. `sonicflow-cli lint` checks their form.

`changes` (optional) says what's new in each version, newest first. Once a pack has it, `sonicflow-cli lint` expects an entry for the current `version`, so an update always says what it brings. The pack index carries the current version's notes, and the website's packs page shows them.

`shortcuts` (optional) suggests keyboard shortcuts for the pack's commands, in the pack's app or in its windows named `window`:

```json
"shortcuts": [{ "key": "1", "commandID": "pt-open-insert-1", "window": "Edit: *" }]
```

They're off until someone turns the set on under **Triggers > Shortcuts from packs**. Turning it on adds each one as an ordinary trigger, skipping any key already used there, and turning it off removes them. `sonicflow-cli lint` checks that each shortcut parses and runs a command in the pack.

## App state on keys

A pack can keep state keys up to date from the app's menus, so its keys can show what's on:

```json
"stateWatches": [
  { "key": "protools.loop", "app": "com.avid.ProTools", "menu": ["Options", "Loop Playback"], "label": "Loop Playback is on" }
]
```

While that app is in front, SonicFlow reads whether each menu item is ticked about once a second and sets the key to `true` or `false`. Nothing is clicked. A key's state rule then lights it: `{"key": "protools.loop", "equals": true, "label": "Loop is on", "color": "#1F3B35"}`. The first rule that matches wins, so put a command's `running` rule first. A watch that can't read its menu three times in a row stops until the packs reload; Troubleshooting lists it under **Key lights**. Keys may use letters, digits, dots, dashes and underscores, and `command.` and `surface.` are SonicFlow's own. `sonicflow-cli lint` checks each watch. When two packs watch the same key, the first pack by ID keeps it.

A watch can also hold what a read-only action answers. Give it `action` and `params` in place of `menu`:

```json
{ "key": "protools.mixTracks", "app": "com.avid.ProTools", "action": "ptsl.tracks", "params": { "only": "Mix" } }
```

SonicFlow asks about every two seconds, while that app is in front and either a Stream Deck shows a deck that uses the key or a phone is connected. It asks again as soon as a command finishes. After three misses in a row the list empties, and SonicFlow tries again every ten seconds. `lint` refuses an action that changes anything.

### A bank of keys per item

A deck whose keys come from a `list` can give each item a column of keys with `parts`, such as a track's solo, mute and record arm:

```json
"list": {
  "stateKey": "protools.mixTracks", "commandID": "pt-sdk-toggle-solo", "inputs": { "track": "{{itemTitle}}" },
  "parts": [
    { "commandID": "pt-sdk-toggle-solo", "icon": "sf:s.circle", "litBy": "soloed", "litColor": "#5A4A0C" },
    { "commandID": "pt-sdk-toggle-arm", "icon": "sf:record.circle", "litBy": "armed", "onlyIf": "armable" }
  ]
}
```

`litBy` is the item's field that lights the key, and `onlyIf` is one that must be true for the key to be there. Items fill the columns whose top keys are free. Previous and More go on free keys elsewhere, or More takes the last column when there are none.

### State reported over OSC

An app that reports its state over OSC, such as Ableton Live with [AbletonOSC](https://github.com/ideoforms/AbletonOSC), can set state keys too. `oscFeedback` names the port the replies arrive on, which reply sets which key, and the messages that ask the app to start sending:

```json
"oscFeedback": {
  "port": 11001,
  "rules": [
    { "address": "/live/song/get/is_playing", "key": "live.playing", "label": "Live is playing" },
    { "address": "/live/track/get/arm", "key": "live.track.$1.arm" }
  ],
  "subscribe": {
    "port": 11000,
    "messages": [
      { "address": "/live/song/start_listen/is_playing" },
      { "address": "/live/track/start_listen/arm", "args": ["*"] }
    ],
    "resendOn": ["/live/startup"]
  },
  "test": { "name": "AbletonOSC", "address": "/live/test", "reply": "/live/test", "fix": "Choose AbletonOSC as a Control Surface in Live." }
}
```

SonicFlow listens on that port on this Mac only, while the app runs and while `sonicflow-cli serve` does. A key takes the reply's last argument as its value, or `true` when there's none; `$1`, `$2` and so on put the reply's arguments into the key, so one rule gives a key per track. A rule with `"list": true` keeps every argument not used in the key, as a list, such as `/live/song/get/track_names` into `live.trackNames`, for a deck whose keys come from a list. `"fields": ["name", "time"]` groups the arguments instead into one item per pair, such as `/live/song/get/cue_points`'s name, time, name, time into `live.markers`, and a list deck names each key from its `name`. Addresses take `*` wildcards. The subscribe messages go out when listening starts, and again when a `resendOn` reply arrives, such as AbletonOSC's startup message. Replies also reach OSC triggers. Labelled keys that name one thing appear in the deck designer's **Shows on/off from…** menu. A surface fader's **Value key** can be one of these keys, so the fader follows the app. To toggle from what the app last reported, read the key with a **Read button state** step (`state.get`) and branch on it. `test` is a message the app answers. **Check my DAW** sends it to the subscribe port and says whether the reply came back within a second and a half, or what `fix` says; `sonicflow-cli osc-check` does the same. When two packs listen on the same port, the first pack by ID keeps it.

## Renamed labels

Apps rename menu items and buttons between versions. Logic Pro 11's Edit > Bounce and Join submenu is called Bounce or Join from Logic Pro 12. Instead of shipping two commands, write the command for the current label and add a `fixes.json` to the pack:

```json
[
  {
    "app": "com.apple.logic10",
    "versions": "<12",
    "from": "Bounce or Join",
    "to": "Bounce and Join",
    "note": "Logic Pro 11 calls this submenu Bounce and Join"
  }
]
```

When a step runs, SonicFlow checks the installed version of the step's app. If it fits `versions`, any menu path item, control label, window title or `wait.window` title that reads `from` becomes `to`. Case and `…`/`...` don't matter. The run log notes each swap, such as `Step 1: Used "Bounce and Join" for "Bounce or Join" (Logic Pro 11 calls this submenu Bounce and Join).`

- `versions` takes the same ranges as `requires.appVersion`: `>=2024.10`, `<12`, `>=11, <12`. Leave it out to apply the fix to every version.
- A fix with a range only applies when SonicFlow can read the app's version.
- You can keep your own `fixes.json` in your personal library folder too. Fixes from every pack, team and your own file are used together.
- Exporting a pack includes the fixes for the apps its commands use.

## Exporting

From the command line:

```
sonicflow-cli pack-export my-pack.sonicflowpack --id my-pack --name "My pack" --deck <deck id> --surface <surface id> --command <command id>
```

Commands that the decks and surfaces use, and commands that those commands run, are included automatically. A pack's surfaces, in `surfaces/`, show up under Surfaces and as tabs on phones like your own; the pack review counts them and warns about a surface key whose command isn't in the pack or your library. Give a surface `"app"`, the DAW's bundle ID, and setup offers it on a phone the user pairs, in place of a deck.

## Checking

```
sonicflow-cli lint my-pack/
```

lints every command (missing settings, unknown actions, unreadable files, and script calls the script API doesn't have) and every `fixes.json` (empty labels, a label renamed to itself, a version range it can't read). For each pack it also flags commands that press the same key in the same app, unless each one's description names the view, mode or window it's for, as Live's Insert silence (Arrangement View) and Insert scene (Session View) do with Cmd I.

## Sharing through a pack index

A pack index is one `index.json` file that lists packs and where to download them. Anyone can publish one on any static host, a git repository's raw files or a shared folder. There are no accounts. SonicFlow reads it on the **Packs** screen, under Get packs, and checks every download against the index's SHA-256 before showing the usual pack review.

Write an index for a folder of packs:

```
sonicflow-cli pack-index my-pack/ other.sonicflowpack --out public/packs --name "My packs"
```

This zips each pack folder into `public/packs`, then writes `public/packs/index.json` with each pack's version, author, permissions, tags, command and deck counts and SHA-256. Pack addresses are relative to the index, so publish the folder as it is. To try an index from a terminal:

```
sonicflow-cli packs vocal --index https://example.com/packs/index.json
sonicflow-cli pack-get my-pack --index https://example.com/packs/index.json
```

SonicFlow only reads indexes over HTTPS, from a file on your Mac, or over plain HTTP from your own Mac (`http://localhost`, for testing). Packs starts with the SonicFlow website's index, which lists the starter packs. **Use another index** takes another address.

## Updating

Before anything is installed, the pack review compares the new version with the installed one: the pack's notes since your version, commands added, changed, renamed and removed, decks, permissions it newly uses and new renamed labels. It also lists your own things that would point at a command the update removes, such as a trigger, a key on one of your decks or your presets for it, so you can move them first. From a terminal, `sonicflow-cli pack-diff <file or folder>` prints the same.

Ship a new version with the same `id` and a higher `version`. Installing it replaces the pack's commands; people's personal copies are untouched. The **Packs** screen marks an installed pack, and the sidebar counts it, when the index has a higher version, with **Update**, which opens the usual review; **What's changed** lists each version's notes.

## The starter packs

`Packs/pro-tools-starter`, `Packs/logic-pro-starter`, `Packs/ableton-live-starter`, `Packs/ableton-live-osc` and `Packs/studio-utilities` are generated by `scripts/make-starter-packs.py`. Edit the script, not the JSON.

The Logic Pro and Ableton Live packs use each app's default key commands and menu items as their official guides list them (Logic Pro 11.2 and 13.0, Live 12). People who changed their key commands should edit those commands or switch them to menu steps.
