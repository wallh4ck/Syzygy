# Syzygy

Open-source Dynamic Island for notched iPhones.

![RELEASE](https://img.shields.io/badge/RELEASE-0.1.0--debug-79c0ff?style=flat-square&labelColor=0d1117)
![PLATFORM](https://img.shields.io/badge/PLATFORM-iOS_15--16_rootless-79c0ff?style=flat-square&labelColor=0d1117)
![ARCH](https://img.shields.io/badge/ARCH-arm64_%2B_arm64e-79c0ff?style=flat-square&labelColor=0d1117)

**Status:** early development — internal MVP. It proves the overlay geometry; no live content yet.

## Why

Syzygy is an open answer to closed island tweaks: rendering artifacts, conflicts, and slow fixes should not be a black box. The tweak is isolated in SpringBoard, and the issue tracker is where bugs actually get closed.

## v0.1.0+debug

- Pill centered over the notch.
- Touch pass-through outside the pill.
- Breathing animation.
- Tap to expand a card with uptime; tap again to collapse.
- Long press for a heartbeat burst and light haptic feedback.
- Dashed safe-area debug outline.
- Live settings without a respring.

## Roadmap

- Now Playing through MediaRemote.
- System indicators: timer, battery, and hotspot.
- Pulse bridge: FPS and network activity in the island.
- Banner routing beneath the pill.
- Sileo release.

## Building

```sh
export THEOS_PACKAGE_SCHEME=rootless && make package
```

© 2026 ASTRO RnD · wallh4ck
