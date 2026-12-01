#!/bin/bash
# 文件说明: 复用应用构建脚本，生成带 Applications 入口的压缩 DMG。
# 从应用包读取版本与架构，确保安装包名称对应实际产物。
# 对应文档: README.md
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
app="dist/Ego Space Switcher.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
arch=$(lipo -archs "$app/Contents/MacOS/EgoSpaceSwitcher" | tr ' ' '-')
image="dist/Ego-Space-Switcher-${version}-macOS-${arch}.dmg"
stage=$(mktemp -d "${TMPDIR:-/tmp}/ego-space-switcher-dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Ego Space Switcher.app"
ln -s /Applications "$stage/Applications"
hdiutil create -volname 'Ego Space Switcher' -srcfolder "$stage" -ov -format UDZO "$image"
hdiutil verify "$image"
shasum -a 256 "$image" > "$image.sha256"
printf '%s\n' "$PWD/$image"
