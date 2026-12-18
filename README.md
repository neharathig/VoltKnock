# VoltKnock

A tiny macOS menu bar app that nags you to plug in your MacBook, and gets harder to ignore the lower your battery goes.

macOS's built-in low battery warning is easy to miss, especially in full-screen apps or with Focus modes on. VoltKnock escalates instead:

| Battery | What happens |
|---|---|
| 20% | Banner in the top-right corner, soft chime. Fades after a few seconds. |
| 15% | Larger banner that stays until clicked, with a snooze button. Spoken warning. |
| 10% | Dialog in the middle of a dimmed screen. Spoken warning. Comes back every minute. |
| 5% | Full-screen red glow with a huge number. Alarm and voice repeat. Stays until you plug in. |

Plugging in clears everything and resets the levels. All of this is configurable.

## Screenshots

**20%**: a gentle banner.

![20% banner](docs/screenshots/alert-20.png)

**15%**: a bigger banner that stays until you act.

![15% banner](docs/screenshots/alert-15.png)

**10%**: a dialog over a dimmed screen.

![10% dialog](docs/screenshots/alert-10.png)

**5%**: full-screen red alert until you plug in.

![5% full-screen alert](docs/screenshots/alert-5.png)

## Install

You need a Mac running macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`). No Xcode project and no dependencies.

```sh
git clone https://github.com/neharathig/VoltKnock.git
cd VoltKnock
make install        # builds and copies VoltKnock.app to ~/Applications
open ~/Applications/VoltKnock.app
```

Then use the menu bar icon, **Launch at login**, to start it automatically.

Because the app is ad-hoc signed (not notarized), if macOS blocks the first launch, right-click the app, choose **Open**, and confirm.

Other targets: `make run`, `make universal` (Apple Silicon + Intel), `make uninstall`, `make clean`.

## Using it

Click the battery icon in the menu bar:

- See the current level and the next alert point.
- **Mute alerts for 10 minutes.**
- **Preview alert** shows any level without draining your battery.
- **Launch at login**, **Open config file**, **Reload config**.

The full-screen alert deliberately has no button. If you really need to work through it, hold **Option** and click to hide it for 5 minutes (turn this off with `allowEmergencySnooze`).

## Configuration

Edit `~/Library/Application Support/VoltKnock/config.json` (created on first run), then choose **Reload config**. Set `VOLTKNOCK_CONFIG=/some/path.json` to use a different file.

```jsonc
{
  "menuBarIcon": "bolt",          // bolt (quiet, default) | battery (glyph + percentage)
  "pollSeconds": 15,              // safety-net check interval; power changes are detected instantly
  "soundEnabled": true,
  "speechEnabled": true,
  "allowEmergencySnooze": true,
  "levels": [
    {
      "percent": 10,
      "style": "dialog",          // banner | bannerWithActions | dialog | fullscreen
      "title": "Plug in your charger",
      "message": "{remaining} Plug in now to avoid losing work.",
      "sound": "Sosumi",          // any macOS system sound name, or an absolute file path
      "speech": "Battery at {percent} percent. Please plug in your charger.",
      "repeatSeconds": 60,        // omit to alert only once
      "autoDismissSeconds": null  // banners only
    }
  ]
}
```

Add, remove or reorder levels freely. `{percent}` and `{remaining}` ("About 40 minutes left.") can be used in `title`, `message` and `speech`.

## How it works

- `Battery.swift` reads the internal battery through IOKit and is notified instantly on power changes.
- `Planner.swift` is the pure decision logic (which level is current, is it time to alert again). No UI, easy to test.
- `Presenter.swift` and `AlertViews.swift` draw the alert windows (SwiftUI in borderless panels that float over full-screen apps) and play sounds and speech.
- `StatusController.swift` is the menu bar icon and menu; `AppController.swift` wires everything together.

No network access, no analytics, no data leaves your Mac.

## Developing

```sh
scripts/build-app.sh
build/VoltKnock.app/Contents/MacOS/VoltKnock --fake-percent 5      # pretend the battery is at 5%
build/VoltKnock.app/Contents/MacOS/VoltKnock --fake-percent 5 --fake-plugged
build/VoltKnock.app/Contents/MacOS/VoltKnock --preview 10          # show the 10% alert right after launch
```

## Ideas / roadmap

- Tests for `Planner`
- Notarized release builds and a Homebrew cask
- Per-level colors and a settings window
- Alert on unplugged / plugged in events

## License

MIT, see [LICENSE](LICENSE).
