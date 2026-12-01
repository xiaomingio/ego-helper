# Ego Space Switcher

[English](README.md) | 简体中文

Ego Space Switcher 是专为 Ego Lite 浏览器设计的 macOS 原生菜单栏辅助工具。它在浏览器窗口左侧提供窄边浮动面板，集中展示 Profile 分组与 Space 列表，并通过 macOS 原生辅助功能实现快速切换、创建与批量关闭等空间管理功能。

**目前仅支持 macOS（macOS 14 或更高版本）。**

从 [GitHub Releases](https://github.com/xiaomingio/ego-space-switcher/releases/latest) 下载 DMG。请根据 Mac 的处理器选择 Apple Silicon（arm64）或 Intel（x86_64）版本。

## 功能概览

- **空间管理**：支持新建 Space、关闭指定 Space、批量关闭某一 Profile 下的全部 Space，或关闭全部 Space（关闭全部时会先创建一个空白 Space）。
- **面板呈现模式**：
  - *始终显示*：为每个符合条件的浏览器窗口左侧固定停靠一个独立面板。
  - *窗口激活时显示*：仅跟随当前获得焦点的浏览器窗口显示面板。
  - *共享状态与层级*：所有面板展示统一的完整 Space 列表并共享高亮状态与设置；仅当前活动窗口的面板保持在浏览器上方，后台面板可能被其他 Ego 窗口或应用程序遮挡。
- **面板定制**：支持拖拽边缘或通过菜单调节面板宽度、提供两种高度模式、支持字号缩放、Profile 分组折叠与排序记忆。
- **为浮层留出位置（可选）**：开启后，仅在窗口拖拽释放且屏幕左侧空间不足时，自动平移或缩小浏览器窗口以容纳面板。
- **状态同步**：每 2 秒定时轮询刷新 Space 列表；鼠标点击卡片即时同步高亮，辅助功能识别结果模糊时保留上一有效高亮状态（快捷键切换由周期识别同步）。
- **双语界面**：应用界面支持简体中文与英文。首次启动若系统首选语言为 `zh`、`zh-Hans` 或 `zh-Hant` 则默认使用中文，其余情况默认英文；在菜单手动切换后持久化保存并覆盖系统判定。浏览器中的 Profile 与 Space 名称保持原样展示。

## 已知问题

1. 使用快捷键切换时，仅部分场景能同步当前激活的 Space。
2. Ego Browser 打开多个窗口时，跨窗口切换 Space 可能出错。

## 运行要求

- macOS 14.0 或更高版本
- 已安装并正在运行的 Ego Lite 浏览器，以及系统可用的 `ego-browser` CLI
- 系统权限：需要在「系统设置」>「隐私与安全性」>「辅助功能」中为 Ego Space Switcher 授予控制权限

## 快速开始

下载并打开 DMG，将 **Ego Space Switcher.app** 拖入 **Applications**。启动应用，并按提示授予辅助功能权限。

应用使用 Apple Development 身份签名，尚未经过公证。macOS 可能阻止打开下载的应用；请在「系统设置」>「隐私与安全性」中查看提示后决定是否打开。

如需本地编译，请安装 Swift 工具链（Xcode 或 Command Line Tools），然后运行：

```bash
./scripts/build.sh
open "dist/Ego Space Switcher.app"
```

> **签名说明**：发布的应用尚未经过公证。`scripts/build.sh` 内使用了固定的本地 Apple Development 签名标识；换机编译前请执行 `security find-identity -v -p codesigning` 查询可用签名标识，并同步修改 `scripts/build.sh`。

## 本地开发

基于 SwiftUI、AppKit 与 ApplicationServices 实现，无第三方 Swift Package 依赖。

```bash
# 编译项目
swift build

# 运行测试
swift test

# 打包应用至 dist/ 目录
./scripts/build.sh

# 生成 DMG 至 dist/ 目录
./scripts/package-dmg.sh

# 在 Apple Silicon 上交叉编译 Intel DMG
EGO_SPACE_SWITCHER_ARCH=x86_64 ./scripts/package-dmg.sh
```

## 详细文档

详细规格与设计说明保存在 `docs/` 目录：

- [文档入口](docs/README.md)
- [当前空间识别规范](docs/specs/current-space.md)
- [空间切换规范](docs/specs/space-switching.md)
- [窗口跟随规范](docs/specs/window-following.md)
- [面板窗口层级规范](docs/specs/panel-window-order.md)
- [应用菜单规范](docs/specs/app-menu.md)

## 开源协议

本项目基于 [MIT License](LICENSE) 授权许可开源。
