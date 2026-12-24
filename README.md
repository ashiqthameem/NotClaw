# NotClaw

A tiny pixel buddy that lives in your Mac's notch. He plays around while your music is on, gets to work when Claude Code does, and tells you when it's finished.

![NotClaw playing music, picking a speaker, working, asking for you, celebrating and charging](docs/features.png)

> **Unofficial fan project.** NotClaw is not made by, connected to or endorsed by Anthropic. Claude and the Clawd character belong to Anthropic.

## What it does

- **Music:** song, cover, progress bar and controls for whatever your Mac is playing. Hover over the notch to open it.
- **Something to look at:** with music on, he fishes, naps, hangs from the progress bar and dances a little. He never covers the buttons.
- **Claude Code:** he types on his laptop while Claude works, asks "Got a sec?" when Claude needs you, and shows a few words when something is finished. Tasks of 3 minutes or more get confetti.
- **Sound output:** click the wavy bars to switch between AirPods, your Mac and an Amazon Echo.
- **Keyboard light:** click him to go from off to low to 80%. The keyboard also pulses for big tasks.
- **Charging:** plug in and he charges your Mac with his eyes.

Right-click the open panel for settings, including opening at login.

## Install

You need a Mac with Apple silicon, macOS 15 or later, and Apple's command line tools (`xcode-select --install`). It has only been tested on macOS 27, on a MacBook with a notch.

```bash
git clone https://github.com/ashiqthameem/NotClaw.git
cd NotClaw
./install.sh
```

This builds the app on your Mac, puts it in `~/Applications`, and adds three hooks to your Claude Code settings (`~/.claude/settings.json`). Your settings are backed up first and your other hooks are kept. Claude Code sessions that are already open may need a restart.

Only want the music and keyboard parts? Use `./install.sh --no-hooks`.

To see everything it can do, run `./demo.sh`. It takes about 2 minutes 40 seconds and uses a made-up song and tasks.

## Uninstall

```bash
./uninstall.sh
```

This removes the hooks and moves the app to the Trash. If you turned on "Open at login", turn it off first.

## Good to know

- **It adds a little to each Claude Code message.** While the app is open, a short note asks Claude to end finished work with a few hidden words, which is what the notch shows. This uses a small amount of extra usage.
- **It stays on your Mac.** NotClaw has no network code. To name a task and notice when it stops, it reads that session's local Claude Code transcript.
- **It uses private Apple features** for music and the keyboard light, so a macOS update could break them.
- **Sound output only knows** AirPods, the Mac's own speakers, and Bluetooth devices with "Echo" or "Alexa" in their name. macOS asks for Bluetooth permission so it can connect them.

## How it's put together

Swift and SwiftUI, built by `build.sh` without Xcode.

- `Sources/`: the app
- `Helper/`: reads what's playing
- `Resources/sprites/`: his animation frames, mostly drawn by `Tools/draw_sprites.py`
- `Tools/hooks.py`: connects and disconnects Claude Code

## License

Copyright (C) 2026 ashiqthameem. The code is licensed under [AGPL-3.0](LICENSE).

The license does not cover the Clawd character, which belongs to Anthropic.
