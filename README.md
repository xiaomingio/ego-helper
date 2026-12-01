# Ego Space Switcher

English | [简体中文](README.zh-CN.md)

Ego Space Switcher is a native macOS menu bar utility for the Ego Lite browser. It docks a lightweight floating sidebar to the left of your browser window, letting you view, switch, create, and close Spaces across Profiles at a glance.

**Currently supports macOS 14.0 or later.**

## Features

- **Space Management**: Switch Spaces with one click, create new Spaces under any Profile, close a single Space, or batch-close Spaces.
- **Display Modes**: Show the sidebar beside every browser window, or only when a browser window is active.
- **Customizable Layout**: Drag the edge or use the menu to resize width, switch height modes, adjust font size, collapse Profile groups, and reorder Profiles.
- **Auto-Reserve Space**: Optionally shift or resize the browser window when there isn't enough room on the left side of the screen.
- **Bilingual Interface**: Supports English and Simplified Chinese, switchable from the menu.

## Screenshots

View all Spaces grouped by Profile, switch with a single click, and click the add button to create a new Space under any Profile:

![Sidebar panel listing Profile groups and Spaces](assets/image-20261201-140913.png)

Adjust panel width and height to fit your workflow:

![Panel width and height customization](assets/image-20261201-140659.png)

## Installation

### Requirements

- macOS 14.0 or later
- Ego Lite browser installed and running (with the `ego-browser` CLI available)

### Steps

1. Download the DMG from [GitHub Releases](https://github.com/xiaomingio/ego-space-switcher/releases/latest) (`arm64` for Apple Silicon, `x86_64` for Intel).
2. Open the DMG and drag **Ego Space Switcher.app** into **Applications**.
3. Launch the app and grant Accessibility permission in **System Settings > Privacy & Security > Accessibility** when prompted.

> **First-launch note**: The app is signed with an Apple Development identity and is not notarized. If macOS blocks it on first launch, review and allow it in **System Settings > Privacy & Security**.

## Known Issues

1. Keyboard shortcuts for switching Spaces only sync the active highlight in some cases.
2. Switching Spaces across multiple Ego Browser windows may occasionally fail.

## Development

Built with SwiftUI, AppKit, and ApplicationServices with no external Swift package dependencies.

### Build & Run Locally

Requires Xcode or Swift Command Line Tools:

```bash
# Build and bundle into dist/
./scripts/build.sh
open "dist/Ego Space Switcher.app"

# Build only
swift build

# Run tests
swift test

# Package DMG into dist/
./scripts/package-dmg.sh

# Cross-compile an Intel DMG on Apple Silicon
EGO_SPACE_SWITCHER_ARCH=x86_64 ./scripts/package-dmg.sh
```

> **Signing**: Builds use ad hoc signing by default. For a stable signing identity, copy `.env.example` to `.env.local` and set `EGO_SPACE_SWITCHER_SIGN_IDENTITY` to your certificate name or fingerprint. An explicit environment variable takes precedence. Ad hoc builds may require Accessibility permission again after updates.

### Documentation

Detailed specifications and design docs (in Chinese) are located in `docs/`:

- [Documentation Index](docs/README.md)
- [Current Space Identification](docs/specs/current-space.md)
- [Space Switching Specification](docs/specs/space-switching.md)
- [Window Following Specification](docs/specs/window-following.md)
- [Panel Window Ordering & Layering](docs/specs/panel-window-order.md)
- [App Menu Specification](docs/specs/app-menu.md)

## License

This project is licensed under the [MIT License](LICENSE).
