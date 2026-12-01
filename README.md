# Ego Space Switcher

English | [简体中文](README.zh-CN.md)

Ego Space Switcher is a native macOS menu bar utility for the Ego Lite browser. It provides a lightweight floating sidebar docked to the left of browser windows, organizing Profile groups and Spaces for fast switching, creation, and batch management via native accessibility controls.

**Currently supports macOS only (macOS 14 or later).**

Download the DMG from [GitHub Releases](https://github.com/xiaomingio/ego-space-switcher/releases/latest). Choose the Apple Silicon (arm64) or Intel (x86_64) DMG for your Mac.

## Features

- **Space Management**: Create new Spaces, close a single Space, close all Spaces under a Profile, or close all Spaces across all Profiles (automatically prepares a blank replacement Space first).
- **Panel Display Modes**:
  - *Always show*: Displays an attached sidebar panel for each eligible browser window.
  - *Active-only*: Displays the panel only for the currently focused browser window.
  - *Unified state*: All panels display the complete Space list and share active selection highlights and settings. Only the active window's panel is elevated above other windows; background panels may be occluded by other Ego windows or applications.
- **Panel Customization**: Adjustable panel width via edge dragging or menu controls, two panel height modes, configurable font sizes, collapsible Profile sections, and persistent Profile ordering.
- **Optional Auto-Reserve Space**: Automatically shifts or resizes the browser window only when left screen margin is insufficient after a drag release.
- **State Synchronization**: Refreshes Space lists every 2 seconds. Clicking cards updates active highlights immediately; ambiguous native accessibility detection retains the last confirmed highlight (keyboard switches rely on periodic identification).
- **Bilingual Interface**: UI supports English and Simplified Chinese. First launch defaults to Chinese on systems set to `zh`, `zh-Hans`, or `zh-Hant`, and English otherwise. Manual language selection via the menu overrides system preferences and persists across launches. Browser Profile and Space names remain unchanged.

## Known Issues

1. Keyboard switching synchronizes the active Space only in some situations.
2. Switching Spaces across windows may fail when Ego Browser has multiple windows.

## Prerequisites

- macOS 14.0 or later
- Installed and running Ego Lite browser with the `ego-browser` CLI available
- macOS Accessibility permission granted in **System Settings > Privacy & Security > Accessibility**

## Quick Start

Download the DMG, open it, and drag **Ego Space Switcher.app** to **Applications**. Launch the app and grant Accessibility permission when prompted.

The app is signed with an Apple Development identity and is not notarized. macOS may block the downloaded app; review the warning in **System Settings > Privacy & Security** before choosing whether to open it.

To build locally, install the Swift toolchain (Xcode or Command Line Tools), then run:

```bash
./scripts/build.sh
open "dist/Ego Space Switcher.app"
```

> **Signing note**: The distributed app is not notarized. `scripts/build.sh` specifies a local Apple Development signing identity. When building on another machine, run `security find-identity -v -p codesigning` to locate an available identity and update `scripts/build.sh` accordingly.

## Local Development

The project is implemented using SwiftUI, AppKit, and ApplicationServices without external Swift package dependencies.

```bash
# Build the project
swift build

# Run tests
swift test

# Assemble application bundle into dist/
./scripts/build.sh

# Build a DMG in dist/
./scripts/package-dmg.sh

# Build an Intel DMG on Apple Silicon
EGO_SPACE_SWITCHER_ARCH=x86_64 ./scripts/package-dmg.sh
```

## Documentation

Detailed specifications and architectural designs are maintained in Chinese under `docs/`:

- [Documentation Index](docs/README.md)
- [Current Space Identification](docs/specs/current-space.md)
- [Space Switching Specification](docs/specs/space-switching.md)
- [Window Following Specification](docs/specs/window-following.md)
- [Panel Window Ordering & Layering](docs/specs/panel-window-order.md)
- [App Menu Specification](docs/specs/app-menu.md)

## License

This project is licensed under the [MIT License](LICENSE).
