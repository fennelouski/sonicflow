# Color icons

From Microsoft's [Fluent Emoji](https://github.com/microsoft/fluentui-emoji), 3D style, under the MIT license in
`LICENSE`. Taken from the npm package `@lobehub/fluent-emoji-3d` 1.1.0, cropped and scaled to 128 pixels, and named for
what they show. The gray parts of the cloud, headphones, antenna, gear, keyboard and fader are tinted, and the
stethoscope and plug lightened, so they stand out on light and dark panels. `scripts/build-app.sh` copies them into the app; `App/Design/Art.swift` lists them. The phone page's build copies the ones it uses, and the iPhone and iPad app has copies in
`Companion/Sources/Assets.xcassets/Art`; `Tests/App/design.test.js` fails if a copy differs.

To add one, put a square 128-pixel PNG here and its name in `Art`. The picture tour fails if a listed one is missing.
