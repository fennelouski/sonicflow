# Privacy

{{APP_NAME}} has no account, no analytics, no automatic crash reporting and no telemetry. It sends us something about you or your work only when you write feedback in the app and press **Send**. The only time it contacts this website is when you open Browse packs. Both are described below.

## What stays on your Mac

Commands, decks, triggers, run logs and failure screenshots are files in your library folder, `~/Library/Application Support/{{APP_NAME}}`. Failure screenshots are only taken when you allow Screen Recording.

{{APP_NAME}} also keeps a log of the current session and the one before it, so you can add it to feedback. It stays on your Mac unless you send it.

## Feedback you send

**Send feedback** in the app uploads a report when you press **Send**. Nothing leaves your Mac before that.

- **What you add:** what you type, a voice recording, pictures, and any files or folders. The microphone is only on while you record. A picture of the {{APP_NAME}} window you were in is there from the start, and you can remove it.
- **What {{APP_NAME}} adds:** versions and health checks, the screens, runs and messages of the session, your last failed commands, and a stack trace. After a crash, it can also add macOS's crash report. You can read each part in full and leave it out.
- **What it takes out:** your home folder's path and your account name, from the parts it adds. Names of commands, decks and devices stay in. What you type, record or attach is sent as it is.
- **Where it goes:** over an encrypted connection to a private store, hosted by Supabase, that only {{APP_NAME}}'s maker can open.
- **Your internet address:** to stop floods of reports, the store keeps a scrambled form of it for about two days, not the address itself.

## What else leaves your Mac, and only when you set it up

- **Team libraries** sync through the shared folder or git repository you chose. Your name and your Mac's name are written next to changes you make there, so your team can see who changed what.
- **Phones and tablets** you pair connect to your Mac over your own network, encrypted with your Mac's own certificate. Nothing goes through the internet.
- **Browse packs** downloads the pack index you choose (this website's, unless you change it) and the packs you pick, when you open it. Those requests carry no account or ID, only what any web request does, such as your IP address, which the host's logs may record.
- **Commands you write** can open web pages, send network messages or run shell commands. Packs that do any of this say so before you install them, and those commands are reviewed once before they first run.

## This website

This site is static pages, fonts included. It loads nothing from other sites and uses no cookies, analytics or trackers.
