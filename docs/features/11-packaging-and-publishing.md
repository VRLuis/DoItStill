# Packaging and Publishing

- **Status:** release preparation; does not by itself block local MVP development.
- **Goal:** Distribute installable versions for Windows and Linux with clear instructions and defined support.
- **Dependencies:** decisions about supported platforms, desktop dependencies, and data storage.

## Planned Scope

- Build and test release versions on the corresponding operating systems.
- Publish numbered versions, release notes, and separate downloads for Windows and Linux.
- Document supported operating systems, dependencies, and installation steps.
- Start with manual updates; in-app updates require a separate decision and implementation.

## Acceptance Criteria

- Each platform's artifact installs and runs on a clean machine within the defined support matrix.
- User data is stored outside the installation directory and survives a normal upgrade.
- Installation and uninstallation instructions match the published package.
- Each release identifies its version, changes, and supported platforms.
- The process does not present automatic updates as available if they are not implemented.

## Alternatives Listed in the Vision

- **Windows:** MSIX or an installer using Inno Setup/NSIS; consider code signing, cost, and renewal.
- **Linux:** Start with one or a few formats among AppImage, `.deb`, and Flatpak, depending on the audience and its requirements.

## Confirmed Decisions

- The personal beta targets Windows 11 and the latest stable Fedora KDE release available when beta builds are made; Linux core-app testing targets both X11 and Wayland, with desktop integrations best-effort until verified.
- Use an Inno Setup installer for Windows and an RPM package for Fedora Linux.
- Personal-beta packages will be unsigned; document any resulting platform trust warnings. Keep beta artifacts private and distribute them manually.
- Use semantic-version tags with beta prerelease labels. Updates are manual; in-app updating is out of scope.