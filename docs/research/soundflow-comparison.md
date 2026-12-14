# SonicFlow and SoundFlow compared

Research from public pages only, checked 13 December 2026 (round 1). Nothing
was signed up for, downloaded or submitted. Forum posts are anecdotal and span
2021–2026. Re-check before quoting any of this on the marketing site.

## Product

| Area | SoundFlow | SonicFlow | Gap |
|---|---|---|---|
| Visual macros | Drag-and-drop actions, return values as variables, "Copy as JavaScript" | Yes | Parity |
| Scripting | JavaScript `sf.*` API, AppleScript, Apple Shortcuts, Chrome DOM | JavaScriptCore with the same actions as macros | No Shortcuts or Chrome DOM |
| Parameterised commands | Command Templates: typed properties, presets each with their own trigger | Variables, prompts and presets (saved answers, each usable on a key, trigger or OSC address) | No typed template properties |
| Pro Tools SDK (PTSL) | Timeline selection, markers, track mute/solo/create, session info, clip export | UI automation only | **Major gap** |
| In-Pro-Tools integration (SFX) | Built into Pro Tools 2025.10+, runs without focusing the window | None | Probably needs Avid |
| Ready-made content | 1,700+ Pro Tools macros, 1,400+ Logic, 900+ Sibelius | Four starter packs (Pro Tools 81 commands, Logic 28, Live 22, utilities 4) | **Major gap** |
| Triggers | Keyboard, MIDI, OSC, app/window, Stream Deck incl. Plus knobs, EUCON, voice | Keyboard, MIDI, OSC, Stream Deck incl. + dials and Pedal, phone, app/window/file/schedule/wake/device events | No voice or EUCON |
| Surfaces | iOS/Android app (Pro), Mac-screen surfaces, designer with buttons, faders, XY pads, text fields, tables, images, scriptable state | Browser surface over local Wi-Fi with TLS; designer with buttons, faders, labels and groups; keys light from app state | Fewer element types; no Mac-screen surfaces |
| AI | Session Assistant, transcription | None | Lower priority |
| Debugging | Error window, element debug, "Get help" posts logs to forum | Dry run, step-through, run log with screenshots, post-update check | **SonicFlow ahead** |
| Sharing | Public store; team sharing on Business only; triggers don't travel | Packs with permission review, shared folder or git, roles, proposals | Ahead on teams, behind on discovery |
| Account | Account required, mostly online; offline mode is read-only | No account, fully offline | **SonicFlow ahead** |
| Price | Free / $10 / $12 / $20 a month; Business $249 per user a year. SoundFlow Free replaced the Avid Edition, which had no Stream Deck or custom macros; what Free includes is not stated on their pages (unverified, December 2026) | Free and open source | Ahead |

## What SoundFlow users complain about

1. Commands break when Pro Tools moves or renames things in an update.
2. Login and internet dependence (sign-outs, offline mode unreliable).
3. Subscription with no perpetual option; Stream Deck needs a paid tier.
4. Learning curve: "feels like programming", a month before it saves time.
5. Hard to discover the API; troubleshooting means posting logs to the forum.
6. Team sharing needs Business, and triggers don't travel with packages.

What they'd miss if they switched: the ready-made Pro Tools macros and decks,
forum scripts, cloud sync between studios, and specific helpers such as track
colours, aux sends, AudioSuite render and bounce automation.

## Onboarding

- SoundFlow inside Pro Tools 2025.10+: about 4 steps (sign in, verify email, panel appears, use free macros or tutorials).
- SoundFlow standalone (Logic, Ableton, Stream Deck, phone): about 13 steps — web signup, email verify, questionnaire, trial, download behind login, installer, permissions, sign in again, pick integrations, install companion app, first deck is a Finder deck.
- Known friction: DAW must be in English, Pro Tools tooltips on, `tccutil` reset after macOS updates.
- SonicFlow: about 6 steps, no account. Risks: no in-DAW presence, Gatekeeper on first launch, phone pairing, and whether the same DAW settings matter for UI automation (needs testing on a Mac).

## soundflow.org home page

Hero "Create more. Click less.", trial and download buttons, autoplay video,
customer logos, alternating feature blocks (Stream Deck, touch surfaces,
macros, knobs), integrations grid, artist profiles, social videos, feature
tiles, store, four named testimonials, trial call to action. Weak spots: the
hero sits below release-news cards, stale news, a block linking to a
discontinued program, and the download needs a login.

## Recommendations taken into the build list

Marketing page: download details under the button; lead with what really
differs (no account, offline, local files, open source) without claiming
SoundFlow has no free tier; a dated, sourced comparison table; a "Coming from
SoundFlow?" section; demo slots; honest social proof only; an FAQ; say how
teams sync without accounts.

Onboarding: explain each permission and deep-link to System Settings with a
re-check button; QR pairing; a guaranteed first win in Finder before any DAW
setup; an interactive tour; starter packs per DAW.

Product: Pro Tools PTSL integration; a much bigger built-in Pro Tools library;
an `sf.*` script compatibility layer; command templates with presets;
version-aware element maps with a shared fix feed; macro recorder; higher-level
DAW helpers; surfaces with live state; Logic, RX and Ableton packs; a git-backed
community pack index.

## Sources

soundflow.org (home, pricing/personal, pricing/business, docs: getting-started,
macros, command-templates, decks/mobile-devices, packages/business-sharing,
licensing/offline, reference/architecture, sfx, changelog, avid),
forum.soundflow.org threads 13285, 14032, 14821, 6129, 11991, 15486,
Sound On Sound review of SoundFlow 6 (December 2025), Tape Op review (2022).
