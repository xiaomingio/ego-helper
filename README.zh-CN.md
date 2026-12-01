# Ego Space Switcher

[English](README.md) | 简体中文

Ego Space Switcher 是专为 Ego Lite 浏览器设计的 macOS 原生菜单栏工具。它在浏览器窗口左侧停靠一个轻量浮动侧边栏，方便你集中查看、快速切换、新建或批量关闭各 Profile 下的 Space。

**目前支持 macOS 14.0 及以上版本。**

## 功能概览

- **空间管理**：支持单击切换 Space、在任意 Profile 下新建 Space、关闭单个 Space 或批量关闭 Space。
- **显示模式**：可选择始终显示在浏览器窗口左侧，或仅在浏览器窗口激活时显示。
- **界面定制**：支持拖拽边缘或通过菜单调节面板宽度、切换高度模式、调整字号、折叠与排序 Profile 分组。
- **自动留位（可选）**：屏幕左侧空间不足时，自动平移或缩小浏览器窗口以容纳面板。
- **双语界面**：支持简体中文与英文，可在菜单中随时切换。

## 界面预览

按 Profile 分组展示全部 Space，支持单击切换空间，点击添加按钮即可在任意 Profile 下新建 Space：

![按 Profile 分组展示 Space 的侧边浮层面板](assets/image-20261201-140913.png)

支持按需调节面板宽度与高度：

![面板宽度与高度调节效果](assets/image-20261201-140659.png)

## 安装使用

### 运行要求

- macOS 14.0 或更高版本
- 已安装并正在运行 Ego Lite 浏览器（且系统可用 `ego-browser` CLI）

### 安装步骤

1. 前往 [GitHub Releases](https://github.com/xiaomingio/ego-space-switcher/releases/latest) 下载对应处理器版本的 DMG（Apple Silicon 选 `arm64`，Intel 选 `x86_64`）。
2. 打开 DMG，将 **Ego Space Switcher.app** 拖入 **Applications（应用程序）**。
3. 启动应用，并按提示在「系统设置」>「隐私与安全性」>「辅助功能」中授予控制权限。

> **首次打开提示**：应用使用 Apple Development 身份签名且未经公证。若系统阻止打开，请在「系统设置」>「隐私与安全性」中确认并允许运行。

## 已知问题

1. 使用快捷键切换 Space 时，仅部分场景能同步更新侧边栏高亮。
2. Ego Browser 打开多个窗口时，跨窗口切换 Space 可能出错。

## 本地开发

基于 SwiftUI、AppKit 与 ApplicationServices 实现，无第三方 Swift Package 依赖。

### 编译与打包

需要安装 Xcode 或 Swift Command Line Tools：

```bash
# 编译并打包应用至 dist/ 目录
./scripts/build.sh
open "dist/Ego Space Switcher.app"

# 仅编译
swift build

# 运行测试
swift test

# 生成 DMG 至 dist/ 目录
./scripts/package-dmg.sh

# 在 Apple Silicon 上交叉编译 Intel DMG
EGO_SPACE_SWITCHER_ARCH=x86_64 ./scripts/package-dmg.sh
```

> **签名**：默认使用 ad hoc 签名。需要固定签名身份时，复制 `.env.example` 为 `.env.local`，将 `EGO_SPACE_SWITCHER_SIGN_IDENTITY` 设为证书名称或指纹；显式环境变量优先。ad hoc 构建更新后可能需要重新授予辅助功能权限。

### 详细文档

详细规格与设计说明保存在 `docs/` 目录：

- [文档入口](docs/README.md)
- [当前空间识别规范](docs/specs/current-space.md)
- [空间切换规范](docs/specs/space-switching.md)
- [窗口跟随规范](docs/specs/window-following.md)
- [面板窗口层级规范](docs/specs/panel-window-order.md)
- [应用菜单规范](docs/specs/app-menu.md)

## 开源协议

本项目基于 [MIT License](LICENSE) 授权许可开源。
