<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="logi-charge-status icon">
</p>

<h1 align="center">logi-charge-status</h1>

<p align="center">
  <strong>Your Logitech mouse's battery, in the menu bar.</strong><br>
  For devices on a Logi Bolt or Unifying receiver or on Bluetooth, where macOS shows no battery level.
</p>

<p align="center">
  <a href="https://github.com/jstilwell/logi-charge-status/releases/latest"><img src="https://img.shields.io/github/v/release/jstilwell/logi-charge-status?label=release&color=2FBF71" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Swift-native-F05138?logo=swift&logoColor=white" alt="Native Swift">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/jstilwell/logi-charge-status?color=blue" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://github.com/jstilwell/logi-charge-status/releases/latest"><strong>Download</strong></a> ·
  <a href="https://logi-charge-status.jesse.id">Website</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

## What it does

- **Battery in the menu bar**: the device's icon and percentage, red when it's low, and shown when
  it's low even with percentages turned off. The icon gets a bolt while the device is charging or
  plugged in. VoiceOver reads each item's device, charge, and state.
- **Any model**: mice, keyboards, and trackpads; every device paired to every receiver plugged in, and
  every Logitech device connected over Bluetooth.
- **Your choice of menu bar**: icons, percentages, or both; just the device with the lowest battery
  (one that's low and not charging comes first), or every device side by side. All under **Menu Bar**
  in its menu.
- **Details on click**: each device's charge, level, charging state, power source, and when it was
  last read. A device that's asleep keeps its last reading, marked as not answering.
- **Light**: reads every five minutes, on wake, and when you open the menu. No Logi Options+ needed,
  and it works alongside it.
- **From a terminal**: `logi-charge-status.app/Contents/MacOS/logi-charge-status --status` prints the
  same and quits.

## Install

Download the latest DMG from [Releases](https://github.com/jstilwell/logi-charge-status/releases/latest)
and drag the app to Applications. It updates itself. To start it with your Mac, choose **Launch at
Login** in its menu.

## Requirements

- macOS 14 or later, on Apple silicon or Intel.
- A Logitech device that reports its battery (most from the last decade do), on a Logi Bolt,
  Unifying, or Lightspeed receiver, or connected over Bluetooth.
- For Bluetooth devices, Input Monitoring access: the app asks the first time, and its menu offers
  **Allow Input Monitoring…** until it's on.

## Privacy

It talks only to your Logitech devices and, to check for updates, to GitHub. Input Monitoring is used
only to open a Bluetooth device's battery reports, never to read what you type. Nothing is collected
or sent.

## Building

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

---

Not affiliated with or endorsed by Logitech. Logitech, Logi, Bolt, and Unifying are Logitech's
trademarks.
