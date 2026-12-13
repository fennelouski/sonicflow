# Requirements and known issues

SonicFlow is pre-release. It hasn't been run on a Mac with a real DAW yet, so this page lists what it needs and the problems we expect. It will grow once people try it.

## What it needs

- **macOS 14 Sonoma or later.**
- **A DAW, for the starter packs.**
  - The Pro Tools, Logic Pro and Ableton Live 12 starter packs drive each app through its menus and controls.
  - They don't name a minimum version yet; none has been tried in the app itself. [Compatibility](compatibility.md) lists each pack and the renamed labels it knows.
  - Commands for other apps work the same way: pick the app when you make the command.
- **Your DAW's menus in English.** The starter packs find menu items and buttons by their English names. On another language, setup's **Check my DAW** warns you, and the update check lists every command whose menu items it can't find.
- **A Stream Deck (optional).** The original Stream Deck, MK.2, Mini, XL and Stream Deck + are supported, plus phones and tablets through a browser page on your Wi-Fi.

## Permissions

Setup asks for each one and opens the right page in System Settings. **Troubleshooting** shows which are missing and has a **Fix** button for each.

| Permission | Needed for |
| --- | --- |
| Accessibility | Clicking buttons, choosing menus and reading controls. Required. |
| Input Monitoring | Keyboard shortcuts that work in any app. |
| Automation | AppleScript steps, asked the first time a command talks to each app. |
| Screen Recording | Screenshots when a step fails, and image matching. Optional. |
| Local Network | Pairing a phone or tablet. macOS may ask when you turn on the phone server. |

## Known issues

### Commands do nothing after an update or a rebuild

macOS ties the Accessibility permission to the app's signature. A new build signed only for your Mac, as `scripts/build-app.sh` does, can look like a different app, so the old permission stops working while System Settings still shows it switched on.

To fix it in System Settings, go to Privacy & Security > Accessibility, remove SonicFlow with the minus button, then add it again.

Or run this in Terminal, then open SonicFlow and allow it again:

```
tccutil reset Accessibility com.nathanfennel.SonicFlow
```

Input Monitoring can need the same fix.

### Stream Deck not found

Only one app can use a Stream Deck at a time. If Elgato's Stream Deck app is open, SonicFlow says so on **Connections**, with a button that quits it. Remove Stream Deck under System Settings > General > Login Items so it doesn't open again when you log in.

### A command can't find a menu item or button

DAW updates sometimes rename things. Run the **update check** on **Troubleshooting**: it dry-runs every command, clicking nothing, and lists what it can't find. Open the step in the inspector to pick the control again. Packs can carry renamed labels for each version in their `fixes.json`; see [Making packs](packs.md#renamed-labels).

### Not yet known

These settings matter for other tools that drive Pro Tools from outside. We don't know yet whether they matter for SonicFlow:

- Pro Tools' tool tips. Some controls may only have a readable name while tool tips are on.
- Pro Tools windows spread across several desktops (Spaces).

The changelog will say when we know.
