# Getting started with iZotope RX

SonicFlow drives the iZotope RX Audio Editor from outside, through its default shortcuts and buttons. The iZotope RX starter pack opens and renders RX's modules, sends RX Connect clips back to your DAW, and has Repair and Edit and deliver decks, plus All commands. It works with RX 10, 11 or 12, whichever is installed. None of it has been run against a real RX yet, so tell us what doesn't work.

## Before you start

- **RX Standard or Advanced.** RX Elements has no Audio Editor in RX 10 and 11, only plug-ins, so the pack has nothing to drive. Deconstruct and Leveler need RX Advanced.
- **Default shortcuts.** The commands press RX's default Mac shortcuts, from the RX 11 manual. If you changed one in RX's settings, change the step to match.
- **Menus in English** for Send to RX in Pro Tools, which finds RX Connect in the AudioSuite menu by name.

## Your first ten minutes

1. Move SonicFlow to Applications, then open it. Setup asks for Accessibility, which lets it press keys and buttons in RX.
2. Open a file in RX and select a noisy stretch.
3. Press **Voice De-noise** to open the module, set it up, then **Render Voice De-noise** next time to process with those settings without opening the window.
4. Put the **Repair** deck on a 5 x 3 Stream Deck.

## Commands to try

- **Repair Assistant** opens it from its button at the top right.
- **Render De-click**, **Render De-hum** and the other Render commands process the selection with the module's current settings.
- **Spectral De-noise**, **Dialogue Isolate**, **Mouth De-click**, **Breath Control**, **De-ess**, **Normalize** and **Fade** have no keys in RX, so they open or render through the Modules menu.
- **Find similar event**, then **Next similar event**, to step through clicks or breaths like the one you selected.
- **Module Chain** and **Batch Processor** for whole files.

## A round trip from Pro Tools

1. In Pro Tools, select the clips and run **Send to RX** from the Pro Tools starter. It opens RX Connect from AudioSuite (under Noise Reduction or iZotope, however your plug-in menus are organised), chooses Repair and clicks Send.
2. Fix the audio in RX.
3. Run **Send back to your DAW** in RX (Command-Return).
4. Back in Pro Tools, run **Render RX Connect**.

## What isn't checked yet

- Nothing in the pack has been run against a real RX. The keys come from the RX 11 manual; RX 12's release notes list no changes to them.
- Repair Assistant's button name, and the Repair choice in RX Connect, are from the manual's wording, not read from the app.
- The Modules menu commands try Modules > Open Module Window > the module, then the module straight under Modules, since the manual doesn't give the submenu titles.
- `sonicflow-cli probe rx-menus` records RX's menus and window, to check the pack in one pass.
