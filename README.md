# VoloDock

Zero-driver macOS menu bar per-app volume mixer & Multi-Bluetooth Sync Listening app built natively in Swift and SwiftUI.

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
