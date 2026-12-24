<div align="center">
  <img src="https://capsule-render.vercel.app/api?type=soft&color=0:0d1117,100:0a2540&height=230&section=header&text=Syzygy&fontSize=86&fontColor=ffffff&animation=fadeIn&fontAlignY=40&desc=OPEN-SOURCE%20DYNAMIC%20ISLAND%20FOR%20NOTCHED%20iOS&descSize=19&descAlignY=63&descColor=79c0ff" alt="Syzygy — Open-source Dynamic Island for notched iOS" width="100%" />

  <p>
    <strong>Your notch, reborn as a living island.</strong><br />
    <sub>An open answer to closed island tweaks — built in the open, measured honestly.</sub>
  </p>

  <img src="https://img.shields.io/badge/BETA-0.3.0-0d1117?style=for-the-badge&labelColor=161b22&color=0a2540" alt="Version 0.3.0 Beta" />
  <img src="https://img.shields.io/badge/PLATFORM-ROOTLESS_iOS-0d1117?style=for-the-badge&logo=apple&logoColor=79c0ff&labelColor=161b22" alt="Rootless iOS" />
  <img src="https://img.shields.io/badge/ARCH-arm64%20%2B%20arm64e-0d1117?style=for-the-badge&labelColor=161b22&color=0a2540" alt="arm64 and arm64e" />

  <br /><br />

  <a href="#why-syzygy"><strong>Why Syzygy</strong></a>
  &nbsp;·&nbsp;
  <a href="#v030"><strong>Current status</strong></a>
  &nbsp;·&nbsp;
  <a href="#roadmap"><strong>Roadmap</strong></a>
  &nbsp;·&nbsp;
  <a href="#building-from-source"><strong>Build from source</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/wallh4ck/syzygy/issues"><strong>Issues</strong></a>
</div>

<br />

## Meet Syzygy

**Syzygy** is an open-source Dynamic Island for notched, rootless-jailbroken iPhones. A single pill lives over your notch and grows into a live card — powered by an overlay that stays **hosted in SpringBoard**, with zero injection into app processes.

> **Status: v0.3.0 Beta.** Media controls, gesture navigation, fixed physical-notch orientation, and polished transient charging/volume HUDs.

## Why Syzygy

Closed island ports ship with rendering artifacts, tweak conflicts, and fixes that take months. Syzygy is built in the open from day one:

- **Isolated rendering** — one overlay window in SpringBoard, touch pass-through everywhere outside the pill. No foreign view hierarchies, no artifact classes of bugs.
- **Public issue tracker** — bugs are closed in days, not "report it on Twitter".
- **Honest measurements** — power and performance claims ship with data from [Pulse](https://github.com/wallh4ck/Pulse), not vibes.

## v0.3.0

| Feature | Details |
| :--- | :--- |
| **Pinned-top island** | Black island fixed at 209pt wide, pinned to `y=0`, with 22pt rounding only on the bottom corners |
| **Physical-notch orientation** | The overlay does not rotate with SpringBoard and stays anchored to the physical notch in portrait and landscape |
| **Media-peek** | Automatically grows to 48pt while music plays: artist, title, remaining time, and a 2px progress hairline below the 30pt notch-occluded area |
| **Media player** | Tap the notch while playing for a 104pt player with artwork, track metadata, elapsed/duration, progress, and previous/play-pause/next MediaRemote controls |
| **Swipe gestures** | Swipe left for the next track and right for the previous track; transport buttons remain independent |
| **Double tap** | Toggle play/pause directly from media-peek or the expanded player |
| **Artwork shortcut** | Tap the artwork to open the application identified by the now-playing metadata |
| **Transport haptics** | Subtle light feedback for transport buttons, swipe navigation, and double-tap playback control |
| **Charging animation** | A centered green lightning bolt and battery percentage appear on power connection, then disappear after 2.5 seconds and restore the previous state |
| **Volume HUD** | Hardware volume buttons show a speaker icon, percentage, and animated progress bar; repeated presses extend the 1.5-second display |
| **No empty state** | Tapping the collapsed island without playback no longer opens an empty expanded card |
| **Touch pass-through** | Only the island and its controls receive touches; outside taps are not consumed, while swipes and scrolls pass through unchanged |
| **Playback-aware states** | Pause collapses media states after 4 seconds; manual dismissal suppresses automatic peek until a track or playback-state change |
| **Long press** | Heartbeat burst + light haptic feedback |
| **Live settings** | `com.astro.syzygy/ReloadPrefs` Darwin sync applies the Enabled switch without a respring |

## Roadmap

| Milestone | Scope |
| :--- | :--- |
| **v0.4.0** | Pulse bridge — live FPS, network and thermal readouts inside the island |
| **v0.5.0** | Banner routing beneath the pill, expand/collapse gestures polish |
| **v1.0.0** | Sileo release with native depiction and screenshots |

## Building from source

### Requirements

- [Theos](https://theos.dev/) with rootless package support and an iPhoneOS SDK
- LLVM / Clang toolchain for iOS arm64 / arm64e
- `ldid`, GNU Make, and Theos `dm.pl` packaging support

```sh
git clone https://github.com/wallh4ck/syzygy.git
cd syzygy
export THEOS="$HOME/theos"
make clean
THEOS_PACKAGE_SCHEME=rootless make package FINALPACKAGE=1
```

The package is written to:

```text
packages/com.astro.syzygy_0.3.0_iphoneos-arm64.deb
```

<details>
<summary><strong>Project structure</strong></summary>

<br />

```text
syzygy/
├── Makefile                    # Theos tweak and subprojects
├── control                     # Package metadata
├── Syzygy.plist                # SpringBoard-only substrate filter
├── Tweak.xm                    # Overlay, state machine, MediaRemote player, gestures
├── syzygyprefs/                # Settings preference bundle (fat arm64 + arm64e)
└── LICENSE                     # MIT
```

</details>

> **Compatibility:** rootless iOS (`/var/jb`), arm64 and arm64e. Requires a jailbreak environment with MobileSubstrate or ElleKit. Notched devices only.

## Built with

<p>
  <img src="https://img.shields.io/badge/Objective--C-438EFF?style=flat-square&logo=apple&logoColor=white" alt="Objective-C" />
  <img src="https://img.shields.io/badge/Logos-8b949e?style=flat-square" alt="Logos" />
  <img src="https://img.shields.io/badge/UIKit-2396F3?style=flat-square&logo=apple&logoColor=white" alt="UIKit" />
  <img src="https://img.shields.io/badge/QuartzCore-58a6ff?style=flat-square&logo=apple&logoColor=white" alt="QuartzCore" />
  <img src="https://img.shields.io/badge/Theos-0d1117?style=flat-square&logo=gnubash&logoColor=79c0ff" alt="Theos" />
</p>

Syzygy has no third-party runtime dependencies beyond the jailbreak environment.

<br />

<div align="center">
  <p>
    <strong>ASTRO RnD</strong><br />
    <sub>Designed by <a href="https://github.com/wallh4ck">wallh4ck</a> · Feedback & contact: <a href="https://t.me/aimskype">@aimskype</a></sub>
  </p>
  <a href="https://github.com/wallh4ck/syzygy/issues/new"><strong>Report an issue</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/wallh4ck/Pulse"><strong>Pulse — system metrics HUD</strong></a>
</div>

<img src="https://capsule-render.vercel.app/api?type=soft&color=0:0a2540,100:0d1117&height=80&section=footer" alt="" width="100%" />
