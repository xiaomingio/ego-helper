// 文件说明: 通过 macOS 辅助功能定位 Ego 的空间卡片、观察用户点击和调整浏览器窗口。
// 空间列表由 BrowserClient 提供；仅在原生接口缺少切换能力时点击已核验的卡片。
import AppKit
import ApplicationServices
import OSLog

@MainActor
final class BrowserAccessibility {
    enum SpaceClick {
        case existing(String)
        case creation(existingIDs: Set<String>)
    }
    private var knownBrowserWindow: AXUIElement?
    private let matchingLogger = Logger(subsystem: "io.github.xiaomingio.ego-space-switcher", category: "SpaceMatching")
    private var lastMatchingDiagnostics: String?
    private let switchingLogger = Logger(subsystem: "io.github.xiaomingio.ego-space-switcher", category: "SpaceSwitching")
    private var mouseMonitor: Any?
    private var pendingClick: (action: SpaceClick, bounds: CGRect, pid: pid_t)?

    func startMonitoringSpaceClicks(snapshot: @escaping () -> BrowserSnapshot?,
                                    onClick: @escaping (SpaceClick) -> Void) {
        stopMonitoringSpaceClicks()
        // 全局 monitor 只观察其他应用的事件；AppKit 在主线程调用 handler。
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch event.type {
                case .leftMouseDown:
                    self.pendingClick = nil
                    guard let point = event.cgEvent?.location, let current = snapshot() else { return }
                    // 按下时读取卡片，避免松开后概览已经消失。
                    self.pendingClick = self.spaceClick(at: point, snapshot: current)
                    if let pending = self.pendingClick, case .creation = pending.action {
                        // 下拉菜单可能接管松开事件；按下入口时记录基线，只有新增 ID 才会选中。
                        onClick(pending.action)
                        self.pendingClick = nil
                    }
                case .leftMouseUp:
                    let pending = self.pendingClick
                    self.pendingClick = nil
                    guard let pending, let point = event.cgEvent?.location,
                          pending.bounds.contains(point),
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pending.pid else { return }
                    if case .existing(let id) = pending.action {
                        self.switchingLogger.info("用户点击原生卡片 spaceID=\(id, privacy: .public)，同步高亮")
                    }
                    onClick(pending.action)
                default:
                    self.pendingClick = nil
                }
            }
        }
    }

    func stopMonitoringSpaceClicks() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        pendingClick = nil
    }

    private func spaceClick(at point: CGPoint, snapshot: BrowserSnapshot) -> (action: SpaceClick, bounds: CGRect, pid: pid_t)? {
        guard AXIsProcessTrusted(), let app = runningBrowser() else { return nil }
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
              let hit else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(hit, &pid) == .success, pid == app.processIdentifier else { return nil }
        var element: AXUIElement? = hit
        var button: AXUIElement?
        var window: AXUIElement?
        for _ in 0..<30 {
            guard let current = element else { break }
            if role(current) == kAXButtonRole, button == nil {
                guard attribute(current, kAXEnabledAttribute) as? Bool != false else { return nil }
                button = current
            }
            // 新建卡片包含加号和 Profile 下拉入口；菜单选择期间保留创建前的 ID 集合。
            if (attribute(current, "AXDOMClassList") as? [String] ?? []).contains("PlaceIslandButton"),
               let bounds = frame(button ?? current), bounds.contains(point) {
                let ids = Set(snapshot.profiles.flatMap(\.spaces).map(\.id))
                return (.creation(existingIDs: ids), bounds, pid)
            }
            if role(current) == kAXWindowRole { window = current; break }
            guard let parent = attribute(current, kAXParentAttribute),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            element = unsafeBitCast(parent, to: AXUIElement.self)
        }
        // 关闭、菜单等已有卡片按钮不属于 Space 切换点击。
        guard let thumbnail = button,
              (attribute(thumbnail, "AXDOMClassList") as? [String] ?? []).contains("IslandThumbnailButton"),
              let window, let bounds = frame(thumbnail), bounds.contains(point) else { return nil }
        let elements = descendants(window)
        let ids = snapshot.profiles.flatMap { profile in
            profile.spaces.compactMap { space -> String? in
                let matches = cards(space: space, profile: profile, in: elements)
                guard matches.count == 1,
                      descendants(matches[0]).contains(where: { CFEqual($0, thumbnail) }) else { return nil }
                return space.id
            }
        }
        guard ids.count == 1 else {
            switchingLogger.info("用户点击原生卡片无法唯一对应列表，候选数=\(ids.count)，保持高亮")
            return nil
        }
        return (.existing(ids[0]), bounds, pid)
    }

    private func logMatching(_ diagnostics: String) {
        guard diagnostics != lastMatchingDiagnostics else { return }
        lastMatchingDiagnostics = diagnostics
        matchingLogger.info("\(diagnostics, privacy: .public)")
    }
    static func requestPermission() -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    func activeSpaceID(snapshot: BrowserSnapshot) -> String? {
        guard AXIsProcessTrusted(), let app = runningBrowser() else {
            logMatching("当前 Space: 辅助功能未授权或浏览器未运行，保持现有高亮")
            return nil
        }
        guard let window = windows(app).first, !overviewVisible(in: app) else {
            logMatching("当前 Space: 无浏览器窗口或正在显示空间概览，保持现有高亮")
            return nil
        }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        let elements = descendants(window)
        let selectedIDs = snapshot.profiles.flatMap { profile in
            profile.spaces.compactMap { space -> String? in
                let matches = cards(space: space, profile: profile, in: app)
                return matches.count == 1 && attribute(matches[0], kAXSelectedAttribute) as? Bool == true ? space.id : nil
            }
        }
        let tabs = elements.filter {
            role($0) == kAXRadioButtonRole && attribute($0, kAXSelectedAttribute) as? Bool == true
        }
        let spaceButton = elements.first {
            role($0) == kAXButtonRole &&
                (text($0).hasPrefix("打开空间") || text($0).lowercased().hasPrefix("open space"))
        }
        let buttonValue = spaceButton.flatMap { attribute($0, kAXValueAttribute) as? String }
        let resolution = SpaceResolver.resolve(snapshot, evidence: SpaceEvidence(
            selectedSpaceIDs: selectedIDs,
            spaceButtonName: buttonValue,
            profileName: selectedProfileName(root),
            selectedTabTitle: tabs.count == 1 ? text(tabs[0]) : nil
        ))
        logMatching(resolution.diagnostics)
        return resolution.spaceID
    }

    func activate(_ space: BrowserSpace, snapshot: BrowserSnapshot) async throws {
        let profileID = snapshot.profiles.first { $0.spaces.contains { $0.id == space.id } }?.id ?? "unknown"
        switchingLogger.info("开始切换 spaceID=\(space.id, privacy: .public) profileID=\(profileID, privacy: .public)")
        do {
            try await performActivation(space, snapshot: snapshot)
            switchingLogger.info("切换操作已完成 spaceID=\(space.id, privacy: .public)，实际身份由后台同步")
        } catch {
            switchingLogger.error("切换失败 spaceID=\(space.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    private func performActivation(_ space: BrowserSpace, snapshot: BrowserSnapshot) async throws {
        guard AXIsProcessTrusted() else {
            throw BrowserError.unavailable("请在系统设置 → 隐私与安全性 → 辅助功能中允许 Ego Space Switcher。")
        }
        guard let app = runningBrowser(),
              let profile = snapshot.profiles.first(where: { $0.spaces.contains(where: { $0.id == space.id }) }) else {
            throw BrowserError.unavailable("未找到这个 Space，请刷新后重试。")
        }
        app.activate()
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(root, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        guard let window = windows(app).first else {
            throw BrowserError.unavailable("Ego 没有可用窗口，请先打开浏览器窗口。")
        }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        // 概览出现与卡片可操作是两个阶段；只打开一次，再等待目标完整加载。
        let alreadyInOverview = overviewVisible(in: app)
        switchingLogger.info("切换前页面检查 overviewVisible=\(alreadyInOverview)")
        if alreadyInOverview {
            switchingLogger.info("已在空间概览，直接查找目标卡片")
        } else {
            let opener = descendants(window).first { element in
                let label = text(element)
                return role(element) == kAXButtonRole &&
                    (label.hasPrefix("打开空间") || label.lowercased().hasPrefix("open spaces") || label.lowercased().hasPrefix("open space"))
            }
            guard let opener else {
                throw BrowserError.unavailable("找不到 Ego 的“打开空间”按钮，请更新 Ego 后重试。")
            }
            let result = AXUIElementPerformAction(opener, kAXPressAction as CFString)
            switchingLogger.info("打开概览 AXPress=\(result.rawValue)")
            guard result == .success else {
                throw BrowserError.unavailable("无法打开空间概览。")
            }
        }
        let deadline = Date().addingTimeInterval(3)
        var matches: [AXUIElement] = []
        var lastCount: Int?
        var readyThumbnail: AXUIElement?
        repeat {
            matches = cards(space: space, profile: profile, in: app)
            if lastCount != matches.count {
                lastCount = matches.count
                switchingLogger.info("目标卡片候选数=\(matches.count) spaceID=\(space.id, privacy: .public)")
            }
            if overviewVisible(in: app), matches.count == 1,
               let thumbnail = descendants(matches[0]).first(where: {
                   role($0) == kAXButtonRole &&
                   (attribute($0, "AXDOMClassList") as? [String] ?? []).contains("IslandThumbnailButton") &&
                   attribute($0, kAXEnabledAttribute) as? Bool != false &&
                   actionNames($0).contains(kAXPressAction)
               }) {
                readyThumbnail = thumbnail
                break
            }
            try await Task.sleep(for: .milliseconds(40))
        } while Date() < deadline
        guard matches.count == 1 else {
            throw BrowserError.unavailable(matches.isEmpty
                ? "空间卡片与列表未能对应，请刷新后重试。"
                : "无法确认目标卡片的位置，请刷新后重试。")
        }
        guard let thumbnail = readyThumbnail else {
            throw BrowserError.unavailable("无法切换到这个 Space，请将 Ego 窗口移到前台后重试。")
        }
        switchingLogger.info("目标按钮已可操作，立即执行 AXPress")
        let pressResult = AXUIElementPerformAction(thumbnail, kAXPressAction as CFString)
        switchingLogger.info("缩略图 AXPress=\(pressResult.rawValue)")
        guard pressResult == .success else {
            throw BrowserError.unavailable("Space 按钮未接受切换操作，请重试。")
        }
        // 概览退出即结束阻塞操作，实际身份交给周期同步，不能用身份未知锁住列表。
        let completionDeadline = Date().addingTimeInterval(2)
        while overviewVisible(in: app), Date() < completionDeadline {
            try await Task.sleep(for: .milliseconds(40))
        }
        guard !overviewVisible(in: app) else {
            throw BrowserError.unavailable("Space 切换未完成，请重试。")
        }
        switchingLogger.info("空间概览已退出，恢复列表操作；身份未知时保留点击高亮")
    }

    func reserveSidebar(width: CGFloat, window: AXUIElement) throws {
        guard AXIsProcessTrusted(),
              let bounds = frame(window),
              let main = NSScreen.screens.first else {
            throw BrowserError.unavailable("请允许辅助功能后再为侧栏留出位置。")
        }
        guard attribute(window, "AXFullScreen") as? Bool != true,
              attribute(window, kAXMinimizedAttribute) as? Bool != true else { return }
        let desktopHeight = main.frame.maxY
        guard let screen = NSScreen.screens.max(by: { first, second in
            func overlap(_ screen: NSScreen) -> CGFloat {
                let area = CGRect(x: screen.frame.minX, y: desktopHeight - screen.frame.maxY,
                                  width: screen.frame.width, height: screen.frame.height).intersection(bounds)
                return area.isNull ? 0 : area.width * area.height
            }
            return overlap(first) < overlap(second)
        }) else { return }
        guard let reserved = Self.frameReservingSidebar(bounds, visibleFrame: screen.visibleFrame, width: width) else { return }
        var point = reserved.origin
        var size = reserved.size
        guard let sizeValue = AXValueCreate(.cgSize, &size),
              let pointValue = AXValueCreate(.cgPoint, &point),
              AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue) == .success,
              AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, pointValue) == .success else {
            throw BrowserError.unavailable("无法调整 Ego 窗口，请手动为侧栏留出位置。")
        }
    }

    static func frameReservingSidebar(_ bounds: CGRect, visibleFrame: CGRect, width: CGFloat) -> CGRect? {
        guard bounds.minX - visibleFrame.minX < width else { return nil }
        let availableWidth = visibleFrame.width - width
        guard availableWidth >= 700 else { return nil }
        let adjustedWidth = min(bounds.width, availableWidth)
        let left = min(max(bounds.minX, visibleFrame.minX + width), visibleFrame.maxX - adjustedWidth)
        let adjusted = CGRect(x: left, y: bounds.minY, width: adjustedWidth, height: bounds.height)
        return adjusted == bounds ? nil : adjusted
    }

    private func runningBrowser() -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.citrolabs.ego.lite").first
    }

    // 只接受带有原生标签页栏和 Space 开关的标准浏览器窗口。
    // 菜单、资料选择器、开发者工具、对话框均不参与窗口跟随。
    func browserWindows() -> [AXUIElement] {
        guard AXIsProcessTrusted(), let app = runningBrowser() else { return [] }
        return windows(app)
    }

    func browserWindowTitle(_ window: AXUIElement) -> String? {
        attribute(window, kAXTitleAttribute) as? String
    }

    func browserWindowBounds(_ window: AXUIElement) -> CGRect? {
        guard attribute(window, kAXMinimizedAttribute) as? Bool != true else { return nil }
        return frame(window)
    }

    private func windows(_ app: NSRunningApplication) -> [AXUIElement] {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        let all = attribute(root, kAXWindowsAttribute) as? [AXUIElement] ?? []
        func qualifies(_ window: AXUIElement) -> Bool {
            guard role(window) == kAXWindowRole,
                  attribute(window, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole else { return false }
            if let knownBrowserWindow, CFEqual(knownBrowserWindow, window) { return true }
            let elements = descendants(window)
            return elements.contains { role($0) == kAXTabGroupRole } && elements.contains {
                role($0) == kAXButtonRole &&
                    (text($0).hasPrefix("打开空间") || text($0).lowercased().hasPrefix("open space"))
            }
        }
        let candidates = all.filter(qualifies)
        for key in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let value = attribute(root, key), CFGetTypeID(value) == AXUIElementGetTypeID() {
                let preferred = unsafeBitCast(value, to: AXUIElement.self)
                if candidates.contains(where: { CFEqual($0, preferred) }) {
                    knownBrowserWindow = preferred
                    return [preferred] + candidates.filter { !CFEqual($0, preferred) }
                }
            }
        }
        if let knownBrowserWindow, candidates.contains(where: { CFEqual($0, knownBrowserWindow) }) {
            return [knownBrowserWindow] + candidates.filter { !CFEqual($0, knownBrowserWindow) }
        }
        knownBrowserWindow = candidates.first
        return candidates
    }

    private func cards(space: BrowserSpace, profile: BrowserProfile, in app: NSRunningApplication) -> [AXUIElement] {
        cards(space: space, profile: profile, in: windows(app).flatMap { descendants($0) })
    }

    private func cards(space: BrowserSpace, profile: BrowserProfile, in elements: [AXUIElement]) -> [AXUIElement] {
        let profileCards = elements.filter { element in
                guard role(element) == kAXGroupRole else { return false }
                let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
                return children.contains { role($0) == kAXStaticTextRole && text($0) == profile.name }
            }.compactMap { labelGroup -> AXUIElement? in
                guard let parent = attribute(labelGroup, kAXParentAttribute),
                      CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
                return unsafeBitCast(parent, to: AXUIElement.self)
            }
        let named = profileCards.filter { card in
            descendants(card).contains { role($0) == kAXStaticTextRole && text($0) == space.name }
        }
        guard named.count > 1 else { return named }
        // 同名时按 Profile 内顺序映射；必须核对整组数量和名称序列。
        guard let index = profile.spaces.firstIndex(where: { $0.id == space.id }),
              profileCards.count == profile.spaces.count else {
            switchingLogger.info("同名卡片 Index 匹配失败：Profile 卡片数量与列表不一致")
            return []
        }
        for (card, expected) in zip(profileCards, profile.spaces) {
            let labels = descendants(card).filter { role($0) == kAXStaticTextRole }.map { text($0) }
            guard labels.contains(expected.name) else {
                switchingLogger.info("同名卡片 Index 匹配失败：Profile 内名称顺序不一致")
                return []
            }
        }
        switchingLogger.info("同名卡片按 Profile 内 Index=\(index) 定位 spaceID=\(space.id, privacy: .public)")
        return [profileCards[index]]
    }

    private func descendants(_ root: AXUIElement) -> [AXUIElement] {
        var found: [AXUIElement] = []
        func visit(_ element: AXUIElement, depth: Int) {
            guard depth <= 28, found.count < 3000 else { return }
            if role(element) == "AXWebArea" { return }
            found.append(element)
            for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                visit(child, depth: depth + 1)
            }
        }
        visit(root, depth: 0)
        return found
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func role(_ element: AXUIElement) -> String {
        attribute(element, kAXRoleAttribute) as? String ?? ""
    }

    private func text(_ element: AXUIElement) -> String {
        for key in [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute] {
            if let text = attribute(element, key) as? String, !text.isEmpty { return text }
        }
        return ""
    }

    private func actionNames(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        AXUIElementCopyActionNames(element, &names)
        return names as? [String] ?? []
    }

    private func isVisible(_ element: AXUIElement) -> Bool {
        guard let bounds = frame(element), bounds.width > 0, bounds.height > 0 else { return false }
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),
            Float(bounds.midX), Float(bounds.midY), &hit) == .success else { return false }
        for _ in 0..<30 {
            guard let current = hit else { return false }
            if CFEqual(current, element) { return true }
            guard let parent = attribute(current, kAXParentAttribute),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            hit = unsafeBitCast(parent, to: AXUIElement.self)
        }
        return false
    }

    private func overviewVisible(in app: NSRunningApplication) -> Bool {
        windows(app).contains { window in
            descendants(window).contains {
                (attribute($0, "AXDOMClassList") as? [String] ?? []).contains("IslandView") && isVisible($0)
            }
        }
    }

    private func menuBarItem(_ root: AXUIElement, titles: [String]) -> AXUIElement? {
        guard let bar = attribute(root, kAXMenuBarAttribute),
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        let menuBar = unsafeBitCast(bar, to: AXUIElement.self)
        return (attribute(menuBar, kAXChildrenAttribute) as? [AXUIElement] ?? []).first { titles.contains(text($0)) }
    }

    private func selectedProfileName(_ root: AXUIElement) -> String? {
        guard let profiles = menuBarItem(root, titles: ["个人资料", "Profiles", "Profile"]) else { return nil }
        let checked = descendants(profiles).filter {
            role($0) == kAXMenuItemRole &&
                !(attribute($0, kAXMenuItemMarkCharAttribute) as? String ?? "").isEmpty
        }
        return checked.count == 1 ? text(checked[0]) : nil
    }

    private func frame(_ element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute),
              let size = attribute(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(unsafeBitCast(position, to: AXValue.self), .cgPoint, &point),
              AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &dimensions) else { return nil }
        return CGRect(origin: point, size: dimensions)
    }
}
