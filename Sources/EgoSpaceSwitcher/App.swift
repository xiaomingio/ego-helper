// 文件说明: 管理菜单栏入口、浏览器刷新、手动切换同步、辅助功能权限和应用生命周期。
import AppKit
import ApplicationServices
import OSLog
import ServiceManagement
import SwiftUI

@main
enum EgoSpaceSwitcherApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let model = SpaceModel()
    private let client = BrowserClient()
    private let accessibility = BrowserAccessibility()
    private var controller: PanelController?
    private var item: NSStatusItem?
    private var heightMenuItems: [PanelHeightMode: NSMenuItem] = [:]
    private var fontMenuItems: [PanelFontScale: NSMenuItem] = [:]
    private var displayMenuItems: [Bool: NSMenuItem] = [:]
    private var reserveSpaceMenuItem: NSMenuItem?
    private var launchAtLoginMenuItem: NSMenuItem?
    private var refreshTask: Task<Void, Never>?
    private var reading = false
    private var actionError: String?
    private let refreshLogger = Logger(subsystem: "io.github.xiaomingio.ego-space-switcher", category: "SpaceRefresh")
    private let closingLogger = Logger(subsystem: "io.github.xiaomingio.ego-space-switcher", category: "SpaceClosing")

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LS launches of the same .app reuse the process. Also protect direct executable launches.
        let duplicates = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if duplicates.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            NSApp.terminate(nil)
            return
        }
        controller = PanelController(model: model)
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: "Ego Space Switcher")
        status.button?.title = " …"
        item = status
        rebuildMenu()
        model.refresh = { [weak self] in self?.refresh() }
        model.activate = { [weak self] space in self?.switchSpace(space) }
        model.create = { [weak self] profile in self?.createSpace(profile) }
        model.close = { [weak self] space in self?.closeSpace(space) }
        model.closeProfile = { [weak self] profile in self?.closeProfileSpaces(profile) }
        model.onLayoutChange = { [weak self] in
            guard let self else { return }
            self.syncAppearanceMenus()
            self.controller?.followBrowser()
        }
        model.onPinnedChange = { [weak self] pinned in
            self?.syncAppearanceMenus()
            self?.controller?.followBrowser()
        }
        _ = BrowserAccessibility.requestPermission()
        accessibility.startMonitoringSpaceClicks(snapshot: { [weak self] in
            guard let self, !self.model.busy else { return nil }
            return self.model.snapshot
        }, onClick: { [weak self] action in
            guard let self, !self.model.busy else { return }
            switch action {
            case .existing(let id):
                self.model.selectSpace(id)
            case .creation(let existingIDs):
                self.model.expectNativeCreation(existingIDs: existingIDs)
                Task { await self.reload() }
            }
        })
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.reload()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func rebuildMenu() {
        heightMenuItems.removeAll()
        fontMenuItems.removeAll()
        displayMenuItems.removeAll()
        let menu = NSMenu()
        let title = NSMenuItem(title: "Ego Space Switcher", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.text("刷新 Spaces"), action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: L10n.text("关闭所有 Space…"), action: #selector(closeAllSpaces), keyEquivalent: "").target = self
        let reserveItem = NSMenuItem(title: L10n.text("为浮层留出位置"), action: #selector(toggleReserveSpace), keyEquivalent: "")
        reserveItem.target = self
        reserveItem.state = model.reserveSpace ? .on : .off
        reserveSpaceMenuItem = reserveItem
        menu.addItem(reserveItem)
        let displayRoot = NSMenuItem(title: L10n.text("显示时机"), action: nil, keyEquivalent: "")
        let displayMenu = NSMenu()
        for (always, title) in [(true, L10n.text("始终显示")), (false, L10n.text("窗口激活时显示"))] {
            let entry = NSMenuItem(title: title, action: #selector(selectDisplayMode(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = always
            entry.state = model.pinned == always ? .on : .off
            displayMenuItems[always] = entry
            displayMenu.addItem(entry)
        }
        displayRoot.submenu = displayMenu
        menu.addItem(displayRoot)

        let widthRoot = NSMenuItem(title: L10n.text("浮层宽度"), action: nil, keyEquivalent: "")
        let widthSubmenu = NSMenu()
        let widthSlider = NSMenuItem()
        widthSlider.view = NSHostingView(rootView: PanelWidthControl(model: model))
        widthSlider.view?.frame = NSRect(x: 0, y: 0, width: 230, height: 64)
        widthSubmenu.addItem(widthSlider)
        widthSubmenu.addItem(.separator())
        for mode in PanelWidthMode.allCases {
            let entry = NSMenuItem(title: "\(mode.title) (\(Int(mode.width))pt)", action: #selector(selectWidthMode(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = mode.rawValue
            widthSubmenu.addItem(entry)
        }
        widthRoot.submenu = widthSubmenu
        menu.addItem(widthRoot)

        let heightRoot = NSMenuItem(title: L10n.text("浮层高度"), action: nil, keyEquivalent: "")
        let heightSubmenu = NSMenu()
        for mode in PanelHeightMode.allCases {
            let entry = NSMenuItem(title: mode.title, action: #selector(selectHeightMode(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = mode.rawValue
            entry.state = model.heightMode == mode ? .on : .off
            heightMenuItems[mode] = entry
            heightSubmenu.addItem(entry)
        }
        heightRoot.submenu = heightSubmenu
        menu.addItem(heightRoot)

        let fontRoot = NSMenuItem(title: L10n.text("字体大小"), action: nil, keyEquivalent: "")
        let fontSubmenu = NSMenu()
        for scale in PanelFontScale.allCases {
            let entry = NSMenuItem(title: scale.title, action: #selector(selectFontScale(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = scale.rawValue
            entry.state = model.fontScale == scale ? .on : .off
            fontMenuItems[scale] = entry
            fontSubmenu.addItem(entry)
        }
        fontRoot.submenu = fontSubmenu
        menu.addItem(fontRoot)

        let languageRoot = NSMenuItem(title: L10n.text("语言"), action: nil, keyEquivalent: "")
        let languageMenu = NSMenu()
        for language in AppLanguage.allCases {
            let entry = NSMenuItem(title: language.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = language.rawValue
            entry.state = model.language == language ? .on : .off
            languageMenu.addItem(entry)
        }
        languageRoot.submenu = languageMenu
        menu.addItem(languageRoot)

        let launchAtLoginItem = NSMenuItem(title: L10n.text("开机启动"), action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginItem.target = self
        launchAtLoginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        launchAtLoginMenuItem = launchAtLoginItem
        menu.addItem(launchAtLoginItem)

        menu.addItem(withTitle: L10n.text("允许辅助功能…"), action: #selector(requestPermission), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.text("退出 Ego Space Switcher"), action: #selector(quit), keyEquivalent: "q").target = self
        item?.menu = menu
        controller?.applicationMenu = menu
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let language = AppLanguage(rawValue: raw) else { return }
        model.language = language
        model.measuredContentHeight = nil
        actionError = nil
        model.error = nil
        rebuildMenu()
        controller?.followBrowser()
        Task { await reload() }
    }

    private func reload() async {
        guard !reading, !model.busy else { return }
        guard BrowserClient.isBrowserRunning else {
            browserStopped()
            return
        }
        let selectionRevision = model.selectionRevision
        reading = true
        defer { reading = false }
        do {
            var next = try await client.read()
            guard BrowserClient.isBrowserRunning else { browserStopped(); return }
            guard !model.busy, selectionRevision == model.selectionRevision else { return }
            next.activeSpaceID = accessibility.activeSpaceID(snapshot: next)
            model.apply(next)
            model.error = actionError
            model.canInteract = AXIsProcessTrusted()
            if !model.canInteract {
                model.error = L10n.text("请在系统设置的“辅助功能”中允许 Ego Space Switcher。")
            }
            item?.button?.title = " \(next.profiles.reduce(0) { $0 + $1.spaces.count })"
            item?.button?.toolTip = L10n.text("Ego Space Switcher · \(next.profiles.count) 个 Profile") + (model.canInteract ? "" : L10n.text(" · 需要辅助功能权限"))
        } catch {
            guard BrowserClient.isBrowserRunning else { browserStopped(); return }
            guard !model.busy, selectionRevision == model.selectionRevision else { return }
            refreshLogger.warning("Space 刷新失败，保留现状: \(error.localizedDescription, privacy: .public)")
            // 已有列表的后台刷新失败时，保留全部界面与交互状态。
            guard model.snapshot == nil else { return }
            model.error = error.localizedDescription
            model.canInteract = false
            item?.button?.title = " !"
        }
    }

    private func browserStopped() {
        model.cancelNativeCreation()
        model.canInteract = false
        model.switchingSpaceID = nil
        model.error = nil
        actionError = nil
        item?.button?.title = " —"
        item?.button?.toolTip = L10n.text("Ego Space Switcher · Ego Browser 未运行")
        controller?.followBrowser()
    }

    private func switchSpace(_ space: BrowserSpace) {
        guard !model.busy, let snapshot = model.snapshot else { return }
        model.cancelNativeCreation()
        model.busy = true
        model.switchingSpaceID = space.id
        Task {
            // 先让 SwiftUI 绘制忙碌状态，再执行辅助功能切换。
            try? await Task.sleep(for: .milliseconds(16))
            do {
                try await accessibility.activate(space, snapshot: snapshot)
                actionError = nil
                model.error = nil
            } catch {
                model.switchingSpaceID = nil
                actionError = error.localizedDescription
                model.error = actionError
            }
            model.switchingSpaceID = nil
            model.busy = false
            await reload()
        }
    }

    private func createSpace(_ profile: BrowserProfile) {
        guard !model.busy else { return }
        model.cancelNativeCreation()
        model.busy = true
        Task {
            do {
                let createdID = try await client.create(profileID: profile.id)
                let snapshot = try await client.read()
                model.apply(snapshot)
                guard let created = snapshot.profiles.flatMap(\.spaces).first(where: { $0.id == createdID }) else {
                    throw BrowserError.unavailable(L10n.text("Space 已创建，列表暂未更新，请刷新后切换。"))
                }
                model.switchingSpaceID = created.id
                try? await Task.sleep(for: .milliseconds(16))
                do {
                    try await accessibility.activate(created, snapshot: snapshot)
                } catch {
                    throw BrowserError.unavailable(L10n.text("Space 已创建，自动切换失败。请点击新 Space 切换。"))
                }
                actionError = nil
                model.error = nil
            } catch {
                model.switchingSpaceID = nil
                actionError = error.localizedDescription
                model.error = actionError
            }
            model.switchingSpaceID = nil
            model.busy = false
            await reload()
        }
    }

    private func closeSpace(_ space: BrowserSpace) {
        closeSpaces([space])
    }

    private func closeProfileSpaces(_ profile: BrowserProfile) {
        guard !model.busy, let snapshot = model.snapshot,
              let current = snapshot.profiles.first(where: { $0.id == profile.id }),
              !current.spaces.isEmpty else { return }
        let createsBlankSpace = snapshot.wouldBeEmpty(afterClosing: Set(current.spaces.map(\.id)))
        let message = L10n.text("将关闭此 Profile 下的 \(current.spaces.count) 个 Space 及其中的标签页。") +
            (createsBlankSpace ? L10n.text("随后进入一个新的空白 Space。") : "")
        guard confirmClosing(title: L10n.text("关闭“\(current.name)”的所有 Space？"), message: message) else { return }
        closeSpaces(current.spaces)
    }

    @objc private func closeAllSpaces() {
        guard !model.busy, let snapshot = model.snapshot else { return }
        let spaces = snapshot.profiles.flatMap(\.spaces)
        guard !spaces.isEmpty,
              confirmClosing(title: L10n.text("关闭所有 Space？"),
                             message: L10n.text("将关闭全部 \(spaces.count) 个 Space 及其中的标签页，随后进入一个新的空白 Space。")) else { return }
        closeSpaces(spaces)
    }

    private func confirmClosing(title: String, message: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: L10n.text("关闭 Space"))
        alert.addButton(withTitle: L10n.text("取消"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(closeAllSpaces) {
            return !model.busy && BrowserClient.isBrowserRunning &&
                model.snapshot?.profiles.contains(where: { !$0.spaces.isEmpty }) == true
        }
        if menuItem.action == #selector(toggleLaunchAtLogin) {
            menuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
            return Bundle.main.bundleURL.pathExtension == "app"
        }
        return true
    }

    private func closeSpaces(_ spaces: [BrowserSpace]) {
        guard !model.busy, let before = model.snapshot, !spaces.isEmpty else { return }
        let ids = Set(spaces.map(\.id))
        let createsBlankSpace = before.wouldBeEmpty(afterClosing: ids)
        // 当前选择独立于关闭目标；关闭后台 Profile 时也不能把它当作当前 Profile。
        let observedID = accessibility.activeSpaceID(snapshot: before)
        let selectedID = observedID ?? model.highlightedSpaceID ?? before.activeSpaceID
        let currentProfileID = before.profiles.first(where: { profile in
            profile.spaces.contains(where: { $0.id == selectedID })
        })?.id
        let creationProfileID = currentProfileID ?? before.profiles.first(where: { profile in
            profile.spaces.contains(where: { ids.contains($0.id) })
        })?.id
        let needsSwitch = observedID.map { ids.contains($0) } ?? true
        let replacement = needsSwitch && !createsBlankSpace
            ? before.firstSpace(preferredProfileID: currentProfileID, excluding: ids)
            : nil
        closingLogger.info("开始关闭 count=\(ids.count) selectedID=\(selectedID ?? "unknown", privacy: .public) profileID=\(currentProfileID ?? "unknown", privacy: .public) createsBlankSpace=\(createsBlankSpace)")
        model.busy = true
        model.removeSpaces(ids)
        if let replacement {
            model.switchingSpaceID = replacement.id
        }
        Task {
            // 先绘制移除结果和保留项高亮，再执行原生操作。
            try? await Task.sleep(for: .milliseconds(16))
            do {
                // 所有关闭都先把当前选择移出目标集合，CLI 仅关闭后台项。
                var switchSnapshot = before
                var destination = replacement
                if createsBlankSpace {
                    guard let profileID = creationProfileID else {
                        throw BrowserError.unavailable(L10n.text("找不到用于新建 Space 的 Profile，请刷新后重试。"))
                    }
                    let id = try await client.create(profileID: profileID)
                    guard !ids.contains(id) else {
                        throw BrowserError.unavailable(L10n.text("未能确认新的空白 Space，未执行关闭。请刷新后重试。"))
                    }
                    let prepared = try await client.read()
                    guard let created = prepared.profiles.flatMap(\.spaces).first(where: { $0.id == id }) else {
                        throw BrowserError.unavailable(L10n.text("新 Space 暂未出现在列表中，未执行关闭。请刷新后重试。"))
                    }
                    model.apply(prepared.removingSpaces(ids))
                    switchSnapshot = prepared
                    destination = created
                } else if needsSwitch && destination == nil {
                    throw BrowserError.unavailable(L10n.text("找不到可切换的剩余 Space，未执行关闭。请刷新后重试。"))
                }
                if let destination {
                    guard !ids.contains(destination.id) else {
                        throw BrowserError.unavailable(L10n.text("切换目标仍在关闭范围内，未执行关闭。请刷新后重试。"))
                    }
                    model.switchingSpaceID = destination.id
                    closingLogger.info("关闭前切换 spaceID=\(destination.id, privacy: .public)")
                    do {
                        try await accessibility.activate(destination, snapshot: switchSnapshot)
                    } catch {
                        throw BrowserError.unavailable(L10n.text("进入保留的 Space 失败，未执行关闭。请手动切换后重试。"))
                    }
                    closingLogger.info("关闭前切换流程已完成，开始关闭后台项")
                }
                closingLogger.info("发送 CLI 关闭请求 count=\(ids.count)")
                let deleted = try await client.close(spaceIDs: ids.sorted())
                closingLogger.info("CLI 关闭返回 confirmed=\(deleted.count)")
                var remaining = try await client.read()
                remaining.activeSpaceID = accessibility.activeSpaceID(snapshot: remaining)
                model.apply(remaining)
                guard deleted == ids else {
                    throw BrowserError.unavailable(L10n.text("已关闭 \(deleted.count) 个 Space，还有 \(ids.count - deleted.count) 个未关闭，可能有任务正在运行。请稍后重试。"))
                }
                actionError = nil
                model.error = nil
            } catch {
                closingLogger.error("关闭流程失败：\(error.localizedDescription, privacy: .public)")
                actionError = error.localizedDescription
                model.error = actionError
            }
            model.switchingSpaceID = nil
            model.busy = false
            await reload()
        }
    }

    @objc private func selectDisplayMode(_ sender: NSMenuItem) {
        guard let always = sender.representedObject as? Bool else { return }
        model.pinned = always
    }

    @objc private func selectWidthMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = PanelWidthMode(rawValue: raw) else { return }
        model.setPanelWidth(mode.width)
    }

    @objc private func selectHeightMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = PanelHeightMode(rawValue: raw) else { return }
        model.heightMode = mode
    }

    @objc private func selectFontScale(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let scale = PanelFontScale(rawValue: raw) else { return }
        model.fontScale = scale
    }

    private func syncAppearanceMenus() {
        reserveSpaceMenuItem?.state = model.reserveSpace ? .on : .off
        for (always, item) in displayMenuItems {
            item.state = model.pinned == always ? .on : .off
        }
        for (mode, item) in heightMenuItems {
            item.state = mode == model.heightMode ? .on : .off
        }
        for (scale, item) in fontMenuItems {
            item.state = scale == model.fontScale ? .on : .off
        }
    }

    @objc private func refresh() { actionError = nil; Task { await reload() } }
    @objc private func toggleReserveSpace() {
        model.reserveSpace.toggle()
    }
    @objc private func toggleLaunchAtLogin() {
        let shouldEnable = SMAppService.mainApp.status != .enabled
        do {
            if shouldEnable {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                    actionError = L10n.text("请在系统设置 → 通用 → 登录项中允许 Ego Space Switcher 开机启动。")
                    model.error = actionError
                } else {
                    actionError = nil
                    model.error = nil
                }
            } else {
                try SMAppService.mainApp.unregister()
                actionError = nil
                model.error = nil
            }
        } catch {
            actionError = L10n.text("无法更新开机启动设置：\(error.localizedDescription)")
            model.error = actionError
        }
        launchAtLoginMenuItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
    @objc private func requestPermission() {
        _ = BrowserAccessibility.requestPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc private func quit() {
        refreshTask?.cancel()
        NSApplication.shared.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        accessibility.stopMonitoringSpaceClicks()
    }
}
