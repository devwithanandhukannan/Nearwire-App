# NearWire

Send files between your own devices over the local network, encrypted, with no
cloud service or account. This is the app; the protocol and engine are in
[Nearwire](https://github.com/devwithanandhukannan/Nearwire).

![NearWire](docs/media/thumbnail.png)

[Watch the video](docs/media/nearwire.mp4)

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

The first time, NearWire asks for your name, an icon and device type, where to
save files, and which alerts you want.

1. Open NearWire on both devices, on the same Wi-Fi.
2. **Pick files** with the red **+**, or drop them on the window. On Android,
   **Share → NearWire** also works. On computers, press and hold **+** (or
   right-click it) to pick a folder.
3. **Tap a device**, then **Send**. The first time two devices meet, both show
   a 6-digit number: choose **Same number** only if they match.
4. **Accept** on the other device. It slides down from the top of the screen.

The bar at the bottom always shows the next step. While a transfer runs you see
its speed, best speed and time left, you can pause (on the sending side) or
cancel, and you can send to another device at the same time.

- **Files:** search and filter what you received by type and date, make folders,
  move, rename, delete with Undo, send again. A red dot marks what you have not
  opened.
- **Activity:** what you sent and received, by day, with size, time and speed.
- **Settings:** name, icon, device type, save folder, sort by type, alerts,
  vibration, sound, Mbps or MB/s, paired devices.

Light and dark follow your system.

On Android, NearWire can stay reachable while you use other apps; it shows a
small notification while it does. On a Mac, closing the window keeps it running;
quit it with ⌘Q. On Windows and Linux, minimise it to keep it running.

If the devices don't find each other, press the code button at the top right:
scan or paste the other device's code, or type its address.

## How it works

![Split, send, protect, check](docs/media/protocol.png)

![Measured speed](docs/media/benchmarks.png)

All results and how they were measured:
[BENCHMARKS.md](https://github.com/devwithanandhukannan/Nearwire/blob/main/BENCHMARKS.md).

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
developer accounts can request. Connect with the code button instead.

## Build from source

Needs [Flutter](https://flutter.dev) 3.44 and [Rust](https://rustup.rs).

```sh
flutter build apk      # or macos, windows, linux
```

To test the app's engine against the command-line tool, set `NEARWIRE_CLI` to
the `nearwire` binary and run `flutter test`.

`swift tool/icons.swift` (on a Mac) redraws every app icon from
`assets/icon.svg`.

The Android release key has this SHA-256 fingerprint. Builds without the key use
your own debug key, and cannot update an app installed from Releases.

```
eaa55a396637da7e901cfac76c3b84c831d6b09f3c9040def027d1994bc52601
```

## Licence

[MIT](LICENSE). The Inter font, used outside Apple systems, is under the SIL Open Font
License; see `assets/fonts`.
