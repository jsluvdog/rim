<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Rim icon">
</p>

<h1 align="center">Rim</h1>

<p align="center">Turn the edges and corners of your Mac trackpad into controls.</p>

<p align="center">
  <a href="https://github.com/jsluvdog/rim/releases/latest/download/Rim.zip"><strong>Download</strong></a> ·
  <a href="https://jsluvdog.github.io/rim/">Website</a> ·
  <a href="https://github.com/jsluvdog/rim/releases">All versions</a>
</p>

<p align="center">
  <img src="docs/popup.png" width="340" alt="The Rim menu bar popup with sliders for brightness, volume, sensitivity and edge width">
</p>

Rim is a free, open-source menu bar app for macOS. Slide along an edge to change the brightness or volume, double-tap a corner to skip a track, or tap with three fingers to pause.

## Default gestures

| Gesture | Action |
| --- | --- |
| Slide on the left edge | Display brightness |
| Slide on the right edge | Volume |
| Slide on the bottom edge | Playback position |
| Double-tap the top-left corner | Previous track |
| Double-tap the top-right corner | Next track |
| Double-tap the bottom-left corner | Mute volume |
| Double-tap the bottom-right corner | Lock screen |
| Tap with three fingers | Play or pause |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>R</kbd> | Open Rim |

You can change all of them in Preferences. Other actions include keyboard backlight, Night Shift warmth, microphone mute, and switching audio devices.

## Features

- **Native HUD**: volume and brightness slides show the bars built into macOS.
- **Haptics**: a click for every 3% you slide. Set the strength, and choose which edges, corners and taps vibrate.
- **Palm rejection**: resting the heel of your hand on the trackpad doesn't trigger a slide.
- **Taps and drags kept apart**: a three-finger drag doesn't count as a three-finger tap.
- **Steady pointer**: the pointer stays where it is while you slide.
- **No dependencies and no tracking**: written in Swift, with no third-party packages and no analytics.

## Install

You need macOS 14 or later and a Mac with Apple silicon.

1. Download [Rim.zip](https://github.com/jsluvdog/rim/releases/latest/download/Rim.zip) and double-click it to unzip.
2. Drag **Rim** to your Applications folder and open it.
3. macOS blocks the first launch, because Rim isn't notarized by Apple. Click **Done**, go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
4. Turn on **Rim** in **System Settings → Privacy & Security → Accessibility**, then quit Rim and open it again.

Rim uses the Accessibility permission for two things: pressing the system volume and brightness keys so the native HUD appears, and blocking the stray click that macOS can add to a three-finger tap. Without it, slides still work but don't show the HUD.

### Update

Rim doesn't check for updates. To update, download the latest version and replace the app in your Applications folder. Your settings are kept.

## Build from source

You need Xcode or the Command Line Tools.

```bash
git clone https://github.com/jsluvdog/rim.git
cd rim
./scripts/bundle.sh
open Rim.app
```

Local builds are signed ad hoc, so macOS asks for the Accessibility permission again after each build. To avoid that, set `RIM_SIGN_IDENTITY` to the name of a code-signing certificate in your keychain.

Rim relies on private macOS frameworks for trackpad input, haptics and display brightness, so a macOS update can break it. If something stops working, please [open an issue](https://github.com/jsluvdog/rim/issues).

## License

[MIT](LICENSE)
