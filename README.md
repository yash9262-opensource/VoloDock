<div align="center">
  <img src="assets/logo.png" width="128" height="128" alt="VoloDock App Icon" />
  <h1>VoloDock</h1>
  <p><strong>Zero-driver macOS menu bar per-app volume mixer &amp; Multi-Bluetooth Sync Listening</strong></p>

  <p>
    <img src="https://img.shields.io/badge/macOS-14.2%2B-0a84ff?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.2+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
    <img src="https://img.shields.io/badge/Apple_Silicon-arm64-111827?style=flat-square" alt="Apple Silicon" />
    <img src="https://img.shields.io/badge/License-MIT-30d158?style=flat-square" alt="MIT License" />
  </p>

  <p>
    <a href="https://github.com/yash9262-opensource/VoloDock/releases/latest"><strong>Download Latest Release</strong></a>
    &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a>
    &nbsp;·&nbsp;
    <a href="#build-from-source">Build from Source</a>
  </p>
</div>

---

## Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="assets/screenshot-splash.png" alt="VoloDock Opening Animation" />
      <br /><sub><b>Opening Animation</b> — Choreographed SwiftUI launch splash</sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/screenshot-mixer-dark.png" alt="VoloDock Per-App Mixer Dark Mode" />
      <br /><sub><b>Per-App Mixer (Dark)</b> — 0–200% boost, mute, solo &amp; routing</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="assets/screenshot-sync-dark.png" alt="VoloDock Multi-Bluetooth Sync Listening" />
      <br /><sub><b>Multi-Bluetooth Sync</b> — Shared output with trim &amp; offset</sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/screenshot-mixer-light.png" alt="VoloDock Per-App Mixer Light Mode" />
      <br /><sub><b>Light Mode</b> — Auto-ducking badge &amp; native glass UI</sub>
    </td>
  </tr>
</table>

## Features

- **Zero-Driver Per-App Volume Mixing (macOS 14.2+):** Uses Core Audio Process Taps (`CATapDescription` + `AudioHardwareCreateProcessTap`) with smooth gain ramping and a `tanh` soft-clipper for **0%–200% boost** without installing a virtual audio driver.
- **Mute, Solo & Per-App Output Routing:** Control every active audio app independently, isolate one app with Solo, or route apps to different output devices.
- **Auto-Ducking:** Automatically lowers background media apps when communication apps (Discord, Zoom, FaceTime, Teams, Slack) are speaking.
- **Multi-Bluetooth Sync Listening:** Creates a mirrored CoreAudio Aggregate Device with drift compensation, per-device **Trim** (`0–100%`), and relative **Offset** (`-40ms..+40ms`) to share audio across 2+ connected earbuds or speakers.
- **Dynamic Mac Model Speaker Detection:** Automatically detects your Mac's marketing model name (e.g. *MacBook Neo Speakers*, *MacBook Air Speakers*, *MacBook Pro Speakers*) for built-in speaker display.
- **VoloDock Opening Animation:** Choreographed native SwiftUI launch splash with animated **V** stroke draw, fader knob snap, live glowing waveform, glass shimmer, and replay button.
- **Control Center-Style Menu Bar UI:** Light/Dark glass popover, animated 3-bar EQ menu bar icon, live peak meters, magnetic 100% snap, double-click reset, scroll-wheel adjustment, and built-in Sound Check player.

## Requirements

- **macOS 14.2+** (Sonoma or newer)
- **Apple Silicon** (arm64)
- **System Audio Recording** permission (prompted by macOS when adjusting per-app volume for the first time)

## Download

Grab the latest packaged app bundle (`VoloDock-v1.0.0-macos-arm64.zip`) from the [Releases](https://github.com/yash9262-opensource/VoloDock/releases) page, unzip, and move `VoloDock.app` to `/Applications`.

## Build from Source

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/VoloDock.app
```

To inspect detected hardware model and audio output devices from the command line:

```bash
dist/VoloDock.app/Contents/MacOS/VoloDock --diagnostics
```

## License

MIT © 2026 [yash9262-opensource](https://github.com/yash9262-opensource)
