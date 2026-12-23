<div align="center">

# 🎹 Ethio Keys · ኢትዮ ኪቦርድ

**A native macOS arranger keyboard: play piano on your computer keyboard, with Ethiopian rhythms, Yamaha styles, Multi Pads and chord following.**

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![No dependencies](https://img.shields.io/badge/dependencies-none-success)
![License: AGPL v3](https://img.shields.io/badge/license-AGPL--3.0-blue)

<img src="docs/screenshot-main.png" alt="Ethio Keys playing a style, with the mixer open and every part's meter lit" width="900">

</div>

Ethio Keys started because the Windows tools many of us grew up with (FreePiano, VST hosts, One Man Band) don't run on a Mac anymore. It's one small native app: no Wine, no plugins, no installers, and it builds from source in seconds.

## ✨ Features

### Play
- **Computer-keyboard piano:** two rows, `Z S X D C…` for the lower octave and `Q 2 W 3 E…` for the upper one, laid out like real black and white keys
- **Octave and transpose:** `←` `→` move the octave, `↓` `↑` transpose
- **Sustain:** `Space` toggles it on and off, or set it to hold; `Esc` releases stuck notes
- **Layers:** play two sounds at once, with a mix slider
- **Octave Double:** press `'` and every key also plays the same note an octave up (C4 → C4 + C5), or an octave down; press `'` again to turn it off
- **Pitch bend and modulation:** on-screen BEND and MOD wheels; hold left `⌥` to bend down and right `⌥` to bend up, with a smooth glide back; bend range from ±1 to ±12 semitones
- **Low latency:** a 128-frame audio buffer (about 3 ms), every quick tap is heard, and key presses never wait on a screen redraw
- **MIDI keyboards:** plug one in and it just works, including velocity, the sustain pedal, the pitch-bend wheel and the mod wheel
- **Kignit · ቅኝት:** lock the keys to Tizita, Bati, Ambassel or Anchihoye so every key plays in the mode

### Rhythm and arranger
- **Built-in Ethiopian rhythms**, such as Chikchika and Eskista, plus drum mode (`Tab`) with editable pads
- **Yamaha style import** (`.sty .prs .sst .bcs .pst`, SFF1 and SFF2): Intro, Main A–D, Fill-ins and Ending, using each style's own instruments, mix and reverb
- **Arranger controls:** Sync Start/Stop, Fill 1/2, Main A–D (`⇧1`–`⇧4`), Intro (`⇧Enter`), Ending, Tap tempo
- **Chord following:** play a chord with your left hand and the bass, chords and phrases follow it, using Yamaha's own NTR/NTT transposition rules from the style file
- **Multi Pads** (`.pad`): four pads on `F1`–`F4`, with looping pads and chord-matched pads; `F5` stops them all
- **Registration memory** (`.rgt`): eight buttons that recall a style, a pad bank and voices, matched against your library by name

### Sound and mix
- **SoundFont support** (`.sf2` / `.dls`): swap the Mac's built-in General MIDI bank for any SoundFont, for every part at once
- **Mixer:** Master, Keyboard, Style and Pads faders, a per-part strip for all 8 style parts (solo, mute, change instrument), and "Keys on top" for when the band drowns you out
- **Live activity meters:** every part's LED meter lights up as it plays, so you can see what's sounding
- **MIDI file player:** play any `.mid` and watch the keys light up

<img src="docs/screenshot-keys.png" alt="Ethio Keys with the mixer hidden: Multi Pad bar, registration buttons, bend and mod wheels, and the keyboard" width="900">

## 🚀 Build and run

You only need the Xcode Command Line Tools (`xcode-select --install`). No Xcode project, no packages.

```bash
git clone https://github.com/bereket-09/ethio-keys.git
cd ethio-keys
./build.sh
open "Ethio Keys.app"
```

`build.sh` compiles `Sources/*.swift` with `swiftc` into a self-contained `Ethio Keys.app` with an ad-hoc signature.

## 📂 Adding your own sounds

Click **Import** in the top bar (or press `⌘I`), or drag files onto the window:

| File | What it is |
|---|---|
| `.sty` `.prs` `.sst` `.bcs` `.pst` | Yamaha accompaniment styles |
| `.pad` | Yamaha Multi Pad banks |
| `.rgt` | Yamaha registration banks; they reference styles and pads by name, so import those too |
| `.sf2` `.dls` | SoundFonts, to replace the sound bank for everything |
| `.mid` `.midi` `.kar` | MIDI songs |

**File ▸ Import Folder…** brings in everything in a folder at once. Your library lives in `~/Library/Application Support/EthioKeys/`.

> Styles, pads, SoundFonts and songs belong to their authors and aren't included in this repo. Good free General MIDI SoundFonts include **GeneralUser GS** and **FluidR3_GM**.

## ⌨️ Shortcuts

| Key | Action |
|---|---|
| `Z S X D C…` / `Q 2 W 3 E…` | Lower / upper keys |
| `Enter` / `⇧Enter` | Start or stop / start with Intro |
| `Space` | Sustain |
| `Esc` | Release all notes |
| `'` | Octave Double on/off |
| `Tab` | Drum mode |
| `← →` / `↓ ↑` | Octave / transpose |
| `⇧1`–`⇧4` | Main A–D |
| `4` / `8` | Fill 1 / Fill 2 |
| `Delete` | Ending |
| `F1`–`F4` / `F5` | Multi Pads / stop pads |
| Left `⌥` / right `⌥` | Bend down / up |

## 🧱 How it's built

Pure Swift and SwiftUI on AVAudioEngine; there are no third-party dependencies.

| File | Role |
|---|---|
| `SoundEngine.swift` | Samplers, reverb, limiter and SoundFont loading |
| `YamahaStyle.swift` | SFF1/SFF2 parser (CASM, Ctab/Ctb2) and the style player |
| `Chords.swift` | Chord detection and Yamaha NTR/NTT transposition |
| `MultiPad.swift` | Multi Pad parser and player |
| `Registration.swift` | `.rgt` registration reader |
| `MidiFilePlayer.swift` | Standard MIDI File player |
| `SafeBytes.swift` | Bounds-safe reader, so damaged files can't crash the app |
| `PianoModel.swift` / `App.swift` | App state and UI |

## 🤝 Contributing

Issues and pull requests are welcome, especially more Ethiopian rhythms, Kignit refinements and better voice mapping.

## 📜 License

Ethio Keys is free software under the **[GNU Affero General Public License v3.0](LICENSE)**.

In short:
- You can use, study, change and share it.
- If you share a modified version, or run it for others over a network, you must release your changes under the same license, with the source code.

Copyright © 2026 the Ethio Keys contributors.
