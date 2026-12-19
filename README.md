# VoltKnock

A tiny macOS menu bar app that nags you to plug in your MacBook when the battery is low, and to unplug it when it is full. Both get harder to ignore the further the battery goes.

macOS's built-in low battery warning is easy to miss, especially in full-screen apps or with Focus modes on. VoltKnock escalates instead:

| Battery | What happens |
|---|---|
| 20% | Banner in the top-right corner, soft chime. Fades after a few seconds. |
| 15% | Larger banner that stays until clicked, with a snooze button. Spoken warning. |
| 10% | Dialog in the middle of a dimmed screen. Spoken warning. Comes back every minute. |
| 5% | Full-screen red glow with a huge number. Alarm and voice repeat. Stays until you plug in. |

Staying plugged in at 100% slowly wears the battery, so the same idea works in reverse while the charger is connected:

| Battery (charging) | What happens |
|---|---|
| 80% | Small banner. **Off by default**, turn it on in the config. |
| 90% | Banner that stays until clicked, with a snooze button. Spoken reminder. |
| 95% | Dialog over a dimmed screen. Comes back every 5 minutes. |
| 100% | Full-screen violet alert. Stays until you unplug. |

Plugging in clears the low battery alerts, and unplugging clears the unplug reminders. Each re-arms its levels. All of this is configurable.

VoltKnock only reminds you. It cannot stop the Mac from charging: that needs a privileged helper, and Apple's own Charge Limit (System Settings, Battery) only exists on Apple silicon with macOS 26.4 or later.

## Screenshots

**20%**: a gentle banner.

![20% banner](docs/screenshots/alert-20.png)

**15%**: a bigger banner that stays until you act.

![15% banner](docs/screenshots/alert-15.png)

**10%**: a dialog over a dimmed screen.

![10% dialog](docs/screenshots/alert-10.png)

**5%**: full-screen red alert until you plug in.

![5% full-screen alert](docs/screenshots/alert-5.png)

**Unplug reminders**

**80%** (optional):

![80% unplug banner](docs/screenshots/unplug-80.png)

**90%**:

![90% unplug banner](docs/screenshots/unplug-90.png)

**95%**:

![95% unplug dialog](docs/screenshots/unplug-95.png)

**100%**: full-screen until you unplug.

![100% full-screen unplug alert](docs/screenshots/unplug-100.png)

## Install

You need a Mac running macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`). No Xcode project and no dependencies.

```sh
git clone https://github.com/neharathig/VoltKnock.git
cd VoltKnock
make install        # builds and copies VoltKnock.app to ~/Applications
open ~/Applications/VoltKnock.app
```

The first launch registers VoltKnock as a login item, so the icon is back after every restart. You can turn it off with **Launch at login** in the menu.

Because the app is ad-hoc signed (not notarized), if macOS blocks the first launch, right-click the app, choose **Open**, and confirm.

Other targets: `make run`, `make universal` (Apple Silicon + Intel), `make uninstall`, `make clean`.

## Using it

Click the battery icon in the menu bar:

- See the current level and the next alert point (low battery on battery power, unplug reminder while charging).
- **Mute alerts for 10 minutes.**
- **Preview alert** shows any level without draining your battery.
- **Settings** changes the icon style, sound, spoken warnings and each alert level, and saves them to the config file.
- **Launch at login**, **Open config file**, **Reload config**.
- **Stop VoltKnock** pauses alerts but keeps the icon in the menu bar. Click it again and choose **Start VoltKnock** to resume. **Quit completely** removes the icon.

The full-screen alerts deliberately have no button. If you really need to work through one, hold **Option** and click to hide it for 5 minutes (30 for the unplug alert). Turn this off with `allowEmergencySnooze`.

## Configuration

Edit `~/Library/Application Support/VoltKnock/config.json` (created on first run), then choose **Reload config**. Set `VOLTKNOCK_CONFIG=/some/path.json` to use a different file.

```jsonc
{
  "menuBarIcon": "bolt",          // bolt (quiet, default) | battery (glyph + percentage)
  "pollSeconds": 15,              // safety-net check interval; power changes are detected instantly
  "soundEnabled": true,
  "speechEnabled": true,
  "allowEmergencySnooze": true,
  "levels": [                     // low battery alerts, used on battery power
    {
      "percent": 10,
      "style": "dialog",          // banner | bannerWithActions | dialog | fullscreen
      "title": "Plug in your charger",
      "message": "{remaining} Plug in now to avoid losing work.",
      "sound": "Sosumi",          // any macOS system sound name, or an absolute file path
      "speech": "Battery at {percent} percent. Please plug in your charger.",
      "repeatSeconds": 60,        // omit to alert only once
      "autoDismissSeconds": null, // banners only
      "enabled": true             // false keeps the level in the file but never fires it
    }
  ],
  "unplugLevels": [ /* same shape, used while the charger is connected: 80, 90, 95, 100 */ ]
}
```

Add, remove or reorder levels freely. `{percent}` and `{remaining}` ("About 40 minutes left.") can be used in `title`, `message` and `speech`.

## How it works

- `Battery.swift` reads the internal battery through IOKit and is notified instantly on power changes.
- `Planner.swift` is the pure decision logic (which level is current, is it time to alert again), one planner per direction (draining and charging). No UI, easy to test.
- `Presenter.swift` and `AlertViews.swift` draw the alert windows (SwiftUI in borderless panels that float over full-screen apps) and play sounds and speech.
- `StatusController.swift` is the menu bar icon and menu; `AppController.swift` wires everything together.

No network access, no analytics, no data leaves your Mac.

## Developing

```sh
scripts/test.sh     # runs the Planner tests
```

```sh
scripts/build-app.sh
build/VoltKnock.app/Contents/MacOS/VoltKnock --fake-percent 5      # pretend the battery is at 5%
build/VoltKnock.app/Contents/MacOS/VoltKnock --fake-percent 5 --fake-plugged
build/VoltKnock.app/Contents/MacOS/VoltKnock --preview 10          # show the 10% alert right after launch
```

## Ideas / roadmap

- Tests for the UI layer
- Optional charge limiting on Intel (SMC) and Apple silicon, behind an opt-in helper
- Notarized release builds and a Homebrew cask
- Per-level colors and a settings window
- Alert on unplugged / plugged in events
- Custom colors per level

## License

MIT, see [LICENSE](LICENSE).
