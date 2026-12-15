# Building from source

You need macOS 14 or later, Xcode 15.3 or later (or its command line tools) and Node 18 or later.

```
git clone <repository> sonicflow
cd sonicflow
scripts/build-app.sh
open build/SonicFlow.app
```

The build script builds the phone and tablet app, builds the Mac app in release mode, copies in the starter packs and help, and signs it for this Mac. To sign for distribution, set `SIGN_ID` to your Developer ID.

The engine, the command-line tool and the phone app also build and test on Linux:

```
swift test
cd Surfaces && npm ci && npm run build
```

To bundle the IBM Plex fonts, put their `.ttf` or `.otf` files in `third_party/fonts` first. Without them the app uses the system font.

## The first run on a real Mac

Much of SonicFlow has only been built and tested on Linux, and the pack commands were written from each DAW's documentation. Before calling them working, record what each DAW actually shows:

```
.build/release/sonicflow-cli probe          # list the probes and what each answers
.build/release/sonicflow-cli probe all --out probes
```

Open Pro Tools with a session (with a few tracks, a few markers and a saved window configuration), Logic Pro and Ableton Live first, and allow Accessibility for the terminal you run it from. Each probe opens one part of an app (a menu, Pro Tools Search, Playback Engine, the audio settings), records its menus and controls with `menu.list` and `ui.dump`, and closes it again; none changes a session. It writes `<probe>.json` and `<probe>.md` per probe. The Markdown answers the open questions in `WORKLOG.md` under Unverified, such as the exact title of Window > Pro Tools Search and the name of Logic's I/O Buffer Size pop-up.
