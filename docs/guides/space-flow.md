# Space 读取、切换与同步流程

本文按当前实现说明完整链路。列表身份来自 Ego SDK，切换动作和界面线索来自 macOS 辅助功能，Helper 高亮保留最近一次点击目标或后台唯一识别结果。

## 总览：三条独立路径

```mermaid
flowchart TD
    SDK["Ego SDK：Profile 与 Space 列表"] --> Read["BrowserClient.read：生成列表快照"]
    Loop["启动即刷新；每轮结束后等待 2 秒"] --> Read
    Read --> Resolve["辅助功能：尝试识别当前 Space"]
    Resolve --> Apply["校验读取有效性后应用快照"]
    Apply --> Model["SpaceModel：列表与高亮"]
    Helper["用户点击 Helper 列表"] --> Highlight["立即按目标 ID 高亮；使旧读取失效"]
    Highlight --> Model
    Highlight --> Press["辅助功能：打开概览并按下目标卡片"]
    Press --> Read
    Native["用户在 Ego 概览点击具体 Space"] --> Match["鼠标监听：用缓存列表匹配点击目标"]
    Match --> Select["唯一匹配后同步目标高亮；使旧读取失效"]
    Select --> Model
```

原生卡片点击只同步 Helper 高亮，浏览器负责处理用户自己的点击。该监听不会再点击一次卡片，也不会立即发起 SDK 读取；后台周期刷新继续独立运行。Helper 发起的切换则会在操作结束后主动刷新。

## 列表怎样读取

```mermaid
flowchart TD
    Start["BrowserClient.read"] --> Run{"Ego 进程正在运行？"}
    Run -->|否| Stop["返回浏览器未运行；不启动 Ego"]
    Run -->|是| CLI["执行 ego-browser nodejs -e"]
    CLI --> Parallel["Promise.all：并行请求"]
    Parallel --> Profiles["ego.listProfiles：Profile ID、名称"]
    Parallel --> Spaces["ego.listTaskSpaces：Space ID、名称、profileId、最近标签标题"]
    Profiles --> JSON["输出 JSON；同时收集 stdout 与 stderr"]
    Spaces --> JSON
    JSON --> Decode["解码为 NativeSnapshot"]
    Decode --> Group["按 Space.profileId 关联 Profile.id；保留 Profile 内 Space 顺序"]
    Group --> Normalize["Space ID 转字符串；空名称显示 Space"]
    Normalize --> Avatar["按 Profile ID 补充本机头像"]
    Avatar --> Snapshot["返回 BrowserSnapshot；activeSpaceID 初始为空"]
```

Profile 和 Space 并行读取，归组时使用 ID。个人资料菜单用于识别当前界面，列表来源仍为 SDK。头像来源见[列表读取规则](../specs/profile-space-data.md)。

快照进入 `SpaceModel.apply` 后，Profile 按本机保存的顺序排列；每个 Profile 内 Space 的 SDK 顺序保持不变，供同名卡片的 Index 映射使用。读取失败保留已有列表并显示错误；CLI 在浏览器退出或达到八秒超时时终止。

## 两秒刷新到底刷什么

```mermaid
flowchart TD
    Launch["Helper 启动"] --> Reload["尝试 reload"]
    Reload --> Busy{"正在读取或执行切换、新建、关闭？"}
    Busy -->|是| Wait["本轮结束；等待 2 秒"]
    Busy -->|否| Running{"Ego 正在运行？"}
    Running -->|否| Offline["禁用操作、更新菜单栏状态、隐藏浮层"]
    Offline --> Wait
    Running -->|是| Revision["记录 selectionRevision；标记正在读取"]
    Revision --> Read["重读完整 Profile / Space 列表及头像"]
    Read --> Valid{"Ego 仍运行、没有忙碌、点击版本未变化？"}
    Valid -->|否| Discard["丢弃本轮旧结果；浏览器退出时处理离线"]
    Valid -->|是| AX["通过辅助功能识别当前 Space"]
    AX --> Apply["应用列表；唯一识别可修正高亮"]
    Apply --> Status["更新辅助功能权限、错误、Space 数量与菜单栏提示"]
    Status --> Wait
    Discard --> Wait
    Read -->|失败| Error["状态仍有效时显示读取错误；保留列表"]
    Error --> Wait
    Wait --> Reload
```

