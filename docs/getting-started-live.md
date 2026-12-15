# Getting started with Ableton Live

SonicFlow drives Live from outside, through its menus and shortcuts. It doesn't add a control surface to Live's MIDI settings. The Ableton Live starter pack has commands for the Arrangement, Session and mixer, and 6 decks, including Devices and All commands. None of it has been run against a real Live yet, so tell us what doesn't work.

## Before you start

- **Menus in English.** Commands find menu items by their English names.
- **Default shortcuts.** Most Live commands press Live's default shortcuts. If you changed one, change the step to match.
- **Use Tab to Move Focus off** (Navigate menu; some versions say Use Tab Key to Move Focus), so Session or Arrangement can switch views with Tab.
- **Computer MIDI Keyboard** (M). While it's on, letters play notes and Z, X, C and V change its octave and velocity. On Live 12 the letter-key commands, such as Arm track (C) and Solo track (S), see that and press Shift with the letter, which Live 12 keeps for shortcuts; on Live 11 they stop and ask you to turn it off. Computer MIDI keyboard on or off (M) turns it on and off.

## Your first ten minutes

1. Move SonicFlow to Applications, then open it. Setup asks for Accessibility, which lets it choose menu items in Live.
2. Open a Set in Live, then choose **Check my DAW**. Live's commands mostly press keys, so most are listed as not checked: try a few from the deck instead.
3. Make your first command from a menu item, and give it a shortcut if you like.
4. Put the **Arrangement** deck on your Stream Deck, or **Essentials** on a smaller one.

## Commands to try

- **Play or stop** and **Arrangement record** from a key.
- **Add locator** chooses Create > Add Locator, so Check my DAW can check it.
- **Session or Arrangement** switches views.
- **Collect all and save** chooses File > Collect All and Save.
- **Link tracks**: select the tracks, run it, and type the name of one of them as its header shows it. It right-clicks that header and chooses Link Tracks. **Unlink tracks** and **Bounce track in place** (Live 12.2) work the same way.
- **Copy time**, **Paste time** and **Delete time** edit every track at once in the Arrangement.
- **Track on or off** turns track 1 to 8 on or off with Live's F1 to F8 keys.

## Keys that follow Live: the Ableton Live over OSC pack

The **Ableton Live over OSC** pack works through [AbletonOSC](https://github.com/ideoforms/AbletonOSC), a free, open-source control surface script for Live 11 and later. Its keys light from what Live reports, such as Play while Live is playing and Arm while a track is armed, and its phone surface has four track faders that move when you move Live's own.

1. Download AbletonOSC, rename its folder `AbletonOSC`, and copy it to `~/Music/Ableton/User Library/Remote Scripts/`. In setup, Check my Live has **Open Remote Scripts folder**, which makes the folder if Live hasn't, and says whether AbletonOSC is in it under the right name: GitHub's zip unpacks as `AbletonOSC-master`, which needs renaming.
2. Restart Live. In Settings, Link, Tempo & MIDI (Tempo & MIDI from Live 12.4), choose **AbletonOSC** as a Control Surface. Live says it's listening on port 11000.
3. Choose **Check my DAW** in setup. It says whether AbletonOSC is answering. From Terminal: `sonicflow-cli osc-check`, which also says what's wrong with the Remote Scripts folder when Live doesn't answer. The **Check AbletonOSC** command also makes Live's status bar say Received OSC OK.

SonicFlow listens for Live's replies on port 11001, on this Mac only, and asks Live for its state when either app starts. If keys stop following Live, run **Listen to Live**. AbletonOSC accepts commands from any computer on your network, so use it on networks you trust. Tracks and scenes count from 1, as Live shows them.

## What isn't checked yet

- Nothing in either pack has been run against a real Live, and the OSC pack hasn't been tried with AbletonOSC.
- Live 12.4 renamed some views and settings pages; commands that name them may need updating.
- Link tracks, Unlink tracks and Bounce track in place find the track header by its name. Whether Live shows that name to macOS this way is checked by `sonicflow-cli probe live-track-context`.
- Commands press keys briefly. In Live 12, holding a key for about half a second makes it momentary, so a slow press could act differently.

See also: [Requirements and known issues](known-issues.md), [User guide](user-guide.md).
