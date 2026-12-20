# SlowQuitApps

A macOS menu bar app that puts a moment of thought between you and an accidental `⌘Q`.

Hold `⌘Q` and a progress ring appears in the center of the screen: keep holding until it
completes and the frontmost app quits; let go at any time and nothing happens. The delay
is configurable from 0.1 to 10 seconds (1 second by default).

## Features

- **Delay on ⌘Q** — configurable from 0.1 to 10 seconds (default 1 second)
- **Progress ring overlay** — shown in the center of the screen with the target app's
  name while you hold `⌘Q`; release early to cancel
- **Per-app rules** — either delay *all* apps except a list, or *only* the apps in a list
  (add running apps, choose from Finder, or drag a `.app` into the list)
- **Bilingual interface** — English and 简体中文, switchable in Settings (takes effect
  after relaunch)
- **Launch at login** — via the bundled login-item helper
- **Permission status at a glance** — Settings shows whether Accessibility permission is
  granted, with one click to System Settings
- **Menu bar controls** — pause/resume the delay, open Settings, check permission, quit
- **Hideable menu bar icon** — hide the icon for a clean menu bar; a manual relaunch
  always opens Settings so you never lose access (the login-item helper starts the app
  silently)

## Requirements

- macOS 11 (Big Sur) or later
- Universal binary: Apple Silicon and Intel
- Building only needs the Command Line Tools (`xcode-select --install`) — no full Xcode

## Installation

SlowQuitApps is built from source:

```bash
git clone https://github.com/Leo7Guo/SlowQuitApps.git
cd SlowQuitApps
./build.sh
open build/SlowQuitApps.app
```

`build.sh` generates the app icon, compiles both architectures with `xcrun clang`,
embeds the login-item helper (`SlowQuitAppsLauncher.app`), and verifies the signature
and architectures. When a code-signing identity named **SlowQuitApps Dev** exists in
your keychain it is used instead of ad-hoc signing, so TCC grants such as Accessibility
survive rebuilds (create one via Keychain Access → Certificate Assistant → Create
Certificate, kind *Code Signing*). The result is a signed universal app at
`build/SlowQuitApps.app`. Move it to `/Applications` if you plan to use *Launch at
login* (the helper prefers a stable location).

### Grant Accessibility permission

SlowQuitApps needs Accessibility permission to watch for `⌘Q`:

1. Open **Settings** → *Accessibility Permission* → **Open System Settings…**
   (or go to System Settings → Privacy & Security → Accessibility manually)
2. Find **SlowQuitApps** in the list and turn it on

The change takes effect immediately — no restart needed.

> **Tip:** if the switch is already on but has no effect (a stale record from an earlier
> install or rebuild), remove SlowQuitApps from the list with **−**, re-add the current
> `SlowQuitApps.app` with **+**, and turn it on again. Re-signing or rebuilding the app
> always requires re-granting this permission.

![Accessibility permission status](docs/images/permission-status.png)

## Usage

SlowQuitApps lives in the menu bar (the ✋ hand icon):

![Menu bar menu](docs/images/menu-bar.png)

- **Hold `⌘Q`** in any target app — a progress ring counts down; release to cancel,
  keep holding to quit:

![Hold ⌘Q to quit](docs/images/quit-overlay.gif)

- **Pause delay / Resume delay** — temporarily disable or re-enable interception
- **Settings…** — or launch the app with `--preferences` to open the Settings window
  directly:

  ```bash
  open -a SlowQuitApps --args --preferences
  ```

All changes in Settings take effect immediately; no restart required (except the
language, which applies on relaunch).

## Configuration

### General

![General settings](docs/images/settings-general.png)

- **Delay before quitting on ⌘Q** — 0.1 to 10 seconds, default 1 second
- **Language** — English or 简体中文 (relaunch to apply)
- **Show progress ring** — toggle the center-screen overlay while holding
- **Show menu bar icon** — hide the icon for a clean menu bar; if hidden, relaunch
  SlowQuitApps to reopen this window and re-enable it
- **Launch at login**
- **Accessibility Permission** — current status, with a shortcut to System Settings
- **Restore Defaults…** / **Quit SlowQuitApps**

### Apps

![Apps settings](docs/images/settings-apps.png)

- **Delay all apps, except those in the list below** — blacklist mode
- **Delay only apps in the list below** — whitelist mode

When the list is empty: blacklist mode delays every app; whitelist mode delays none.
Finder and SlowQuitApps itself are never delayed. You can also drag a `.app` directly
into the list.

## How it works

SlowQuitApps installs a global event tap that intercepts `⌘Q` key presses. While you
hold the keys it shows the progress ring and swallows the events; the quit only goes
through when the hold outlasts the configured delay. Compared with the original
project, the event monitoring and hold handling were rewritten to fix timeouts that
stopped working and occasional quits of the wrong app.

## Credits & license

SlowQuitApps is based on [dteoh/SlowQuitApps](https://github.com/dteoh/SlowQuitApps).
This fork adds a fully localized GUI (English / 简体中文) with an in-app language
switcher, per-app interception lists, a bundled Settings window, and build-script
improvements.

Licensed under the [GNU GPL v2](LICENSE).
