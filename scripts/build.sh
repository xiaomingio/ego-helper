#!/bin/bash
# 文件说明: 编译 Swift 并打包可在 Finder 打开的 macOS 应用。
# 支持通过 EGO_SPACE_SWITCHER_ARCH 指定目标架构，沿用固定签名身份。
# 对应文档: README.md
set -euo pipefail
cd "$(dirname "$0")/.."
build_args=(-c release --arch "${EGO_SPACE_SWITCHER_ARCH:-$(uname -m)}")
swift build "${build_args[@]}"
bin_dir="$(swift build "${build_args[@]}" --show-bin-path)"
app="dist/Ego Space Switcher.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift scripts/icon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
install -m 755 "$bin_dir/EgoSpaceSwitcher" "$app/Contents/MacOS/EgoSpaceSwitcher"
cp scripts/Info.plist "$app/Contents/Info.plist"
codesign --force --sign F6D88C3B6FB31E6B3FFBCAB9E369E25F63707CD9 "$app"
codesign --verify --deep --strict "$app"
printf '%s\n' "$PWD/$app"
