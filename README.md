# Battery Alert

A macOS menu bar app that makes sure you notice when your battery runs low.
Written in Swift and SwiftUI, with no third-party dependencies.

<img src="docs/settings.png" width="460" alt="Battery Alert settings window">

## Features

- **Low battery alerts:** one alert for each new drop at or below the threshold (default 10%).
- **Critical alerts:** repeated at or below the critical level (default 5%, every 15 seconds) until you plug in or mute.
- **Hard to miss:** a notification with the estimated time left, plus an alarm sound. If the Mac is muted or quiet, the volume is raised during the alarm and then restored.
- **Early warning:** a window at 20% (adjustable) that stays on screen until you dismiss it or plug in. Shown once per discharge and can be turned off in Settings.
- **Sound control:** sound for all alerts, only for critical alerts, or none.
- **Insufficient charging alert:** warns when the battery keeps draining while plugged in.
- **Colored menu bar icon** with the battery percentage, sized like the system icon.
- **Power cable notifications:** a silent notification when you plug in or unplug the power cable.
- **Mute** for 15 minutes to 2 hours from the menu.
- **Launch at Login**, turned on at first launch. You can turn it off in Settings.
- **Update check:** once a day (can be turned off in Settings) or from the menu. Nothing is downloaded until you confirm. The download is checked against the SHA-256 published on GitHub, then the DMG opens for you to install. The app connects only to GitHub and sends no battery or settings data.
- **Restarts after a crash.** Use Quit in the menu to close it; Force Quit counts as a crash.

## Download

**[Download the latest version](https://github.com/hilmiesen/battery-alert/releases/latest/download/Battery-Alert-macOS-arm64.dmg)** (Apple Silicon only, macOS 14 or later; tested on macOS 15)

1. Open the DMG and drag **Battery Alert** to **Applications**. The DMG window also shows the steps below.
2. Open it. The app is not notarized by Apple, so macOS blocks it the first time. Close the warning; do not move the app to the Trash.
3. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. Only do this if you trust the source. You may need to repeat this after an update.
4. Allow notifications when asked.

Launch at Login is turned on at first launch. You can turn it off in Settings.
Macs managed by an organization may not allow the app to be opened.

To check the download, compare its SHA-256 with the one on the [release page](https://github.com/hilmiesen/battery-alert/releases/latest):

```bash
shasum -a 256 Battery-Alert-macOS-arm64.dmg
```

## Build from Source

You need an Apple Silicon Mac with macOS 14 or later and Xcode or the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/hilmiesen/battery-alert.git
cd battery-alert
./install.sh
```

This builds the app, copies it to `/Applications` and starts it. The first build can take several minutes.
The app is ad-hoc signed and built for Apple Silicon (arm64) only.

## Development

| Command | What it does |
|---|---|
| `./build.sh test` | Builds and runs the tests, without playing sounds |
| `SESLI_TEST=1 ./build.sh test` | Also tests the real audio hardware (plays sounds) |
| `./make_dmg.sh` | Packages the app in `build/` as a DMG (uses Finder) |
| `./install.sh` | Builds, increases the patch version and installs |
| `./install.sh ozellik --onayli` | Same, but increases the minor version |
| `./install.sh ana --onayli` | Same, but increases the major version |

Every build updates the version in `Info.plist`. Code comments are in Turkish.

## Uninstall

Turn off Launch at Login in Settings, choose Quit from the menu, then delete
`/Applications/Battery Alert.app`.

## License

[Apache License 2.0](LICENSE), Copyright © 2026 Hilmi Esen.
