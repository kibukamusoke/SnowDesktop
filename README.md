# SnowDesktop

[![Latest release](https://img.shields.io/github/v/release/kibukamusoke/SnowDesktop)](https://github.com/kibukamusoke/SnowDesktop/releases/latest)
[![CI](https://github.com/kibukamusoke/SnowDesktop/actions/workflows/ci.yml/badge.svg)](https://github.com/kibukamusoke/SnowDesktop/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A macOS menu bar app that animates the real weather at a location of your choice on your desktop: snow, rain, drizzle, fog, and thunderstorms with lightning.

## Install

**[Download the latest DMG](https://github.com/kibukamusoke/SnowDesktop/releases/latest)** (Apple Silicon and Intel, macOS 13 Ventura or later).

1. Open the DMG and drag SnowDesktop onto Applications.
2. Launch it. The build isn't notarized by Apple, so macOS blocks the first launch: go to **System Settings → Privacy & Security** and click **Open Anyway**, or run:

   ```bash
   xattr -dr com.apple.quarantine /Applications/SnowDesktop.app
   ```

3. Look for the weather icon in the menu bar.

If it's launched from anywhere other than Applications, it offers to move itself there. The first time it runs from Applications, it turns on **Launch at login**. You can switch that off in the menu, and it won't turn itself back on.

Each release also ships a `.sha256` file if you want to verify the download: `shasum -a 256 -c SnowDesktop-<version>.dmg.sha256`.

## Build from source

Requires Xcode 15+ or the Command Line Tools (`xcode-select --install`).

```bash
./build.sh && open build/SnowDesktop.app
cp -R build/SnowDesktop.app /Applications/     # install
```

To work on it in Xcode, run `open Package.swift` and press Run.

### Building the DMG

```bash
./build.sh dmg        # → build/SnowDesktop-<version>.dmg (Apple Silicon + Intel)
```

The version comes from `CFBundleShortVersionString` in `Resources/Info.plist`. The universal build needs full Xcode. With only the Command Line Tools, use `./build.sh` and copy the app to /Applications.

Releases are built by GitHub Actions: pushing a tag like `v1.2.3` builds the DMG and publishes it on the [Releases](https://github.com/kibukamusoke/SnowDesktop/releases) page. See [CONTRIBUTING.md](CONTRIBUTING.md#releasing-maintainers).

### Signing and notarizing

Without signing, the DMG is ad-hoc signed, which is why Gatekeeper blocks the first launch on other Macs. For a clean install anywhere, sign and notarize it (requires a paid Apple Developer account):

```bash
export DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"
xcrun notarytool store-credentials snowdesktop --apple-id you@example.com --team-id TEAMID
export NOTARY_PROFILE=snowdesktop
./build.sh dmg
```

The app icon comes from `Resources/AppIcon.png` (1024×1024). Replace it to rebrand, and the build turns it into `.icns`.

## Using it

1. Click the weather icon in the menu bar.
2. Search for a city, press Return, and pick a result.
3. The effect follows the live weather and refreshes every 15 minutes and on wake.
4. Use **Effect** to force a specific effect (handy for testing) and **Intensity** to scale density.

## How it works

| File | Role |
|---|---|
| `OverlayController.swift` | One borderless, transparent, click-through window per display at desktop-icon level (or `.statusBar` level when "Draw over app windows" is on). Rebuilds on display changes; pauses on sleep, lock, Low Power Mode, full occlusion, and when idle. |
| `WeatherScene.swift` | SpriteKit scene. Snow has 3 parallax depth layers with flutter. Rain has 2 layers plus bottom splashes and slants with the real wind. Fog is drifting soft banks. Thunderstorms add random lightning flashes. Changes in the weather crossfade. |
| `SnowPile.swift` | Snow that accumulates along the bottom of the screen: a height map with downwind bias, slumping at the angle of repose, and rolling drift tops. Melts fast in rain, slowly above 0 °C, and barely at all below freezing. |
| `Textures.swift` | Particle textures drawn in code, so there are no asset files. |
| `WeatherService.swift` | Open-Meteo forecast and geocoding APIs (free, no key). |
| `WeatherModel.swift` | Maps WMO weather codes to effects; intensity from precipitation; east–west wind component. |
| `Installer.swift` | First launch: offers to move itself to Applications, and turns on Launch at login once it's there. |
| `SingleInstance.swift` | Only one copy runs at a time: `LSMultipleInstancesProhibited` plus a file lock (released automatically on exit or crash). A second launch shows "already running" and quits. |
| `AppState.swift` | Settings (UserDefaults), refresh timer, launch at login (`SMAppService`). |
| `SnowDesktopApp.swift` | `MenuBarExtra` UI. |

### WMO code mapping

| Codes | Effect |
|---|---|
| 0–1 | Clear |
| 2–3 | Cloudy (no particles) |
| 45, 48 | Fog |
| 51–57 | Drizzle |
| 61–67, 80–82 | Rain |
| 71–77, 85–86 | Snow |
| 95–99 | Thunderstorm |

## Tuning

All look-and-feel numbers live at the top of each builder in `WeatherScene.swift`: `snowDepths` (size, fall speed, opacity, density, sway) and the `layers` table in `rain(...)`. Pile growth speed, max height, and slope are at the top of `SnowPile.swift` (`growthRate`, `maxHeight`, `maxSlope`). Frame rate is set in `OverlayWindow.make` (`preferredFramesPerSecond = 30`).

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for setup and guidelines, and the [changelog](CHANGELOG.md) for what's shipped.

## Credits

Weather data by [Open-Meteo](https://open-meteo.com).

## License

[MIT](LICENSE) © 2026 Trevor Suna
