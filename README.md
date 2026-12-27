# Selkie

[![Website](https://img.shields.io/badge/Website-yorben.me-08090d?style=flat-square&logo=safari)](https://yorben.me/selkie/)
[![Homebrew](https://img.shields.io/badge/Homebrew-cask-FBB040?style=flat-square&logo=homebrew)](https://github.com/Yvsleyen00941/homebrew-tap)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](LICENSE)
[![Swift](https://img.shields.io/badge/Swift-5-orange?style=flat-square&logo=swift)](https://swift.org)
[![Platform](https://img.shields.io/badge/Platform-macOS%2026%2B-lightgrey?style=flat-square&logo=apple)](https://yorben.me/selkie/)

About Selkie in: [Deutsch](https://yorben.me/selkie/de/) · [Français](https://yorben.me/selkie/fr/) · [Español](https://yorben.me/selkie/es/) · [Português](https://yorben.me/selkie/pt/) · [Italiano](https://yorben.me/selkie/it/) · [Nederlands](https://yorben.me/selkie/nl/) · [Polski](https://yorben.me/selkie/pl/) · [Türkçe](https://yorben.me/selkie/tr/) · [Bahasa Indonesia](https://yorben.me/selkie/id/) · [Русский](https://yorben.me/selkie/ru/) · [日本語](https://yorben.me/selkie/ja/) · [한국어](https://yorben.me/selkie/ko/) · [简体中文](https://yorben.me/selkie/zh/)

**Selkie is a free, open-source Mac app that turns the edges of your trackpad into sliders.** Hold right ⌘ and
slide: volume is a tide on the right edge, brightness is the sun on the left. Let go, and it's your normal trackpad.

![Selkie in action: a finger slides the tide in and out on the right edge, then lowers and raises the sun on the left](docs/selkie.gif)

No Mac at hand? The same tide runs in your browser, but there everybody on earth has the same slider. This is how loud
the world is right now:

[![The world's volume, live](https://world-volume.yorben.workers.dev/badge.svg)](https://yorben.me/volume/)

This is version 0.1, the first public version.

## Install

- **Download:** get `Selkie-macOS-v0.1.0.zip` from [Releases](https://github.com/Yvsleyen00941/Selkie/releases/latest),
  unzip it and move Selkie to Applications.
- **Homebrew:** `brew install --cask Yvsleyen00941/tap/selkie`

Selkie needs macOS 26 or later, and a built-in trackpad or a Magic Trackpad. It isn't notarized, so macOS won't open it
the first time. Go to System Settings → Privacy & Security and click Open Anyway. Selkie lives in the menu bar and has
no Dock icon.

## What it does

- **Two edges, two sliders.** Hold right ⌘ and slide along an edge. A small bar at the foot of the screen shows the
  tide or the sun, and the trackpad ticks under your finger. Swap the edges if you like.
- **Four buttons along the top.** Tap for play/pause, next track, all your windows (Mission Control) or a screenshot.
  You can also pick previous, mute, copy, paste or undo.
- **It stays out of the way.** Only a touch that starts on an edge while you hold the key belongs to Selkie. Press
  another key and it's an ordinary shortcut, so ⌘C with the right ⌘ still works. The pointer holds still while you slide.
- **Another key?** Right ⌥, ⌃ or ⇧, left ⌃ or fn work too.
- **A welcome you do with your fingers.** The first time, Selkie shows your own trackpad, live, and waits for you to try.

| Volume | Brightness |
|---|---|
| ![A finger on the right edge, with the tide at 63 percent](docs/volume.webp) | ![A finger on the left edge, with the sun at 40 percent](docs/brightness.webp) |

| The first opening | Dark Mode |
|---|---|
| ![The welcome window: a trackpad above a calm sea, and the name Selkie](docs/welcome.webp) | ![The same trackpad at dusk](docs/dark.webp) |

## Permissions and privacy

- **None to start with.** Sliding and the standard buttons need no permission at all.
- **Copy, paste and undo are your choice.** They work inside other apps, so macOS asks first. On macOS 27.3 and later
  you allow only the apps you pick, never the whole Mac, and a small guide beside System Settings shows which button to
  press. On older versions macOS asks for Accessibility.
- Selkie never looks at what you type, has no tracking and never goes online. See [PRIVACY.md](PRIVACY.md).

## How it works

- **Fingers** come from macOS's own MultitouchSupport and **brightness** from DisplayServices. Apple doesn't document
  either, so both are looked up at run time: if one ever disappears, Selkie says so instead of crashing. It also means
  Selkie can't be in the Mac App Store, and a macOS update may break it for a while.
- **Volume** is CoreAudio's virtual main volume, the same one the volume keys move. Some outputs, like many HDMI
  monitors, don't have one.
- **The key** is read by asking "is that one key down?". There is no event tap.
- **The pointer** is held with `CGAssociateMouseAndMouseCursorPosition`, and a small, nearly invisible window of
  Selkie's own catches the click of a tap.
- **Copy, paste and undo** choose the item from the menu of the app in front, instead of faking a keystroke. That's why
  permission for single apps is enough.
- **What a finger means** is decided in one pure state machine, [`PadMachine.swift`](Selkie/Pad/PadMachine.swift),
  with unit tests.

The whole story, with the code: [Reading every finger on a Mac's trackpad, without asking for permission](https://yorben.me/articles/reading-fingers-mac-trackpad.html).
The two sliders are also a [Swift package](https://github.com/Yvsleyen00941/SelkieSliders), for your own SwiftUI app.

## Build it yourself

Needs Xcode 27.3 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
xcodebuild -project Selkie.xcodeproj -scheme Selkie -configuration Release -derivedDataPath build build
ditto build/Build/Products/Release/Selkie.app /Applications/Selkie.app
```

`scripts/release.sh` runs the tests and makes the zip for a release. Debug builds also take:

| Argument | Does |
|---|---|
| `-SelkieSelfTest YES` | Sends pretend fingers through the whole app and checks the real volume, brightness and windows, then puts everything back |
| `-SelkieShots <folder>` | Photographs every screen, then quits |
| `-SelkieShots <folder> -SelkieFilm YES` | Films the animation above |

## New to the trackpad, or to the Mac?

- [Every MacBook trackpad gesture, animated](https://yorben.me/trackpad/): 15 gestures that move, a drawn trackpad to practise on and a cheat sheet to save.
- [Windows shortcuts on a Mac](https://yorben.me/windows-to-mac/): press the one you know, and a Mac keyboard lights up with the right keys.

## Not yet

- Notarisation, so the first launch goes without a detour.
- Brightness of external displays that don't let macOS dim them.

Something off, or an idea? [Open an issue](https://github.com/Yvsleyen00941/Selkie/issues).

## More apps by Yorben

All free.

- **[Frostline](https://github.com/Yvsleyen00941/Frostline)**: Snow piles up on your windows and a little red plow clears it. Mac and Windows. [Website](https://yorben.me/frostline/)
- **[Veil](https://github.com/Yvsleyen00941/Veil)**: The whole screen freezes over, except the one or two apps you're working in. [Website](https://yorben.me/veil/)
- **[Hup](https://github.com/Yvsleyen00941/Hup)**: A study buddy who smashes your doomscroll tabs shut. Mac and Windows. [Website](https://yorben.me/hup/)
- **[Rime](https://github.com/Yvsleyen00941/Rime)**: PDF reader for Mac: only the page is left, the rest freezes over. [Website](https://yorben.me/rime/)
- **[Tape](https://github.com/Yvsleyen00941/Tape)**: Stock ticker in the empty corner beside the Dock. [Website](https://yorben.me/tape/)
- **[Needle](https://github.com/Yvsleyen00941/Needle)**: What's playing, in the empty corner beside the Dock. [Website](https://yorben.me/needle/)
- **[Cockpit](https://github.com/Yvsleyen00941/Cockpit)**: Your day on one screen, for Mac and Windows. [Website](https://yorben.me/cockpit/)

## License

[MIT](LICENSE). Made with the help of AI (Claude).
