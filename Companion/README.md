# SonicFlow for iPhone and iPad

Turns an iPhone or iPad into a control surface for the Mac that runs SonicFlow. It connects straight to the Mac over your own network: no account, no cloud. It also runs on Apple Vision Pro as an iPad app.

- `Sources/` has the screens and the connection. `Remote/`, in the repository's root, has everything that doesn't need a screen or a network, and builds and tests on Linux. `Wire/` has what the Mac sends, shared with the Mac app.
- Needs iOS 17 or later, and Xcode 26 or later to build.

## Build and run

Open `Companion/SonicFlowRemote.xcodeproj` in Xcode, pick your team under Signing & Capabilities, and run it on your device. From a terminal, for a simulator:

```
cd Companion
xcodebuild -scheme SonicFlowRemote -destination 'generic/platform=iOS Simulator' -derivedDataPath build build
```

A simulator has no camera. Debug builds take the pairing link as an argument instead, or `-demo` for a made-up Mac. Add `-show` and `session`, `faders`, `vocal`, `search`, `settings`, `pair`, `offline`, `connecting` or `wrong` to open that screen:

```
.build/debug/sonicflow-cli --library /tmp/sonicflow-test serve --secure --pair     # on the Mac; prints the link
xcrun simctl launch booted com.nathanfennel.SonicFlowRemote -pair 'https://…/#pair=…&cert=…'
```

## How it decides which Mac to trust

Each Mac makes its own certificate. The QR code carries that certificate's SHA-256, and the app pairs only with a Mac that shows the same one. From then on it checks the key in the certificate, at whatever address, so a certificate renewed with the same key needs no new pairing. With a new key, the app says so and offers to pair again. When a code is typed instead of scanned, the app shows the certificate to compare with the Mac's screen before it sends the code. The token it gets back stays in the device's keychain, out of backups. **Revoke**, under Devices on the Mac, cuts a device off.

Taps are never saved up: one made while offline isn't sent later.
