<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Rim icon">
</p>

<h1 align="center">Rim: trackpad edge gestures for Mac</h1>

<p align="center">A free, open-source menu bar app that turns your MacBook trackpad into a volume slider, a brightness slider and a set of media controls.</p>

<p align="center">
  <a href="https://github.com/jsluvdog/rim/releases/latest/download/Rim.zip"><strong>Download</strong></a> ·
  <a href="https://jsluvdog.github.io/rim/">Website</a> ·
  <a href="https://github.com/jsluvdog/rim/releases">All versions</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/popup.png" width="340" alt="The Rim menu bar popup with sliders for brightness, volume, sensitivity and edge width">
</p>

Rim is a trackpad gesture app for macOS. Slide one finger along the right edge to change the volume or the left edge to change the brightness, with the native macOS HUD and a haptic click for every 3%. Slide along the bottom edge to scrub through a song or video, double-tap a corner to skip a track, or tap with three fingers to pause.

## Why Rim

- **It feels great.** Sliding feels like turning a real dial: a crisp Force Touch click for every 3%, at the strength you like. The pointer stays still, and palms and three-finger drags are ignored, so it responds when you mean it to.
- **Free and open source.** No price, trial, account or license key. The code is MIT licensed.
- **A three-finger tap that does what you choose.** Play or pause, next or previous track, mute, microphone mute, switch audio output, Night Shift, hide the front app, or lock the screen.
- **Haptics you control piece by piece.** Set the strength from 10% to 200%, then turn vibration on or off for each edge, each corner and the three-finger tap.
- **Real playback scrubbing.** Rim sets the position in the app that is playing, even in the background, instead of pressing arrow keys. Playback moves in proportion to your finger: half the edge is about half the video. Slide faster to go further, or slowly for finer steps.
- **More than volume and brightness.** Any edge can also control the keyboard backlight or Night Shift warmth, or switch your speakers or microphone.
- **Works without the Accessibility permission.** Grant it for the native HUD. Without it, slides still change the volume and brightness.
- **Private.** No analytics and no third-party packages. The only network connection is a daily check for a new version, which you can turn off.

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

You can change all of them in Preferences.

## Compared with other trackpad edge apps

| | Rim | [Slidr](https://slidr.xyz/) | [EdgeBar](https://edgebar.xyz/) | [MacFader](https://github.com/meticha/macfader-app) |
| --- | --- | --- | --- | --- |
| Price | **Free** | $4.99 | $9 (regular price $14) | Paid |
| Open source | **Yes (MIT)** | Not listed | Not listed | No |
| Volume and brightness slides | Yes | Yes | Yes | Yes |
| Three-finger tap | **Choose from 9 actions** | Middle click | Not listed | Not listed |
| Haptics | **10–200% strength, on or off per edge and corner** | Light, Medium or Strong | Adjustable strength | Yes |
| Scrub through media | **Sets the position directly** | Yes | Not listed | Presses seek keys |
| Night Shift warmth slide | **Yes** | Not listed | Not listed | Not listed |
| Keyboard backlight slide | Yes | Yes | Yes | Yes |
| Palm rejection | Yes | Yes | Yes | Yes |
| Accessibility permission | **Optional** | Required | Required | Asked for |
| External monitor brightness | No | Yes | Yes | Yes |
| Intel Macs | No | Not listed | Not listed | No |

Based on each app's own website or README on December 18, 2026. "Not listed" means we didn't find it there. Spotted a mistake? [Open an issue](https://github.com/jsluvdog/rim/issues).

## Install

You need macOS 14 or later and a Mac with Apple silicon.

1. Download [Rim.zip](https://github.com/jsluvdog/rim/releases/latest/download/Rim.zip) and double-click it to unzip.
2. Drag **Rim** to your Applications folder and open it.
3. macOS blocks the first launch, because Rim isn't notarized by Apple. Click **Done**, go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
4. Turn on **Rim** in **System Settings → Privacy & Security → Accessibility**, then quit Rim and open it again.

Rim uses the Accessibility permission for two things: pressing the system volume and brightness keys so the native HUD appears, and blocking the stray click that macOS can add to a three-finger tap. Without it, slides still work but don't show the HUD.

### Update

When a new version is out, a dot appears in Rim's menu bar icon and the menu shows a **Download** button. Quit Rim, then replace the app in your Applications folder. Your settings are kept.

## Questions

### How do I control Mac volume with the trackpad?

macOS has no built-in gesture for it. Install Rim, then slide one finger up or down the right edge of the trackpad. The left edge changes the brightness.

### Is there a free alternative to Slidr, EdgeBar or MacFader?

Yes. Rim is free and open source, and covers volume, brightness, keyboard backlight, media controls and corner taps. It doesn't change the brightness of external monitors.

### Can I play and pause with a three-finger tap on a Mac?

Yes, that's the default in Rim. Tap anywhere on the trackpad with three fingers. Three-finger drags and swipes are ignored.

### Will my palm change the volume by accident?

Rim measures the size of each touch and ignores palms. While you type, the side edges and the top corners are ignored too. You can also limit slides to the lower half or quarter of the side edges, or require holding <kbd>Fn</kbd> or <kbd>⌥</kbd>.

### Does it work with YouTube, Spotify and Apple Music?

Scrubbing works with apps and websites that report their position to Now Playing in macOS and allow seeking. Sound is muted while you scrub, so quiet videos don't crackle.

### Does Rim collect any data?

No. Rim has no analytics. Once a day it asks GitHub for the latest version number, without sending anything about you or your Mac beyond what any web request shows, such as your IP address. Turn this off in **Preferences → Updates**.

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
