# Ego Space Switcher

macOS 原生菜单栏应用，SwiftUI 列表与 AppKit 非激活浮窗。Swift Package 的唯一应用 target 是 `EgoSpaceSwitcher`。

- `Sources/EgoSpaceSwitcher/App.swift`：生命周期、刷新和用户操作。
- `Sources/EgoSpaceSwitcher/BrowserClient.swift`：Ego Lite 自带 Node 原生接口，通过 CLI 通信。
- `Sources/EgoSpaceSwitcher/BrowserAccessibility.swift`：原生辅助功能切换、当前 Space 识别与窗口留位。
- `Sources/EgoSpaceSwitcher/PanelController.swift`：窗口外侧浮层及屏幕坐标转换。
- `Sources/EgoSpaceSwitcher/SpaceList.swift`：共享模型、分组列表和按钮状态。

`swift build` 检查编译；`./scripts/build.sh` 生成 `dist/Ego Space Switcher.app`。签名身份通过 `EGO_SPACE_SWITCHER_SIGN_IDENTITY` 指定，也可保存在 Git 忽略的 `.env.local`，进程环境变量优先，默认 ad hoc 签名。签名失败时直接报错。

Ego CLI 的嵌入式 Node 将 console 输出写入 stderr，调用端需同时收集 stdout 和 stderr。SDK 任务上下文不等于用户可见的当前 Space，勿调用 claim/takeOver 接管用户空间来实现普通切换。

修改切换匹配时必须实测原生辅助功能按钮；名称和 Profile 均相同的 Space 拒绝模糊匹配。测试 Space 只删除本次创建并明确记录的 ID，禁止按 scope 批量删除用户空间。

## 浏览器登录偏好

用户要求登录网站时，在已授权范围内自动完成账号匹配、凭据填写、常规登录协议同意和页面人机验证，避免重复询问。需要用户提供验证码、身份确认、账号归属不明或工具规则明确要求即时确认时，说明具体阻塞及规则来源；已有确认覆盖的操作直接继续。
