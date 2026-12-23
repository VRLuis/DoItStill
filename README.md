# DoItStill

A desktop focus app for Windows and Linux, combining task notes, focus sessions, and optional desktop integrations.

## Project documentation

- [Product vision and Windows/Linux publishing](PRODUCT_VISION_AND_WINDOWS_LINUX_PUBLISHING.md)
- [Feature specifications](docs/features/README.md)
- [Implementation plan and progress checklist](IMPLEMENTATION_PLAN.md)

## Current status

Phase 0 product and platform decisions are recorded in the implementation plan and feature specifications. The generated Flutter desktop scaffold includes Windows and Linux runners, with the responsive app shell and feature boundaries in place. Flutter 3.50.3 / Dart 3.14.3 verified dependency resolution and the widget tests; the Linux debug bundle also built and launched after GTK 3 development files (`gtk3-devel`) were installed. GTK theme and cursor warnings appeared but did not prevent startup. Windows builds/launch and the broader Phase 1 toolchain checks remain unverified.

## Development setup

Install Flutter 3.47.0 or newer (with Dart 3.14.0 or newer) and add its `bin`
directory to your `PATH`. Enable the desktop target for the platform you are
using (`flutter config --enable-linux-desktop` on Linux or
`flutter config --enable-windows-desktop` on Windows). Linux builds require the
Flutter Linux desktop toolchain and GTK 3 development files; on Fedora, the GTK
package is `gtk3-devel`. From this directory, run:

```sh
flutter doctor -v
flutter pub get
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
```

Run the app on the current desktop or build a release with:

```sh
flutter run -d linux
flutter build linux --release
flutter run -d windows
flutter build windows --release
```

Windows targets can only be built on Windows. Linux builds require the Flutter
Linux desktop toolchain and GTK development dependencies. See
[`docs/architecture.md`](docs/architecture.md) for the Phase 1 feature
boundaries and adapter contracts.

## License

This project is licensed under the GNU General Public License, version 3 or (at
your option) any later version. See [`LICENSE`](LICENSE) for the full license
text.
