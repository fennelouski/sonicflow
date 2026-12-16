# Write commands with an AI coding agent

SonicFlow's commands are plain files, and `sonicflow-cli mcp` lets an AI coding agent you already use, such as Claude Code or Cursor, work on them through the Model Context Protocol (MCP). The agent can read your commands and decks, write new ones into your personal library, check them and dry-run commands. It can't press a key, click a control or run anything for real: that stays with you.

The tool comes inside the app and runs on your Mac. SonicFlow itself sends nothing anywhere, but the agent sends what it reads, such as your commands, to wherever it sends your other work, usually its own company's servers.

We haven't tried this with a built app on a Mac yet. If the agent can't start the server, tell us which agent and macOS version you're on.

## Set it up

**Settings > Privacy** in SonicFlow shows the exact line for your copy of the app, with a **Copy** button. In Claude Code, paste it in Terminal:

```
claude mcp add sonicflow -- /Applications/SonicFlow.app/Contents/MacOS/sonicflow-cli mcp
```

Agents that take a JSON settings file, such as Cursor, use the same command:

```
{
  "mcpServers": {
    "sonicflow": {
      "command": "/Applications/SonicFlow.app/Contents/MacOS/sonicflow-cli",
      "args": ["mcp"]
    }
  }
}
```

Add `"--read-only"` after `"mcp"` (or `--read-only` at the end of the Claude Code line) to leave writing out: the agent can then read, search, check and dry-run, but not save. To use a library somewhere other than the usual folder, add `--library` and its path.

## What the agent can do

| Tool | What it does |
|---|---|
| `list_commands` | Lists commands with their ID, name, app, kind (macro or script) and layer (Personal, Team or Pack), filtered by text if given |
| `read_command` | Reads a command's file as it is on disk |
| `search_code` | Finds text inside commands: menu paths, control names, keys and script lines |
| `write_command` | Saves a whole command file to your personal library, then checks it |
| `lint_command` | Checks a command for unknown actions, missing settings, keys SonicFlow can't press, unknown variables and script errors |
| `dry_run` | Runs a command without touching any app and returns each step, with script lines |
| `list_decks`, `read_deck` | Lists decks and reads one: its size and each key's position, label and command |
| `write_deck` | Saves a whole deck to your personal library, then checks it, and says which keys point at commands that don't exist |
| `describe_actions` | The [action reference](actions.md), so macro steps use real actions |
| `script_api` | The script API's TypeScript declarations, so scripts use real calls |

## Asking for a command

Agents do best when they start from something that works. For example:

- "Read the Pro Tools starter's Bounce mix command, then write me one that bounces to MP3 and names the file after the session."
- "Find every command that clicks Track > New… and list which ones make stereo tracks."
- "Write a script command that solos the selected track and opens its first insert. Lint it and dry-run it."
- "Make a 3 by 5 deck of my mixing commands, with the ones I'd reach for most on the top row."

The agent writes the file; SonicFlow picks it up within a couple of seconds and shows a note naming it. Open it in the editor, read the steps, and run it yourself, at first with **Step through**.

## What stays safe

- **Nothing runs for real.** The server has no tool that runs a command against an app. A dry run only describes the steps.
- **Every save can be undone.** Each write keeps the version before it in the command's **History**, where **Preview** shows what changed before you **Restore**.
- **Packs and team commands aren't changed.** A write with the ID of a pack or team command saves a personal copy that overrides it on this Mac; delete the copy to go back.
- **Unsaved edits stay yours.** A command you have open with unsaved changes keeps them when a file changes underneath.
