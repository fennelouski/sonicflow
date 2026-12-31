# SonicFlow

Macros, decks and control surfaces for your DAW and every other Mac app. Free for everyone, forever: no paid tiers, no account, no subscription and nothing that stops working when you're offline. Every feature is in the one free version.

*SonicFlow is a working name.*

- **Commands**: macros built from steps (menus, buttons, keys, waits, files, shell, AppleScript, MIDI, OSC), or JavaScript scripts with the same actions.
- **Decks**: grids of buttons for Stream Deck, the menu bar, a floating strip, and phones and tablets on the same Wi-Fi.
- **Triggers**: keyboard shortcuts, MIDI, OSC, Stream Deck keys and phone buttons, scoped to an app or window.
- **Clear failures**: every run is logged; a failed run says which step stopped, what it was looking for, and what to try.
- **Teams**: share a library through a shared folder or git, with roles, reviews, conflicts you resolve by choosing, and a brand kit.
- **Plain files**: commands, decks, themes and packs are JSON you can read, diff and keep in version control.

## Layout

| Folder | |
|---|---|
| `Engine` | Command format, library layers, runner, run log, search. Portable. |
| `Actions` | Portable actions (files, shell, flow, variables), and `Actions/Mac`: Accessibility, menus, keys, mouse, windows, MIDI out. |
| `Triggers` | Trigger resolution, OSC listener, Stream Deck protocol, and `Triggers/Mac`: hotkeys, MIDI in, Stream Deck over HID. |
| `Server` | The local HTTPS and WebSocket server for phones and tablets, with pairing. |
| `Sync` | Shared folder watching, git sync, conflict detection, team invites. |
| `Themes` | Theme format, built-in themes, contrast checks. |
| `ScriptAPI` | The JavaScript API and its JavaScriptCore runner. |
| `Core` | Ties the above together; packs. Shared by the app and the CLI. |
| `App` | The SwiftUI Mac app. |
| `CLI` | `sonicflow-cli`: run, lint, serve, import and export from Terminal, and `mcp` for AI coding agents. |
| `Companion` | The iPhone and iPad app (SwiftUI), built on `Remote` and `Wire`. |
| `Remote` | The iPhone and iPad app's side of the connection, without its screens. |
| `Wire` | What the Mac sends phones and tablets. |
| `Surfaces` | The phone and tablet web app (TypeScript, no framework). |
| `Packs` | Starter packs. |
| `Site` | The project website, built by `scripts/build-site.mjs` into `Site/dist`. The home page's 3D scroll story is `Site/story/story.js` (three.js, vendored); `scripts/story-stills.mjs` retakes its still pictures. |
| `docs` | User guide, command format, script API, action reference, packs, themes, migration. Bundled into the app's Help. |

## Building

The app needs macOS 14 and Xcode 15.3 or later. Everything except `App` and the `*/Mac` folders also builds and tests on Linux.

```
swift test                 # engine, triggers, server, sync, themes, core
scripts/build-app.sh       # build/SonicFlow.app (macOS)
cd Surfaces && npm ci && npm run build
node Tests/ScriptAPI/prelude.test.js
node Tests/Surface/e2e.js  # needs Playwright
node Tests/Surface/e2e-osc.js  # a stand-in Live over OSC, with the phone surface
node scripts/build-site.mjs   # website into Site/dist
node Tests/Site/site.test.js
```

The website reads the version from the source. Set the repository, download link and license in `Site/site.json` at release time; until then the site offers build-from-source instructions instead of a download and hides the GitHub links.

To bundle IBM Plex, put its `.ttf` or `.otf` files in `third_party/fonts`; without them the app uses the system font.

## Command line

```
swift run sonicflow-cli list
swift run sonicflow-cli run "New vocal track" --dry-run
swift run sonicflow-cli run "Save as next version" --json | jq -r .variables.name
swift run sonicflow-cli lint Packs
swift run sonicflow-cli serve --pair
swift run sonicflow-cli mcp            # MCP server on stdio for an AI coding agent
swift run sonicflow-cli actions --markdown > docs/actions.md
```

## Status

Version 0.1.0. The V1 feature set from the product requirements is in place: library and editors, run log and troubleshooting, triggers, Stream Deck, phone surfaces and the surface designer, teams and sync, themes and brand kits, packs and AppleScript import. Voice commands, the assistant, direct delivery integrations, and local-network sync are later versions and are marked that way in the app.

It builds on a Mac (Apple silicon, macOS 26) and its engine tests pass there. It has run there and driven Logic Pro 13.0.1. It hasn't been tried with Pro Tools, Live or a real Stream Deck, and there's no signed release yet. If you can try it, see [Building from source](docs/building.md) and its section on the first run.

## License

SonicFlow is licensed under the GNU General Public License, version 3 (GPL-3.0). See [LICENSE](LICENSE). It's free for everyone, and anyone who shares a changed version must share its source under the same license, so every copy stays free.

The color icons in `third_party/art` are from Microsoft's Fluent Emoji, under the MIT license; the fonts in `third_party/fonts` are IBM Plex, under the SIL Open Font License.
