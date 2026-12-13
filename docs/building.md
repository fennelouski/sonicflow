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