这里的“两秒”是 `await reload()` 返回后再等待两秒。若读取花了一秒，下一轮约在三秒后开始；它不是严格每两秒触发一次的定时器。手动刷新及 Helper 切换、新建、关闭完成也会尝试 `reload`，同样受正在读取和忙碌状态限制。

刷新会重新读取列表、尝试识别当前 Space，并更新权限和菜单栏状态。它不会打开概览或切换 Space。正在显示概览、缺少权限、界面线索不唯一时，本轮当前 Space 为未知，高亮保留最近选择；高亮目标从新列表删除时清除。

浮层的位置、尺寸和显示时机由另一条 **150 毫秒窗口跟随**负责，见[窗口跟随规则](../specs/window-following.md)。它与两秒列表刷新分开运行。前台应用激活通知和轮询共同维护[浮层窗口层级](../specs/panel-window-order.md)。

## 点击 Helper 后怎样切换浏览器

```mermaid
flowchart TD
    Click["点击 Helper 中的 Space"] --> Guard{"非忙碌且有列表快照？"}
    Guard -->|否| Ignore["忽略本次操作"]
    Guard -->|是| Select["busy = true；记录 switchingSpaceID；立即高亮并递增点击版本"]
    Select --> Draw["让出约 16 毫秒绘制忙碌状态"]
    Draw --> AX["核验辅助功能权限；激活 Ego 并抬起目标窗口"]
    AX --> Overview{"已经打开概览？"}
    Overview -->|否| Open["按一次原生打开空间按钮"]
    Overview -->|是| Find["按 Profile、名称、必要时 Index 匹配卡片"]
    Open --> Find
    Find --> Ready{"目标唯一且缩略图按钮可操作？"}
    Ready -->|未就绪| Retry["每 40 毫秒重试；查找最长 3 秒"]
    Retry --> Find
    Ready -->|是| Press["对缩略图执行 AXPress"]
    Press --> Exit["等待概览退出；每 40 毫秒检查，最长 2 秒"]
    Exit --> Finish["清除切换中 ID 与 busy；恢复列表操作"]
    AX -->|失败| Fail["保存操作错误；保留点击高亮"]
    Open -->|失败| Fail
    Retry -->|超时| Fail
    Press -->|失败| Fail
    Exit -->|超时| Fail
    Fail --> Finish
    Finish --> Reload["尝试 reload：重读列表和识别实际当前状态"]
```

概览退出代表操作流程结束，目标身份是否确认交给后台识别。唯一识别可修正高亮；未知、冲突或切换失败时保留点击高亮。切换动作不会通过 SDK 任务上下文接管用户 Space。完整边界见[Space 切换](../specs/space-switching.md)。

## 用户在 Browser 中点击怎样同步

```mermaid
flowchart TD
    Entry["第一步：点击右上角按钮进入概览"] --> NoChange["Helper 不更新高亮"]
    NoChange --> Down["第二步：在具体 Space 缩略图上按下鼠标左键"]
    Down --> Gate{"Helper 非忙碌、有缓存列表且辅助功能已授权？"}
    Gate -->|否| Keep["保持原高亮"]
    Gate -->|是| Hit["按事件坐标读取命中的辅助功能元素"]
    Hit --> Button{"属于 Ego 的可用 Space 缩略图按钮？"}
    Button -->|否| Keep
    Button -->|是| Map["用缓存 Profile / Space 列表匹配卡片"]
    Map --> Unique{"只有一个列表 ID 对应命中按钮？"}
    Unique -->|否| Keep
    Unique -->|是| Pending["暂存目标 ID、按钮范围、进程 ID"]
    Pending --> Drag{"按下后发生拖动？"}
    Drag -->|是| Cancel["清除待同步目标"]
    Drag -->|否| Up["收到鼠标松开事件"]
    Up --> Check{"松开仍在按钮范围、Ego 前台且 Helper 非忙碌？"}
    Check -->|否| Keep
    Check -->|是| Select["检查 ID 仍在缓存列表；同步高亮并递增点击版本"]
```

**第二步才产生目标信息。** 按下时就读取卡片，避免松开后概览已经消失。关闭、已有卡片菜单、概览入口以及拖动不作为已有 Space 选择。鼠标监听只观察事件，不拦截用户操作。

这条路径使用缓存 Profile 名称及 Space 列表匹配，不重新调用 SDK，也不读取个人资料菜单的勾选项。卡片先按 Profile 名称与 Space 名称对应；同 Profile 内同名时，整组数量、名称序列与 SDK 顺序核对通过后按 Index 区分。最终命中 ID 必须唯一；歧义时保留原高亮。

