# Pro Tools Scripting SDK (PTSL)

Pro Tools 2023.3 and later answer commands from other apps through Avid's Pro Tools Scripting SDK, also called PTSL. SonicFlow speaks it directly: no plug-in, no extra download, no code. It needs no clicks or key presses and nothing on screen, so it works whatever window is in front, wherever a track is scrolled to, and with the Mix or Edit window hidden.

SonicFlow isn't made by or affiliated with Avid. It ships none of Avid's files; it sends the same small messages any SDK client sends.

None of this has been tried against a real Pro Tools yet. It has been tested against a stand-in server that speaks the same protocol. Please say what you find with **Send feedback** in the app.

## What you need

- Pro Tools 2023.3 or later, open, with a session open. Any tier works.
- Nothing to install or turn on. SonicFlow registers itself the first time a command uses the interface, and again if Pro Tools restarts.

## Steps in the editor

The **Pro Tools SDK** group in the step list has eight steps:

| Step | What it does | Pro Tools |
|---|---|---|
| **Select tracks** | Selects tracks by name. Replace, Add or Remove. | 2023.9 or later |
| **Set track state** | Mute, Solo, Record arm, Hidden or Inactive: On, Off or Toggle, on any tracks by name, VCA masters included. Toggle follows the first track you name. It reads the tracks back and fails if one still shows the old state. | 2023.12 or later (Record arm 2025.10) |
| **Get tracks** | Reads the session's tracks with name, type (Audio, Aux, Vca and so on), selection, mute and solo, and `isHidden`, `isInactive`, `isOpen` and `selectedState` when Pro Tools gives them, into a variable for For each or a condition. Only: All, Selected, Muted, Soloed, Hidden or VCA. | 2023.3 or later |
| **Plan bounces** | Lists the files a folder of sessions would print, without opening any, as a plan and `{{plan.summary}}`. | 2023.3 or later |
| **Run bounce queue** | Prints a plan with nobody there. See [Bounce queue](#bounce-queue). | 2023.3 or later |
| **Plan next session** | For sessions kept one to a folder, side by side: finds the one after the open session, as `{{next.name}}`, `{{next.file}}` and `{{next.folder}}`. It can skip folders with a Finder label, passes over a folder with more than one session, and opens nothing. | 2023.3 or later |
| **Get session info** | Reads the open session's name, file, folder, sample rate, bit depth and timecode rate, as `{{session.folder}}` or `{{session.summary}}` ("48 kHz · 24-bit · 29.97 fps drop"). | 2023.3 or later |
| **Send SDK command** | Sends any SDK command by name or number with a JSON body, and saves Pro Tools' answer. | Depends on the command |

Examples:

- A Stream Deck key that toggles solo on your **Drums VCA**: one **Set track state** step with Tracks `Drums VCA`, State Solo, Turn it Toggle.
- Unsolo everything: **Get tracks** with Only Soloed, saved as `tracks`, then **For each** track, **Set track state** with Tracks `{{item.name}}`, Solo, Off.
- Loop playback: **Send SDK command** `SetPlaybackMode` with the body `{"playback_mode": "PM_Loop"}`.

## In the Pro Tools starter

The **Pro Tools SDK** deck, on Stream Decks and phones, has these, each working whatever window is in front:

| Command | What it does | Pro Tools |
|---|---|---|
| Toggle solo by name, Toggle mute by name | One track by name, VCA masters included | 2023.12 |
| Unsolo all, Unmute all, Show all tracks | Every soloed, muted or hidden track | 2023.12 |
| Select tracks by name | Names separated by commas | 2023.9 |
| Loop playback on or off | Lights its key at once | 2023.3 |
| Add marker named | At the start of the selection, with no dialog; refreshes the Markers deck | 2023.9 |
| Go to marker by name | Choose from the session's markers | 2023.12 |
| Refresh markers | Fills the Markers deck and phone list without opening Memory Locations | 2023.3 |
| Rename selected track | No Rename window | 2023.3 |
| Session info | Shows and copies the sample rate, bit depth and timecode rate | 2023.3 |
| Export selected clips to the session | WAV or AIFF, interleaved 24-bit, into the session's Bounced Files folder | 2023.3 |
| Print mix (SDK) | The mix from one output (Out 1-2 to start), WAV or AIFF, 24-bit at the session's sample rate, online or offline, into the session folder, with no Bounce window. It waits until the print is done, up to an hour. Pro Tools 2025.6 renamed some of the export's settings; if yours refuses them, the step shows Pro Tools' own message | 2023.3 |

None has been tried in a real Pro Tools yet.

## Bounce queue

**Bounce queue**, on the Delivery deck, prints a folder of sessions while you're away.

1. Choose a folder (its subfolders count too) or one session. **Newest in each folder** prints only the session saved last in each folder, for songs saved as v1, v2, v3. Session File Backups are always left out. Links inside the folder aren't followed, and it won't search a whole startup disk.
   To leave some songs out, give their folders a label in Finder, such as green for finished, and choose it under **Skip folders with this Finder label**. The plan says how many it skipped. If a folder has several tags, macOS gives SonicFlow the color of one.
2. Name the outputs, such as `Out 1-2`, and any stem buses, as Pro Tools names them. Every session needs the same names.
3. Read the plan. It lists the files, and says if a session is open: that one is saved and closed first. Nothing happens until you say yes.

Each file is interleaved, 24-bit, at its session's sample rate, in **Bounced Files** next to the session. A name that's taken gets a number. Leave Pro Tools alone while it runs, because each session is closed without saving. We expect it to print the timeline selection saved in a session, as the Bounce window does, so check that before you leave.

- **A bounce fails**, or its file isn't there afterwards: the queue notes why and goes on.
- **Pro Tools stops answering, or waits for a person**, such as a missing-plugin dialog: the queue stops there and lists what it didn't start. Open each session once beforehand to see whether one asks something.
- **You stop the command:** it stops after the bounce that's running, because Pro Tools has no way to cancel one from outside.

The run log lists what printed and what didn't. The key counts as it goes, and any key can: use the label `{{bounce.progress}}`.

## In scripts

SonicFlow scripts:

```js
proTools.solo("Drums VCA", "toggle");        // true, false or "toggle"; gives the new state
proTools.mute(["Gtr L", "Gtr R"], false);
proTools.sdkSelectTracks(["Lead Vox", "BGV 1"]);
const vcas = proTools.tracks("VCA");          // [{ name, type, selected, muted, soloed, ... }]
const name = proTools.sdk("GetSessionName").session_name;
const info = proTools.session();             // { name, folder, sampleRate, bitDepth, timecode, summary }
```

`proTools.sdk` takes the SDK's command names (`SelectTracksByName`) or SoundFlow-style ones (`selectTracksByName`), and camelCase keys (`trackNames`) become the SDK's snake_case (`track_names`).

Scripts written for SoundFlow work as they are:

```js
sf.app.proTools.selectTracksByName({ trackNames: ["Vox", "Gtr"], selectionMode: "Replace" });
const s = sf.app.proTools.getSessionName();   // s.sessionName
```

SonicFlow knows every SDK command by name, from `CreateSession` (0) to `WriteSelectedTranscriptionToJSONFile` (159), so calls such as `getSessionPath`, `exportClipsAsFiles` and `selectAllClipsOnTrack` are sent as they are. Whether one works depends on your Pro Tools version; none has been tried in a real Pro Tools yet.

These are SoundFlow's own names on `sf.app.proTools`, or take SoundFlow's own arguments. They run too:

| SoundFlow | In SonicFlow |
|---|---|
| `invalidate()` | Does nothing. SonicFlow reads fresh every time. |
| `tracks.allItems` | Every track, with `name`, `type` (`"Audio"`, `"RoutingFolder"` …), `format` (`"TFStereo"`), `color`, `parentFolderName`, and `isSelected`, `isHidden`, `isInactive`, `isMuted`, `isSoloed`, `isRecordEnabled`, `isOpen` and the SDK's other states as true or false. |
| `memoryLocations.allItems` | Every memory location, with `number`, `name`, `startTime`, `trackName` and the SDK's other fields. Reading `startTimeInSamples` switches the main counter to Samples for a moment, then back. |
| `getSessionPath().sessionPath` | The session file's path. |
| `hasOpenSession` | True while Pro Tools answers with an open session. |
| `renameTrack({ oldName, newName })`, `clearSpecial({ automationData })`, `setMainCounterFormat({ value })` | The SDK's RenameTargetTrack, ClearSpecial and SetMainCounterFormat. |
| `importAudio({ sourcePaths, audioFileHandling, location, destination })` | The SDK's Import, for audio. `location: "Spot"` isn't supported. |

When you paste a SoundFlow script, the import names any call that is neither of these nor an SDK command, before you save.

## From a terminal

`sonicflow-cli ptsl` lists the commands the starter steps use, with the Pro Tools version that added each, and `sonicflow-cli ptsl GetTrackList` sends any command by name and prints the answer. A command newer than SonicFlow's list can be sent by number.

## Your own SDK tools

If you already have tools built on the SDK, such as a Python script using py-ptsl, they keep working. Run them from a **Run shell command** step and put that on a Stream Deck key, next to SonicFlow's own steps. Pro Tools accepts several clients at once.

## What the SDK can't do yet

Avid's SDK has no commands for VCA or mix group assignment, send levels, or moving faders live (2025.10 can edit volume, pan and mute automation). For those, use SonicFlow's UI steps, which find controls by their names, such as the **Pro Tools starter**'s mixer commands.

## When it fails

| Message | What to do |
|---|---|
| Pro Tools isn't answering on its scripting port | Open Pro Tools 2023.3 or later. |
| Open a session in Pro Tools first | Open or make a session. |
| ... needs Pro Tools 2025.10 or later | Update Pro Tools, or use the UI steps for that command. |
| Pro Tools couldn't find that track | Check the name, including capitals and spaces. |
| Pro Tools accepted the change, but Mute is still off for ... | Pro Tools said yes and the track didn't change within a second. Look at the track, then try again. |
| Pro Tools is busy | Close any open dialog in Pro Tools and try again. |
