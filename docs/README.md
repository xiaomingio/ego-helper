# Ego Space Switcher 文档

## 流程导读

[Space 读取、切换与同步流程](guides/space-flow.md)：流程图说明 SDK 列表、两秒刷新、Helper 切换、原生点击与新建、当前状态识别及异步结果保护。

## 功能规格

| 主题 | Spec |
| --- | --- |
| Profile / Space 数据、ID 与刷新 | [列表读取](specs/profile-space-data.md) |
| 当前 Space 的匹配优先级、降级和日志 | [当前 Space 识别](specs/current-space.md) |
| 点击切换、立即高亮和完成确认 | [Space 切换](specs/space-switching.md) |
| 单项与批量关闭前切换、保留项选择及清空前准备空白 Space | [Space 关闭](specs/space-closing.md) |
| Profile 分组、折叠、排序、新建和关闭 | [列表交互](specs/profile-space-list.md) |
| 宽度、高度、字体与顶部内容 | [浮层外观](specs/panel-appearance.md) |
| 显示时机、多窗口、跟随和自动留位 | [窗口跟随](specs/window-following.md) |
| Browser 上方显示及其他应用覆盖 | [浮层窗口层级](specs/panel-window-order.md) |
| 菜单所有入口和每项操作 | [应用菜单](specs/app-menu.md) |

[需求背景与取舍](decisions/2026-12-01-panel-and-space.md)记录用户提出这些规则的原因。各 Spec 的验收项描述目标行为；实际验证状态见该记录。