快捷键目前依靠后续周期刷新识别；尚未接入按键按下、候选高亮和修饰键释放的专门监听。

### 原生新建 Space 怎样同步

```mermaid
flowchart TD
    Down[按下原生新建卡片的加号或 Profile 下拉入口] --> Baseline[记录缓存中的 Space ID 集合，使旧读取失效]
    Baseline --> Request[请求刷新，周期刷新继续读取]
    Request --> Choice[直接新建或从下拉菜单选择 Profile]
    Choice --> Diff{新列表相对记录新增几个 ID}
    Diff -->|一个| Select[应用新列表并选中新增 ID，结束等待]
    Diff -->|零个| Wait{是否已超时或有新的明确操作}
    Wait -->|否| Request
    Wait -->|是| Stop[结束等待]
    Diff -->|多个| Stop
```

下拉入口只记录创建前的列表，实际新增 ID 由 SDK 提供。记录最长保留 30 秒；后续选择已有 Space、Helper 操作或浏览器停止时取消。具体规则见[当前 Space 识别](../specs/current-space.md)。

## 后台怎样识别当前 Space

```mermaid
flowchart TD
    Start["activeSpaceID：辅助功能读取当前界面"] --> Ready{"权限、浏览器窗口有效且概览未显示？"}
    Ready -->|否| Unknown["返回未知；保留高亮"]
    Ready -->|是| Profile["读取个人资料菜单唯一勾选名称"]
    Profile --> Scope["名称匹配到 Profile 时限定候选；否则使用全部 Profile"]
    Scope --> Evidence["分别评估五种线索：原生选中状态、Space 按钮名称、Profile 唯一 Space、全局唯一 Space、选中标签标题"]
    Evidence --> Conflict{"各来源给出的唯一 ID 有冲突？"}
    Conflict -->|是| Unknown
    Conflict -->|否| Unique{"存在唯一结果？"}
    Unique -->|否| Unknown
    Unique -->|是| Resolved["返回 Space ID；刷新时可更新高亮"]
```

个人资料菜单只缩小识别候选范围，不触发 Profile 切换，也不替代 SDK Profile 列表。五种线索按图中顺序确定优先级，低优先级线索仍参与冲突检查。标签标题要求当前 Profile 唯一，且选中标签唯一。详细匹配条件以[当前 Space 识别](../specs/current-space.md)为准。

## 点击与后台读取如何避免互相覆盖

```mermaid
sequenceDiagram
    participant R as 后台刷新
    participant M as SpaceModel
    participant U as 用户点击
    R->>M: 读取开始，记下版本 N
    R->>R: 异步读取 SDK 列表
    U->>M: 选择 Space B
    M->>M: 高亮 B；版本递增为 N+1
    R->>M: 读取返回，核对版本
    M-->>R: 版本不同
    R->>R: 丢弃旧结果，不覆盖 B
    Note over R,M: 下一轮无新增点击时正常应用新快照
    R->>M: 当前识别未知则保留 B；唯一结果则修正；B 被删除则清除
```

`activeSpaceID` 是本轮后台识别值；`highlightedSpaceID` 是 Helper 显示的高亮。两者允许不同。点击更新高亮和 `selectionRevision`；不会把点击目标写成已确认的当前 Space。

## 对照代码

| 责任 | 代码入口 |
| --- | --- |
| 启动刷新循环、读取有效性校验、切换和新建关闭 | [App.swift](../../Sources/EgoSpaceSwitcher/App.swift) |
| SDK 列表与 CLI 通信 | [BrowserClient.swift](../../Sources/EgoSpaceSwitcher/BrowserClient.swift) |
| 原生卡片匹配、切换、鼠标事件与当前界面线索 | [BrowserAccessibility.swift](../../Sources/EgoSpaceSwitcher/BrowserAccessibility.swift) |
| 当前 Space 的证据裁决 | [SpaceResolver.swift](../../Sources/EgoSpaceSwitcher/SpaceResolver.swift) |
| 缓存列表、点击版本与高亮应用 | [SpaceList.swift](../../Sources/EgoSpaceSwitcher/SpaceList.swift) |
| 150 毫秒窗口位置与前后顺序跟随 | [PanelController.swift](../../Sources/EgoSpaceSwitcher/PanelController.swift) |
