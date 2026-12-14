# Changelog

All notable changes to this project will be documented in this file.

## 0.2.2 - 12-14-2026

### Fixed

- With Lowest Battery Only, a device that's low and not charging always gets the menu bar, so a lower one that's already charging, or one a bit above low, can't hide it.
- The menu no longer redraws itself while open when nothing changed, which could close the Menu Bar submenu under the cursor.
- Once a device that couldn't be opened is gone, the menu stops saying so and stops offering Allow Input Monitoring.
- `--status` prints the same line for each device as the menu, without repeating its level, and says when a device couldn't be opened.

## 0.2.1 - 12-14-2026

### Fixed

- VoiceOver reads each menu bar item's device, charge, and state, instead of only its percentage or nothing at all.
- A device that's low and not charging shows its percentage in the menu bar even with percentages turned off, so low battery shows as more than a color.
- The About window closes with Escape or Command-W.
- The menu's last item reads Quit logi-charge-status.

## 0.2.0 - 12-14-2026

### Added

- Reads Logitech mice, keyboards, and trackpads connected over Bluetooth, not only those on a receiver; the menu shows "Bluetooth" where it shows a receiver's slot.
- Asks for Input Monitoring access when a Bluetooth device needs it, and offers Allow Input Monitoring in the menu until it's on.

## 0.1.1 - 12-14-2026

### Fixed

- About logi-charge-status always opens its window in front, instead of sometimes opening it behind other apps.

## 0.1.0 - 12-14-2026

### Added

- Shows the battery of a Logitech device on a Bolt, Unifying, or Lightspeed receiver in the menu bar, red when it's low.
- Puts a bolt on a device's icon while it's charging or plugged in.
- Lets you choose, from the Menu Bar submenu, whether to show icons, percentages, or both, and whether to show only the device with the lowest battery or every device side by side.
- Lists every paired device in the menu, with its charge, level, charging state, power source, and when it was last read.
- Keeps a sleeping device's last reading, marked as not answering, instead of dropping it.
- Starts with your Mac when you choose Launch at Login.
- Updates itself.
- Prints every device's battery from a terminal with `--status`.
- The About window links to the website and to contact@jesse.id.
