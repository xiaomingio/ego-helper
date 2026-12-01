# Profile 与 Space 列表读取

## 数据与身份

Profile 列表由 Ego 内置 SDK 的 `ego.listProfiles()` 获取。每项具有稳定的 Profile ID 和显示名称。Space 列表由 `ego.listTaskSpaces()` 获取，每项具有 Space ID、名称、所属 Profile ID，以及可选的 Profile 名称和最近标签标题。

应用以 ID 标识对象，以 Space 的 `profileId` 关联 Profile。重命名只改变显示名称；同名对象仍以不同 ID 保留。Space ID 在应用模型中统一转为字符串。空名称显示为 `Space`，不据此合并对象。

Profile 的头像从本机 Profile 头像文件读取，以 Profile ID 对应；名称与归属关系以 SDK 为准。个人资料菜单的勾选项只参与[当前 Space 识别](current-space.md)，不代替 SDK 的列表来源。

## 刷新

Ego Space Switcher 仅附着已经运行的 Ego Browser，不负责启动或重新启动浏览器。启动、手动刷新和操作完成后检查浏览器进程；仅运行时读取列表，每两秒刷新。浏览器未运行时跳过所有 CLI 调用、禁用列表操作并隐藏浮层；退出时终止在途 CLI 请求。用户手动重新打开浏览器后恢复刷新与窗口跟随。

读取和切换期间避免重复刷新互相覆盖。Profile 顺序以用户保存的顺序展示，新 Profile 追加到末尾；空闲 Profile 保留在独立分组中。

切换和关闭采用乐观更新：先高亮切换目标或移除关闭项，操作完成后由真实读取校准。旧读取不能覆盖操作中的展示；关闭后读取仍存在的 Space 重新显示。具体规则见[切换](space-switching.md)与[关闭](space-closing.md)。

Ego 内嵌 Node 的标准输出与标准错误一起收集。通信超时或响应无法解析时，保留已有列表并显示可查看、可重试的错误。读取列表失败与当前 Space 无法识别是两个独立结果。

目前 SDK 列表没有可靠的用户可见 active/current Space ID，也没有可据以确认当前 Profile 的标记。SDK 任务上下文不代表用户界面当前状态。

## 验收

- [ ] 浏览器未运行时启动 Helper、手动刷新或等待周期刷新均不会启动浏览器；退出浏览器后保持关闭，手动重开后恢复浮层。
- [ ] 同名 Profile / Space 按 ID 分开保留，按 Profile ID 归组。
- [ ] 重命名及新增能在刷新后反映，已保存的排序保持。
- [ ] 空 Profile、空 Space 名称、缺少最近标签均可展示。
- [ ] 手动刷新立即发起读取，周期刷新不覆盖正在切换的状态。
- [ ] 通信失败可查看错误和重试，匹配失败不被当成列表读取失败。
