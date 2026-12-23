# Getting started with Pro Tools

SonicFlow drives Pro Tools two ways: through its menus, buttons and keys, the way you do, and, in Pro Tools 2023.3 and later, through Avid's own scripting interface, which works by track and marker name with nothing clicked. The Pro Tools starter pack has commands for tracking, editing, mixing and delivery, 14 decks and three phone surfaces. None of it has been run against a real Pro Tools yet, so tell us what doesn't work.

## Before you start

- **Menus in English.** Commands find menu items by their English names.
- **Function and Details tool tips on** (Settings > Display). Some controls only have a readable name while they're on.
- **Inserts shown** in the Edit window (View > Edit Window Views > Inserts A-E, and F-J for inserts 6 to 10) for the insert commands: Insert EQ3, Insert Dyn3 compressor, Open insert and Bypass insert.
- **One display, or "Displays have separate Spaces" off** (System Settings > Desktop & Dock) if commands can't reach windows on your other display.

Pro Tools 2024.10 spells its plug-in menus "plugin"; earlier versions spell them "plug-in". Menu paths work with either spelling.

## Your first ten minutes

1. Move SonicFlow to Applications, then open it. Setup asks for Accessibility, which lets it press buttons and read menus in Pro Tools. Input Monitoring is needed for keyboard shortcuts; the other permissions only for the features that use them.
2. Open a session in Pro Tools, then choose **Check my DAW**. It dry-runs every Pro Tools command, clicking nothing, and lists anything it couldn't find. Commands that only press keys are listed as not checked: a check can't tell what a key will do.
3. If Pro Tools answers its scripting interface (2023.12 or later), pick one of your tracks and choose **Save and solo**, then **Run again** to take the solo off. You can also make a command from a menu item. Give either a shortcut if you like.
4. Put the **Tracking** deck on your Stream Deck, or pair a phone and use the Pro Tools tracking surface.

## Pro Tools' scripting interface (SDK)

Pro Tools 2023.3 and later answer scripts on this Mac through Avid's Pro Tools Scripting SDK. SonicFlow uses it with nothing to download or set up: it only needs Pro Tools open with a session. It doesn't need Accessibility, it doesn't care which window is in front or where a track is scrolled to, and it doesn't move the mouse.

- **Check my DAW** asks it for the open session and shows its sample rate, bit depth, timecode rate and track count, or says that Pro Tools isn't answering.
- The **Pro Tools SDK** deck has Solo track… (pick from the session's tracks), Unsolo all, Unmute all, Show all tracks, Loop on or off (its key lights at once), Add marker, Go to marker, Rename track, Session info, Export clips, Print mix and Refresh markers.
- The **Track bank** deck gives each track a column: solo, mute and record arm, lit as Pro Tools has them. It shows four tracks at a time on a 15-key Stream Deck, and **Track bank XL** shows eight. **More** moves to the next tracks. Changes you make in Pro Tools show within about two seconds. It needs Pro Tools 2023.12 or later.
- **Print mix (SDK)** prints the mix through Pro Tools' own export, with no Bounce window: it asks for WAV or AIFF, a name, the output (Out 1-2 to start with) and whether to print offline, then writes a 24-bit file at the session's sample rate into the session folder. It needs Pro Tools 2023.3 or later, waits until the print is done, and SonicFlow tells you when it is.
- **Toggle solo by name** and **Toggle mute by name** work on VCA masters too.
- In your own commands, the **Pro Tools SDK** steps select tracks by name, set mute, solo, record arm, hidden or inactive, read the track list or the session's details, and send any of the SDK's commands. Scripts get `proTools.tracks()`, `proTools.solo()`, `proTools.session()` and `proTools.sdk()`, and SoundFlow scripts' `sf.app.proTools` calls run as they are.

Some commands need a newer Pro Tools than 2023.3, and a step says which when yours is older. [Pro Tools' scripting interface](pro-tools-sdk.md) has the details. None of it has been tried in a real Pro Tools yet.

## Commands to try

- **New vocal track** asks for a name and makes a mono audio track with it.
- **Print mix** opens Bounce Mix and fills it in. **Print mix (SDK)** does it without the window.
- **Pin or unpin selected track**, **Pin track by name** and **Pin and replace** use Track Pin, new in Pro Tools 2026.4, from the track name's right-click menu, to keep a track at the top of the Edit window.
- **Loop on** shows on its key whether Loop Playback is on.
- **Insert EQ3** puts EQ3 7-Band on the first free insert, A to E, of the selected track.
- **Go to memory location** has presets for locations 1 to 9.
- The **Session** deck hides floating windows, moves tracks to a new folder and recalls window layouts 1 to 4. Save a layout first in Window > Configurations.

Coming from SoundFlow? [Where did it go?](migration.md#where-did-it-go) lists where each everyday job is.

## What isn't checked yet

- Nothing in the pack has been run against a real Pro Tools.
- After SonicFlow first controls Pro Tools, older Pro Tools versions may switch to plainer, brighter menus, where typing doesn't search until you choose "search..." in the menu. SoundFlow says Pro Tools 2022.5 fixed this.
- The Session deck's keys come from Avid's shortcuts guide for 2025.10. Older versions may differ.
- Keys that commands press are Pro Tools' defaults. If you changed one, change the step to match.

See also: [Pro Tools' scripting interface](pro-tools-sdk.md), [Requirements and known issues](known-issues.md), [SoundFlow scripts](soundflow-scripts.md), [User guide](user-guide.md).
