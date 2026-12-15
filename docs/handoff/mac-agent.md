# SonicFlow Mac handoff — December 15, 2026

## Machine
- Apple M1 Ultra; macOS 26.6.2 (25G83).
- Xcode 27.2 (27B52); Apple Swift 6.4.2, arm64.
- Found Logic Pro 12.4 and iZotope RX 8 Audio Editor 8.6.0. No Pro Tools, Ableton Live, Cubase, or Nuendo app bundle turned up in the scoped installed-app checks; custom or external installs not verified.
- Elgato Stream Deck 7.6.1 installed; Stream Deck XL enumerated over USB, not exercised.

## Build
This handoff starts from remote main at `866cfe68e033b20ce405ca03de035a64b48fc786`. No prior SonicFlow clone, bundle, stash, build output, probe log, or screenshot turned up in the filename search and common checkout/download locations. Nothing was recovered or cherry-picked. `swift build -j 2` compiled the native app and CLI. `CONFIG=debug scripts/build-app.sh` produced the arm64 SonicFlow 0.1.0 app; `codesign --verify --deep --strict` passed. This is debug/ad-hoc packaging, not a signed release. No standalone Xcode project is needed.

Fixed initial native compile errors:
- `App/Library/LibraryScreen.swift:33,48,224`: “cannot specialize non-generic type 'LibraryItem'” (SDK name collision). Explicitly import the engine's struct.
- `App/Library/LibraryScreen.swift:626`: “failed to produce diagnostic for expression” for the optional async ternary; assigning the closure in a branch works.
- `App/Onboarding/Onboarding.swift:564`: “cannot find type 'Workspace' in scope”; import Core. The same file's onboarding reader called `AXFinder.allPaths`; the existing implementation is `AXMenu.allPaths`.
- `App/Triggers/TriggersScreen.swift:42`: “cannot find 'Permission' in scope”; import Actions. Add explicit Combine imports for publisher-backed timers.

## Tests
With Node 22.18.0, built the site locally (did not publish) and ran the five ScriptAPI/PTSL/Site test files: 5 passed. The PTSL stand-in first failed at `Tests/PTSL/ptsl.test.js:195` because the macOS headless host lacked `system.notify`. Restoring the portable logging fallback fixes the fixture while the app still overrides it with native notifications. This is not a real Pro Tools result.

`swift test -j 2` finished with all 384 XCTest cases passing across six suites. Before correction, `Tests/SyncTests/SyncTests.swift:55` returned a truncated relative path and pack export reported `zip error: Nothing to do!`. Foundation produced different `/var` and `/private/var` spellings for temp roots and enumerated files. Normalize both before deriving paths in `Core/Packs.swift` and `Sync/Sync.swift`; focused tests and the final full suite passed. The final debug bundle was rebuilt after these fixes.

## App run
Not launched. No screens, permissions, or crash behavior verified on this machine. The attached Deck and active desktop were left alone.

## Probes
Not run. Do not substitute a probe of an existing real session. Use neutral disposable sessions for Logic and RX.

## Pro Tools SDK
No Pro Tools installation verified; no session or PTSL call executed.

## Signing
`scripts/release-app.sh` was not run. Certificate and notarization availability were not verified. The debug bundle passed ad-hoc signature verification only. No credentials, signed artifacts, or release were published.

## Open items
1. Launch and walk through onboarding, Library, both editors, decks, triggers, Settings and Troubleshooting; test the layout and keyboard flows in `App/RootView.swift` and `App/Library/LibraryScreen.swift` and all four designs. Re-run the build using the release configuration before distribution.
2. Launch the resulting bundle; verify onboarding and controls; run `sonicflow-cli probe` in disposable Logic 12.4 and RX 8.6.0 sessions. Test the connected Stream Deck XL only without disrupting an active workflow. Follow `docs/pro-tools-sdk.md` only on a host with a qualifying installed Pro Tools.
3. Verify the Apple signing identity and notary profile through `scripts/release-app.sh` after build and app acceptance. No release is part of this handoff.

## Not done
No live DAW automation, signing, hardware automation, launch/screenshots, or release. No production audio, personal details, or operational outputs were copied.
