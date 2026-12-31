# Requirements and known issues

SonicFlow is an early version. It has run on a Mac and driven Logic Pro 13.0.1, but hasn't been run with Pro Tools, Live, Cubase, RX or a real Stream Deck yet, so this page lists what it needs and the problems we expect. It will grow once people try it.

## What it needs

- **macOS 14 Sonoma or later.**
- **A DAW, for the starter packs.**
  - The Pro Tools, Logic Pro and Ableton Live 12 starter packs drive each app through its menus and controls.
  - They don't name a minimum version yet; none has been tried in the app itself. [Compatibility](compatibility.md) lists each pack and the renamed labels it knows.
  - Commands for other apps work the same way: pick the app when you make the command.
- **Your DAW's menus in English.** The starter packs find menu items and buttons by their English names. On another language, setup's **Check my DAW** warns you, and the update check lists every command whose menu items it can't find.
- **A Stream Deck (optional).** The original Stream Deck, MK.2, Mini, XL, Stream Deck + and Neo (keys only) are supported, plus phones and tablets through a browser page on your Wi-Fi.

## Permissions

Setup asks for each one and opens the right page in System Settings. **Troubleshooting** shows which are missing and has a **Fix** button for each.

| Permission | Needed for |
| --- | --- |
| Accessibility | Clicking buttons, choosing menus and reading controls. Required. |
| Input Monitoring | Keyboard shortcuts that work in any app. |
| Automation | AppleScript steps, asked the first time a command talks to each app. |
| Screen Recording | Screenshots when a step fails, image matching, and pictures of other apps in **Send feedback**. Optional. |
| Microphone | Recording in **Send feedback**, asked the first time you press Record. Optional. |
| Local Network | Pairing a phone or tablet, or a **Send OSC** step whose host is another computer or device on the network (OSC to `127.0.0.1`, such as Live through AbletonOSC, doesn't need it). macOS may ask when you turn on the phone server. Apps can't read this setting, so while the server is on and no phone has connected, Troubleshooting shows a **Local Network** button that opens it. |

## Known issues

### Commands do nothing after an update or a rebuild

macOS ties the Accessibility permission to the app's signature. The version you download from the website is signed the same way each time, so an update keeps its permission. Going from a build of your own to the download, or back, needs it again. A new build signed only for your Mac, as `scripts/build-app.sh` does, can look like a different app, so the old permission stops working while System Settings still shows it switched on.

In setup, if Accessibility still says Needed ten seconds after you open System Settings, a **Reset and ask again** button clears SonicFlow's entry and asks again for this copy. Not yet tried on a Mac.

`sonicflow-cli` sits inside the app, so when macOS counts it as its own program (started by launchd, say) it looks up the app's permission, not the tool's. If you keep several copies, macOS remembers the permission for one of them. Build a test copy with its own ID, as `scripts/build-app.sh` explains, to keep the two apart.

To fix it in System Settings, go to Privacy & Security > Accessibility, remove SonicFlow with the minus button, then add it again.

Or run this in Terminal, then open SonicFlow and allow it again:

```
tccutil reset Accessibility com.nathanfennel.SonicFlow
```

Input Monitoring can need the same fix.

### Stream Deck not found

Only one app can use a Stream Deck at a time. If Elgato's Stream Deck app or SoundFlow is open, SonicFlow says so on **Devices**, with a button that quits it. SoundFlow is found by its bundle ID (`org.soundflow.sfsx`) or its name; this hasn't been tried on a Mac yet. Remove Stream Deck under System Settings > General > Login Items so it doesn't open again when you log in.

### A command can't find a menu item or button

DAW updates sometimes rename things. Run the **update check** on **Troubleshooting**: it dry-runs every command, clicking nothing, and lists what it can't find. When a run stops because a button or other control isn't there, its card on Troubleshooting lists the controls in that window that come closest, such as the Create Track button for a step that wanted Create. **Use this one** points the step at it and runs the command again from that step. Commands from a pack or your team can't be changed there, so duplicate them first. Or open the step in the inspector to pick the control again. Packs can carry renamed labels for each version in their `fixes.json`; see [Making packs](packs.md#renamed-labels).

### Stream Deck keeps disconnecting, or keys stop updating

Most Stream Deck problems are power and cabling. Plug it straight into the Mac, or into a powered hub; unpowered hubs, long USB extensions and KVM switches often drop it or can't keep up with key images. If it vanishes, unplug it, wait a few seconds and plug it back in; **Devices** finds it again without a restart.

### Settings Pro Tools and macOS probably need

SoundFlow, which also drives Pro Tools through macOS Accessibility, [asks its users](https://soundflow.org/docs/getting-started/install-soundflow/known-issues) for these. We expect SonicFlow needs the same, but it hasn't been tested on a Mac yet:

- **Pro Tools tool tips on:** in Pro Tools, Settings > Display, turn on **Function** and **Details** tool tips. Some controls may only have a readable name while they're on. There's no way to read this setting from outside, so **Check my DAW** just reminds you.
- **"Displays have separate Spaces" off:** in System Settings > Desktop & Dock. With it on, windows on another display can be out of reach. **Check my DAW** warns when it's on.
- **Logic and Live keep their default shortcuts.** Most Logic and Live starter commands press keys, and a check can't see what a key will do, so **Check my DAW** lists them as not checked. If you changed a key command in Logic (Logic Pro > Key Commands > Edit Assignments, Option-K) or a shortcut in Live, the command for it does something else. Logic also keeps your keys when you update it, so a Mac that had an older Logic can have older keys. In Logic 11, Settings > Advanced > **Enable Complete Features** must be on for Autopunch, Quick Swipe Comping and similar commands (a Simplified Mode button in the control bar means it is off). Logic 12 always has them.
- **Date and time set automatically,** in System Settings > General > Date & Time. Schedule triggers use the Mac's clock.

The changelog will say when these are confirmed.
