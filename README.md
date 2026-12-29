# DoItStill

A desktop focus app for Windows and Linux, combining task notes, focus sessions, and optional desktop integrations.

> **In development:** [v1.0.0 is available on GitHub Releases](https://github.com/VRLuis/DoItStill/releases/tag/v0.1.0) as an experimental personal beta, not a stable or supported release. Windows launch, clean-machine package installation and upgrade checks, and native integrations on the target systems remain unverified. The packages are unsigned; use them at your own risk and do not rely on the app for critical work.

## Project documentation

- [Product vision and Windows/Linux publishing](PRODUCT_VISION_AND_WINDOWS_LINUX_PUBLISHING.md)
- [Feature specifications](docs/features/README.md)
- [Implementation plan and progress checklist](IMPLEMENTATION_PLAN.md)

## Current status

Phase 0 product and platform decisions are recorded in the implementation plan and feature specifications. The generated Flutter desktop scaffold includes Windows and Linux runners, with the responsive app shell and feature boundaries in place. Flutter 3.50.3 / Dart 3.14.3 verified dependency resolution and the widget tests; the Linux debug bundle also built and launched after GTK 3 development files (`gtk3-devel`) were installed. GTK theme and cursor warnings appeared but did not prevent startup. Windows builds/launch and the broader Phase 1 toolchain checks remain unverified.

## Build and run tutorial

This section explains how to compile the source and create a release build for
the desktop platform you are using. The commands below assume you have cloned
the repository and opened a terminal in its root directory.

### 1. Install the build tools

- Install Flutter 3.47.0 or newer. It includes the Dart SDK (3.14.0 or newer is
  required). Add Flutter's `bin` directory to your `PATH`.
- On Windows, install Visual Studio with the **Desktop development with C++**
  workload. Windows builds must be made on Windows.
- On Linux, install the Flutter Linux desktop build tools and GTK 3 development
  files. On Fedora, the GTK development package is `gtk3-devel`. Linux builds
  must be made on Linux.

Check that Flutter can find the required tools, then enable the desktop target
for your operating system:

```sh
flutter doctor -v
```

```sh
# Linux
flutter config --enable-linux-desktop

# Windows (run on Windows)
flutter config --enable-windows-desktop
```

### 2. Fetch dependencies and check the source

Run these commands from the repository root. Dependency resolution downloads
the packages listed in `pubspec.yaml`; formatting, analysis, and tests provide
useful checks before building:

```sh
flutter pub get
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
```

### 3. Run the app in debug mode (optional)

```sh
# Linux
flutter run -d linux

# Windows (run on Windows)
flutter run -d windows
```

### 4. Compile a release build

Run the command for the current operating system:

```sh
# Linux
flutter build linux --release

# Windows (run on Windows)
flutter build windows --release
```

The Linux release bundle is written to
`build/linux/x64/release/bundle/`. The Windows executable and supporting files
are written to `build/windows/x64/runner/Release/`. These are build outputs;
use the packaging instructions below to create installable packages.

### 5. Create an installer or RPM

#### Windows installer

Build the Windows release on Windows, install Inno Setup 6, then run its
compiler from the repository root:

```powershell
iscc /DAppVersion=0.1.0 packaging\windows\doitstill.iss
```

The installer is written to `build\DoItStill-Setup-0.1.0.exe`. Pass the
release version with `/DAppVersion=...` and keep it aligned with the version in
`pubspec.yaml`. The installer includes the full Flutter release directory,
creates a Start Menu shortcut, and offers an optional desktop shortcut.

#### Fedora RPM

On Fedora x86_64, install the RPM build tools and create the Linux release
bundle first:

```sh
sudo dnf install rpm-build
flutter build linux --release
bash packaging/linux/build-rpm.sh
```

The script reads the app version and build number from `pubspec.yaml` and
writes the RPM to `build/rpm/`. Install the exact filename printed by the
script with `sudo dnf install ./build/rpm/<rpm-filename>`. To uninstall it,
run `sudo dnf remove doitstill`.

The v1.0.0 personal-beta packages are unsigned. Windows may display a
SmartScreen warning, and Fedora will not verify a package signature. Neither
package has yet been confirmed through a clean-machine
install/upgrade/uninstall test; user data should remain outside the application
installation directory.

See [`docs/architecture.md`](docs/architecture.md) for the feature boundaries
and adapter contracts, and
[`docs/features/11-packaging-and-publishing.md`](docs/features/11-packaging-and-publishing.md)
for the current packaging and publishing plan.

## License

This project is licensed under the GNU General Public License, version 3 or (at
your option) any later version. See [`LICENSE`](LICENSE) for the full license
text.
