# NearWire

Send files between your own devices over the local network, encrypted, with no
cloud service or account. This is the app; the protocol and engine are in
[Nearwire](https://github.com/devwithanandhukannan/Nearwire).

**Early preview.** It has not had an independent security review.

## Download

Get the latest build from
[Releases](https://github.com/devwithanandhukannan/Nearwire-App/releases).

| System | File | First launch |
|---|---|---|
| Android | `Nearwire-android.apk` | Allow installing from your browser when asked |
| Mac, Intel and Apple Silicon, macOS 12+ | `Nearwire-macos-universal.dmg` | Open it once, then System Settings → Privacy & Security → **Open Anyway** |
| Windows x64 | `Nearwire-windows-x64.zip` | Unzip, run `nearwire.exe`; on the warning choose **More info → Run anyway**, and allow it on private networks |
| Linux x64 | `Nearwire-linux-x64.tar.gz` | Extract and run `./nearwire` |

The warnings appear because these builds are not signed with a paid
certificate.

## Use

1. Open NearWire on both devices, on the same Wi-Fi.
2. Choose files (or drop them on the window; on Android, **Share → NearWire**
   from any app also works).
3. **Tap who gets it**, then **Accept** on the other device.

The first time two devices meet, both show a 6-digit number. Confirm only if
they match. Hold (or right-click) a paired device to forget it.

If the devices don't find each other, press **Use a code**: scan or paste the
other device's code, or enter its address. Both still need to be able to reach
each other. Received files arrive in `Downloads/Nearwire` (the app's own folder
on iPhone).

Tap the picture in the top corner to change your name and avatar.

The background colour follows the time of day.

## iPhone and iPad

There is no download: build it yourself with a Mac, Xcode and your Apple ID.

```sh
git clone https://github.com/devwithanandhukannan/Nearwire-App.git
cd Nearwire-App
flutter pub get
open ios/Runner.xcworkspace   # choose your team under Signing & Capabilities
flutter run --release
```

Finding devices automatically on iOS needs an entitlement that only paid
developer accounts can request. Connect with **Use a code** instead.

## Build from source

Needs [Flutter](https://flutter.dev) 3.44 and [Rust](https://rustup.rs).

```sh
flutter build apk      # or macos, windows, linux
```

To test the app's engine against the command-line tool, set `NEARWIRE_CLI` to
the `nearwire` binary and run `flutter test`.

`swift tool/icons.swift` (on a Mac) redraws every app icon from
`assets/icon.svg`.

## Licence

[MIT](LICENSE). The Gabarito and Figtree fonts are under the SIL Open Font
License; see `assets/fonts`.
