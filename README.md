# Nearwire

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

1. Open Nearwire on both devices, on the same Wi-Fi.
2. On the sender, press **Pair** next to the other device. Confirm on both only
   if the 6-digit codes match. This is needed once.
3. Press **Send**, choose files, and accept on the other device.

If the devices don't find each other, use **Pair by address** with the address
shown on the receiver. Files arrive in `Downloads/Nearwire`.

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
developer accounts can request. Pair by address or with a ticket instead.

## Build from source

Needs [Flutter](https://flutter.dev) 3.44 and [Rust](https://rustup.rs).

```sh
flutter build apk      # or macos, windows, linux
```

To test the app's engine against the command-line tool, set `NEARWIRE_CLI` to
the `nearwire` binary and run `flutter test`.

## Licence

[MIT](LICENSE)
