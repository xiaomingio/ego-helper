#!/bin/bash
# 文件说明: 编译 Swift 并打包可在 Finder 打开的 macOS 应用。
# 目标架构和签名身份由环境变量指定，本地签名配置从 .env.local 读取。
# 对应文档: README.md
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${EGO_SPACE_SWITCHER_SIGN_IDENTITY+x}" && -f .env.local ]]; then
    source .env.local
fi
build_args=(-c release --arch "${EGO_SPACE_SWITCHER_ARCH:-$(uname -m)}")
swift build "${build_args[@]}"
bin_dir="$(swift build "${build_args[@]}" --show-bin-path)"
app="dist/Ego Space Switcher.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift scripts/icon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
install -m 755 "$bin_dir/EgoSpaceSwitcher" "$app/Contents/MacOS/EgoSpaceSwitcher"
cp scripts/Info.plist "$app/Contents/Info.plist"
codesign --force --sign "${EGO_SPACE_SWITCHER_SIGN_IDENTITY:--}" "$app"
codesign --verify --deep --strict "$app"
printf '%s\n' "$PWD/$app"
