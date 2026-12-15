# Run commands by voice

SonicFlow has no voice engine of its own, but macOS does. **Voice Control**, in System Settings > Accessibility, runs on your Mac without a network connection, and its custom commands can press a keyboard shortcut. Give a SonicFlow command a shortcut, then teach Voice Control a phrase that presses it, and "print the mix" runs your Print mix command. It's free, like the rest of SonicFlow, and nothing you say leaves your Mac.

We haven't tried this on a Mac yet. If a phrase doesn't run its command, tell us which macOS version you're on.

## Set it up

1. In SonicFlow, give the command a keyboard shortcut on the **Triggers** screen. Pick one that nothing else uses, such as Control-Option-Command-P: the keyboard map shows what's taken.
2. Open **System Settings > Accessibility > Voice Control** and turn **Voice Control** on. The first time, macOS downloads its speech files.
3. Click **Commands**, then **+**.
4. Fill in the new command:
   - **When I say:** the phrase, such as "print the mix".
   - **While using:** Any Application, or just your DAW.
   - **Perform:** Press Keyboard Shortcut, then press the shortcut from step 1.
5. Click **Done**, then say the phrase.

## Tips

- Short, unusual phrases work best. "Print the mix" is less likely to be mistaken than "print".
- Voice Control listens all the time while it's on. Say "go to sleep" to pause it and "wake up" to start it again, so talkback and vocals don't set off commands.
- Each command with presets can have a shortcut per preset, so "marker three" and "marker four" can each go to their own marker.
- Voice Control also types what you dictate into the focused field, which can help with command inputs such as a track or patch name.

See also: [User guide](user-guide.md), [Requirements and known issues](known-issues.md).
