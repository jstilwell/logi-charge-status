# Development

## Build and run

Requires Xcode (the Makefile uses `xcrun swift`).

```sh
./bin/run.sh          # build it universal, as releases are, and launch it; --log also streams its log
make run              # build, bundle, sign, and launch build/logi-charge-status.app
make test             # unit tests
make log              # stream the app's log
make stop
make release          # a notarized DMG and a signed appcast (bin/build-release.sh)
./bin/render-icons.sh # design/icons/appicon.svg → Resources/AppIcon.icns and docs/images/icon.png (needs Chrome)
```

`build/logi-charge-status.app/Contents/MacOS/logi-charge-status --status` reads once and prints what
it found: the quickest check that the receiver and Bluetooth paths work.

## How it works

Logitech devices speak HID++ 2.0, a vendor protocol carried in HID reports on the receiver's vendor-defined interface (usage page
`0xFF00`). macOS reads none of it, which is why the system shows no battery for these devices.

- `HIDPP.swift`: building requests and reading replies, with no I/O, so the tests cover it with bytes
  captured from a real MX Master 4. A request is a 20-byte long report: `0x11`, the device's slot (1–6),
  a feature index, the function number with our software ID (`0x0B`), and parameters.
- `ReceiverChannel.swift`: one receiver, or one Bluetooth device, through IOKit (`IOHIDDeviceSetReport` out, an input report
  callback in), one request at a time with a two-second timeout. Opened non-exclusively, so Logi
  Options+ keeps working.
- `BatteryMonitor.swift`: watches with `IOHIDManager` for receivers (usage page `0xFF00`) and for
  Bluetooth devices (a `0xFF43` collection, answering at index `0xFF` rather than a slot; opening one
  needs Input Monitoring, which is requested once and retried on each refresh). For each slot it asks the root
  feature (index 0) where UnifiedBattery (`0x1004`) is, falling back to BatteryStatus (`0x1000`) for
  older devices, then DeviceName (`0x0005`) for the name and kind. The receiver answers an empty slot
  and a sleeping device with the same error, so a device read before stays, marked as not answering.
- `AppDelegate.swift`: the menu bar items (one, or one per device) and their shared menu. It refreshes
  every five minutes, on wake, when a receiver is plugged in, and when the menu opens.
- `MenuBarStyle.swift`: the Menu Bar settings, saved in user defaults, and what they mean for which
  items show and what each shows. Icons and percentages can't both be off.
- `MenuBarIcon.swift`: the SF Symbol for the device's kind, with a bolt over its corner while it's on
  power, drawn in a bitmap of its own so the gap cut around the bolt stays inside the icon.

No code comes from hidapitester or Solaar (both GPL). Tested with an MX Master 4 on a Logi Bolt
receiver and over Bluetooth; Unifying and Lightspeed receivers use the same interface and slots.

## Releases and updates

Updates go through [Sparkle](https://sparkle-project.org). The app reads the appcast attached to the
latest GitHub release (`SUFeedURL`, through `releases/latest/download/appcast.xml`) and installs an
update only if it's signed with the key whose public half is `SUPublicEDKey`. A build with an empty
`SUPublicEDKey` doesn't update itself and has no update menu item. To release:

1. Raise `CFBundleShortVersionString` in `Resources/Info.plist` and add a dated entry for it to
   `CHANGELOG.md` (its bullets become the release notes).
2. Commit and push, then run `./bin/build-release.sh --upload`.

The script builds a universal app signed with Developer ID and the hardened runtime, puts it in a
signed DMG, notarizes and staples it, signs the update and the appcast, and publishes both as a
GitHub release tagged at the commit it built (as a draft first, so the latest release never lacks
either file). It runs the tests first, refuses a version older than the latest release, and refuses
to build when `SUPublicEDKey` doesn't match the key in the keychain.

It needs, once: a Developer ID Application certificate for team `G65RD22S57`; notary credentials saved
with `xcrun notarytool store-credentials notarytool-profile` (shared with the other apps); the GitHub
CLI, signed in; a public repository; and the update signing key, in the login keychain under the
account `logi-charge-status`:

```sh
.build/artifacts/sparkle/Sparkle/bin/generate_keys --account logi-charge-status
```

It prints the public key for `SUPublicEDKey`. Back the private key up
(`generate_keys --account logi-charge-status -x <file>`): without it no update can ever be signed for
installed copies again.

Debug builds check only when asked, so a build from source isn't offered a release over itself.
