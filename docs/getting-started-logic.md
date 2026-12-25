# Getting started with Logic Pro

SonicFlow drives Logic Pro from outside, through its menus and key commands. The Logic Pro starter pack has commands for tracking, editing, comping and mixing, and 9 decks, including Screensets, Plug-ins and All commands. Most of it has been run in Logic Pro 13.0.1. No other version has been tried, so tell us what doesn't work.

## Before you start

- **Menus in English.** Commands find menu items by their English names.
- **Default key commands.** About 30 commands choose Logic's menu item, so your own key commands don't matter to them. The others press Logic's default key commands. **Logic keeps your keys when you update it**, so a Mac that had an older Logic can have older keys. Track zoom, Clear or recall solo and Loop regions have no menu item, so SonicFlow reads the key your Logic has for them. To see yours, open Logic Pro > Key Commands > Edit Assignments (Option-K). If you changed a key, change the step to match.
- **Logic 11: Enable Complete Features** (Settings > Advanced). A Simplified Mode button in the control bar means it's off. Without it, Logic hides Autopunch, Quick Swipe Comping, track stacks and changing key commands, and the commands for them do nothing. Logic 12 always has every feature.
- **Logic 12.3 and 13.** Some default keys moved: track zoom went to Option-Command in 12.3, and Smart Controls (Y) and Flex (F) changed in 13. The pack reads your Logic version and presses the key that version uses; Show Browser is offered on 13 only, and Toggle track zoom before 12.3 only.

## Your first ten minutes

1. Move SonicFlow to Applications, then open it. Setup asks for Accessibility, which lets it choose menu items and read windows in Logic.
2. Open a project in Logic, then choose **Check my DAW**. Logic's commands mostly press keys, so most are listed as not checked: try a few from the deck instead.
3. Make your first command from a menu item, and give it a shortcut if you like. Shortcuts need Input Monitoring.
4. Put the **Transport and markers** deck on your Stream Deck or a paired phone.

## Commands to try

- **Open mixer window** chooses Window > Open Mixer, so Check my DAW can check it.
- **Join regions** chooses Edit > Bounce or Join > Join (Bounce and Join in Logic 11; the pack carries both names).
- **Go to marker** moves to marker 1 to 19 and sets the locators.
- **Autopunch on or off** and **Cycle on or off** toggle from a key.
- **Automation mode for all tracks** sets every track to Off, Read, Touch or Latch.
- The **Screensets** deck recalls screensets 1 to 5, as Logic's number keys do. Make each screenset first from the Screenset menu.

## Bounce queue

**Bounce queue**, on the Delivery deck, bounces a folder of projects while you're away. Logic has no scripting interface, so SonicFlow uses Logic's own windows, and the Mac can't be used for anything else meanwhile.

1. Set up Logic's Bounce window once, for any project: format, bit depth, normalize and the rest. The queue uses those settings for every project. It stops if burning a disc is on.
2. Save and close every project. The queue won't start while one is open, so it can't touch your work.
3. Run it and choose a folder (its subfolders count too) or one project. **Newest in each folder** bounces only the project saved last in each folder. To leave songs out, give them or their folder a label in Finder and choose it.
4. Read the plan. Nothing happens until you say yes.

Each file goes in a **Bounces** folder next to its project, with the project's name. A name that's taken gets a number, and nothing is ever replaced. Each project is closed without saving.

- **A project with an autosaved version** is left out, because Logic asks which version to open and choosing one throws the other away. Open and save it first.
- **An audio file is missing:** the project isn't bounced. The queue names the file, closes the project and goes on.
- **Logic asks something else:** the queue cancels, notes what Logic asked and goes on with the next project. If there's no Cancel button, it stops and leaves the question for you.
- **Another project turns up**, or the queue can't tell what Logic is doing: it stops, and presses nothing more.
- **You stop the command:** a bounce that's running goes on in Logic. Command-Period there cancels it.

The run log lists what printed and what didn't, and the key counts as it goes. Afterwards Logic's save window opens on the folder it did before.

Whole queues of three or four short projects have been run in Logic Pro 13.0.1, bouncing AIFF files offline, with missing audio, autosaved versions, labels and Stop. Not tried yet: other Logic versions, real-time bounces, MP3 and M4A, songs with missing plug-ins or sampler sounds, and long queues. Try it on two or three songs first.

## What isn't checked yet

- Only Logic Pro 13.0.1 has been tried. A command that hasn't been seen to work there says "Not yet confirmed in Logic" in its description.
- **Insert plug-in** stops if Logic's plug-in search doesn't open or finds nothing by that name. It adds the first match, so use the plug-in's full name.
- **Time signature** stops on Logic 13 without doing anything: on a Mac with older keys, its key turned every track off.
- Settings that hide features on Logic 11 aren't visible to SonicFlow, nor are changed keys, except for track zoom, Clear or recall solo and Loop regions.

See also: [Requirements and known issues](known-issues.md), [User guide](user-guide.md).
