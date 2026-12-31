# Building from source

You need macOS 14 or later, Xcode 15.3 or later (or its command line tools) and Node 18 or later.

```
git clone https://github.com/fennelouski/sonicflow.git
cd sonicflow
scripts/build-app.sh
mv build/SonicFlow.app /Applications/
open /Applications/SonicFlow.app
```

Move it to Applications before you open it, because permissions you give a copy elsewhere don't follow it when it moves. To install a newer build, quit SonicFlow and delete the old copy first.

The clone and build steps above were last run on 23 December 2026, on a Mac Studio (Apple silicon, macOS 26, Swift 6.4, Node 22), where they took about two minutes. An earlier build's engine tests pass on a Mac too. If a newer `main` doesn't build, a pull request with the fix is welcome.

The build script builds the phone and tablet app, builds the Mac app in release mode, copies in the starter packs and help, and signs it for this Mac. To sign for distribution, set `SIGN_ID` to your Developer ID, or use `scripts/release-app.sh` below.

**Send feedback** in a build of yours reaches SonicFlow's maker, like any other copy. To collect reports yourself, see [Feedback/README.md](https://github.com/fennelouski/sonicflow/blob/main/Feedback/README.md).

The engine, the command-line tool and the phone app also build and test on Linux:

```
swift test
cd Surfaces && npm ci && npm run build
```

`scripts/check.sh` runs those and every other check that doesn't need the Mac app or a DAW: pack lint, generated docs, and the script, Pro Tools stand-in and website tests. Run it before sending a change; nothing runs on GitHub.

The IBM Plex fonts in `third_party/fonts` (SIL Open Font License) are copied into the app. Add other `.ttf` or `.otf` files there to bundle them too.

The color icons in `third_party/art` (Microsoft Fluent Emoji, MIT) are copied into the app with their license.

## Check that the app opens

```
scripts/smoke-app.sh
```

This opens the built app on an empty library, goes through setup and every screen in all four designs, and then the feedback window, and saves a picture of each to `build/screens`. If the app crashes, it says which screen did it and prints the crash report. It doesn't touch your own library, settings or Stream Decks, and needs no permissions. With `--launch` it first opens the app the normal way for 15 seconds; that does use your own library and devices.

## The first run on a real Mac

Much of SonicFlow has only been built and tested on Linux, and the pack commands were written from each DAW's documentation. Before calling them working, record what each DAW actually shows:

```
.build/release/sonicflow-cli probe          # list the probes and what each answers
.build/release/sonicflow-cli probe all --out probes
```

Open Pro Tools with a session (with a few tracks, a plug-in on insert A of the first track, a few markers and a saved window configuration), Logic Pro and Ableton Live first, and allow Accessibility for the terminal you run it from. Each probe opens one part of an app (a menu, Pro Tools Search, Playback Engine, the Commit Tracks window, a context menu, the audio settings), records its menus and controls with `menu.list` and `ui.dump`, and closes it again; none changes a session. It writes `<probe>.json` and `<probe>.md` per probe. The Markdown answers the open questions in `WORKLOG.md` under Unverified, such as the exact title of Window > Pro Tools Search and the name of Logic's I/O Buffer Size pop-up.

The menu probes also record every shortcut in the app's menus. This compares a pack's shortcuts with them, without pressing a key:

```
.build/release/sonicflow-cli check-shortcuts probes/logic-menus.json Packs/logic-pro-starter
```

It lists each command beside the menu item its shortcut belongs to, so a command that presses the wrong keys stands out. Shortcuts that no menu shows still need trying. Leave out the pack folder to check your own library.

## Releasing a signed, notarized build

You need a paid Apple Developer account, and to be its Account Holder. Do this once, on the Mac that makes the releases:

1. Create a **Developer ID Application** certificate: Xcode > Settings > Accounts, choose your team, **Manage Certificates**, then **+** > **Developer ID Application**. It goes into your login keychain. An Apple Development certificate isn't enough.
2. Make an app-specific password for your Apple ID at [account.apple.com](https://account.apple.com), under Sign-In and Security. Then run this in Terminal and paste that password when it asks. It's kept in your keychain:

   ```
   xcrun notarytool store-credentials sonicflow-notary --apple-id <your Apple ID> --team-id <your team ID>
   ```

`scripts/release-app.sh --check` says whether both are ready. Then each release:

```
scripts/release-app.sh
```

It builds for Apple silicon and Intel and signs with the first Developer ID Application certificate it finds (or `SIGN_ID`), with the hardened runtime and the entitlements in `App/SonicFlow.entitlements`. It then sends the app to Apple's notary service, an automatic check with no review by a person, staples the ticket, checks that Gatekeeper accepts a freshly unpacked copy, and leaves `build/SonicFlow-<version>.zip` with its SHA-256. If Apple says no, it prints the reasons and leaves no zip. The first time, macOS may ask to let `codesign` use the key: choose **Always Allow**.

Back up the certificate with its private key (Keychain Access > My Certificates > Export). Apple allows five of them, and an update signed by another team would lose people's permissions.

## Publishing the website

The site is static: `node scripts/build-site.mjs` builds it into `Site/dist`. It is served at `sonicflow.nathanfennel.com` from the nathanfennel.com website repository, whose `next.config.ts` maps that host onto its `public/sonicflow` folder. To update it:

```
WEBSITE_REPO=../nathanfennel.com scripts/deploy-site.sh
RELEASE_ZIP=build/SonicFlow-0.1.0.zip WEBSITE_REPO=../nathanfennel.com scripts/deploy-site.sh   # also serve the release at /download/
```

Releases already in `/download/` stay when you update the site without `RELEASE_ZIP`.

The script builds the pack index and the site, runs the site tests and copies `Site/dist` into `public/sonicflow`. Then commit and push the website repository; Vercel deploys it from `main`.

`Site/site.json` holds the values that change at release: set `downloadURL` (for example `https://sonicflow.nathanfennel.com/download/SonicFlow-0.1.0.zip`) and `notarized: true` once a notarized build is up, and `projectURL` once the repository is public (`license` is set: GPL-3.0). The page's wording follows them: before a download exists it says it's a pre-release.
