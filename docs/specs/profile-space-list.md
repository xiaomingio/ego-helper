# Profile 与 Space 列表交互

## 分组与操作

每个 Profile 的头像 / 标题作为分组入口，其 Space 缩进列于组内。Profile 标题弱于当前 Space 的高亮，不把 Profile 和 Space 平铺成同一层级。空 Profile 归入可展开的空闲 Profile 分组。

点击 Profile 标题折叠或展开；拖动标题调整顺序，也可右键上移 / 下移。排序和各 Profile 的折叠状态在本机保存。折叠、展开、悬停、按钮按下均不能改变浮层宽度。

普通宽度悬停 Profile 标题时显示 `+` 新建入口，创建属于该 Profile ID 的 Space，使用尚未占用的 `Space N` 名称。创建结果返回 ID；刷新找到对象后立即高亮并尝试原生切换。新建成功但切换失败时保留新对象，提示自动切换失败，不反复创建。

Space 的关闭规则见[Space 关闭](space-closing.md)。普通宽度悬停 Space 行时显示 `×` 关闭按钮，右键列表项可关闭。Profile 右键菜单提供「关闭此 Profile 的所有 Space…」，按该 Profile ID 批量关闭。错误内容通过有限高度的错误入口展开，不能在窄浮层中换行撑出很长的空白。

列表项各自保留上下文菜单，列表外区域遵循[统一应用菜单](app-menu.md)。点击 Space 的状态遵循[切换 Spec](space-switching.md)。

## 验收

- [ ] Profile 与 Space 层级明确，空闲 Profile 可展开。
- [ ] 折叠不改变宽度，排序和折叠重启后保留。
- [ ] 普通宽度悬停显示 Profile 的 `+` 和 Space 的 `×`，对象各自的右键菜单保留。
- [ ] 新建使用正确 Profile ID，创建成功而切换失败时不丢失对象。
- [ ] 关闭按 Space ID 操作，忙碌期间避免重复操作。
- [ ] Profile 右键可确认并关闭其下全部 Space，不影响其他 Profile 的 Space。
- [ ] 错误入口高度受限，完整内容可查看和重试。
