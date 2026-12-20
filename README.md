# Calbar

A calendar in the macOS menu bar. Click the date for a month view and your upcoming events from every calendar: Mac Calendar (iCloud and the accounts in System Settings), Google Calendar and Microsoft 365. Join Zoom, Google Meet, Teams and Webex calls in one click, or open an event in Calendar.

Your events stay on your Mac. Calbar has no server.

## What it does

- **Menu bar:** the date and the next event ("Thu 17 · Daily standup in 12m"), just the date, just the next event, or an icon. You choose the date format and when the countdown starts.
- **Panel:** the month and the agenda side by side (the default), the month above the agenda, or the agenda first. Compact, Balanced or Airy.
- **Three styles:** Glass (the default), Paper and Mono, each light and dark. You pick one when you first open Calbar, and can change it in Settings.
- **Meetings:** a Join button on every event with a Zoom, Meet, Teams or Webex link. Zoom and Teams links can open in their apps.
- **Keyboard:** ⌥⌘D opens the panel from any app (you can change it). In the panel, arrows move between days, ↩ joins the next meeting, ⌘T goes to today, ⌘O opens in Calendar, and typing searches.
- **Every calendar, once:** connect Mac Calendar, Google and Microsoft in any mix. When a calendar arrives twice (a Google account in System Settings and signed in directly), Calbar shows each event once and keeps the direct copy, which has the meeting link.

## Build and run

Needs macOS 13 or later and Xcode or the Command Line Tools.

```bash
./build.sh --run
```

This builds `build/Calbar.app`, signs it and starts it. The first time, Calbar asks which calendars to connect. Mac Calendar needs your OK in the macOS prompt.

`build.sh` signs ad hoc, for this Mac only, so macOS may ask for calendar access again after a rebuild. Set `SIGN_IDENTITY="Apple Development"` to sign with your development certificate, and macOS remembers the permission from one build to the next. Set `DEVELOPER_ID` to sign for everyone with a Developer ID and the hardened runtime.

To make a download for everyone, sign with your Developer ID and notarize it with Apple:

```bash
DEVELOPER_ID="Developer ID Application: …" ./build.sh
Tools/notarize.sh build/Calbar.app
```

`Tools/notarize.sh` uses a `notarytool` keychain profile (`link-director` unless `NOTARY_PROFILE` names another) or the `NOTARY_KEY` variables, as its header says.

Run the tests with:

```bash
swift test
```

## Google and Microsoft sign-in

Mac Calendar works out of the box. Signing in to Google or Microsoft directly needs your own OAuth client IDs, which you create once:

1. Copy `Config.example.env` to `Config.local.env`. Git ignores it.
2. Follow the steps in that file to create a Google "Desktop app" client and a Microsoft Entra app registration, and paste the IDs in.
3. Build again.

Sign-in uses OAuth 2.0 with PKCE in your own browser and a one-off address on `127.0.0.1`. Tokens are kept in your Keychain. Calbar asks only to read your calendars.

Without client IDs, add the account in System Settings → Internet Accounts instead: Calbar shows it through Mac Calendar.

## Releasing

Releases work as in Link Director. On GitHub: **Actions → Release → Run workflow**, and pick which
part of the version goes up (patch by default).

1. It compares the code with the last release (the newest `v1.2.3` tag). Only `Sources`, `Resources`,
   `Package.swift`, `Package.resolved` and `build.sh` count, so README, website or workflow edits
   alone don't make a release. If nothing changed, it stops there and says so.
2. Otherwise it runs the tests, builds the app, signs it with the Developer ID, notarizes it, and
   makes a **draft** release with a `.dmg` (`Tools/make-dmg.sh`: an install window with an arrow from
   the app to Applications) and an `appcast.xml` signed for Sparkle (`Tools/make-appcast.sh`).
3. Open the draft, write the release notes and press **Publish release**. Publishing tags the commit,
   and puts the notes into the appcast (`Tools/appcast-notes.sh`), where Calbar's updater reads them.
   Running the workflow again before publishing replaces the draft.

Calbar checks `releases/latest/download/appcast.xml` about once a day (Settings, General, App), and
installs an update when you choose Install. `Tools/release-check.sh` is the check, and runs the same on
your Mac.

The workflow needs these repository secrets: `DEVELOPER_ID_P12` (the Developer ID certificate as a
base64 `.p12`) and `DEVELOPER_ID_P12_PASSWORD`; `NOTARY_KEY` (an App Store Connect API key's `.p8`
contents), `NOTARY_KEY_ID` and `NOTARY_ISSUER` (empty for an Individual Key); and
`SPARKLE_PRIVATE_KEY`, Calbar's own update key (`generate_keys --account calbar -x <file>` exports it).
`GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` and `MICROSOFT_CLIENT_ID` are optional: without them the
release has no direct sign-in, and still shows every account in Mac Calendar.

## Also from the same maker

[Link Director](https://itsmrakhil.github.io/link-director/): every link, in the right browser. A free Mac app that asks where each link should open: any browser, any Chrome profile, or straight in its app.

## Pictures

`Calbar --snapshot <folder> --demo` draws the panel in every style, Settings and the first-open window to PNG files, using made-up events. Leave out `--demo` to draw them with your own events.

```bash
build/Calbar.app/Contents/MacOS/Calbar --snapshot build/shots --demo
```

## Licence

MIT. See [LICENSE](LICENSE).
