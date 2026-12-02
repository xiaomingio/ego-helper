// 文件说明: 将非激活浮窗固定在 Ego Lite 窗口左侧的外部。
// 按当前桌面可见的浏览器窗口绑定浮层，并保持相邻的普通窗口层级。
import AppKit
import ApplicationServices
import SwiftUI

final class PanelHostingView: NSHostingView<SpaceList> {
    var spaceModel: SpaceModel?
    var applicationMenu: NSMenu?
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if NSApp.currentEvent?.type == .rightMouseDown, let spaceModel {
            let y = isFlipped ? local.y : bounds.height - local.y
            let outsideList = y < spaceModel.menuHeaderHeight ||
                y > spaceModel.menuHeaderHeight + spaceModel.menuListHeight ||
                local.x < 5 || local.x > bounds.width - 5
            if outsideList { return self }
        }
        return super.hitTest(point)
    }

    override func rightMouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        let y = isFlipped ? local.y : bounds.height - local.y
        let outsideList = spaceModel.map {
            y < $0.menuHeaderHeight || y > $0.menuHeaderHeight + $0.menuListHeight ||
                local.x < 5 || local.x > bounds.width - 5
        } ?? true
        if outsideList, let applicationMenu {
            NSMenu.popUpContextMenu(applicationMenu, with: event, for: self)
        } else {
            super.rightMouseDown(with: event)
        }
    }
}

// 原生容器持有两个同级视图，边缘不会被 SwiftUI 内部布局或事件覆盖。
final class PanelContentView: NSView {
    let hostingView: PanelHostingView
    private let resizeEdge = PanelResizeEdge(frame: .zero)

    init(hostingView: PanelHostingView) {
        self.hostingView = hostingView
        super.init(frame: hostingView.frame)
        addSubview(hostingView)
        addSubview(resizeEdge)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        hostingView.frame = bounds
        resizeEdge.frame = NSRect(x: 0, y: 0, width: 4, height: bounds.height)
        window?.invalidateCursorRects(for: resizeEdge)
    }

    override func rightMouseDown(with event: NSEvent) {
        hostingView.rightMouseDown(with: event)
    }
}

// 独立于 SwiftUI 的光标区域，在非激活浮窗中也持续接收边缘事件。
final class PanelResizeEdge: NSView {
    private var edgeTracking: NSTrackingArea?

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let edgeTracking { removeTrackingArea(edgeTracking) }
        let area = NSTrackingArea(rect: bounds,
            options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited, .mouseMoved],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        edgeTracking = area
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.resizeLeftRight.set() }
    override func mouseEntered(with event: NSEvent) { NSCursor.resizeLeftRight.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.resizeLeftRight.set() }
    override func mouseExited(with event: NSEvent) { NSCursor.arrow.set() }
    override func rightMouseDown(with event: NSEvent) { superview?.rightMouseDown(with: event) }
}

final class SpacePanel: NSPanel {
    var spaceModel: SpaceModel?
    private var resizing = false
    private var dragStartX: CGFloat = 0
    private var dragStartWidth: CGFloat = 0

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.locationInWindow.x >= 0,
           event.locationInWindow.x < 4, let spaceModel {
            resizing = true
            NSCursor.resizeLeftRight.set()
            dragStartX = convertPoint(toScreen: event.locationInWindow).x
            dragStartWidth = spaceModel.panelWidth
            return
        }
        if resizing {
            if event.type == .leftMouseDragged {
                NSCursor.resizeLeftRight.set()
                spaceModel?.setPanelWidth(dragStartWidth + dragStartX - convertPoint(toScreen: event.locationInWindow).x)
                return
            }
            if event.type == .leftMouseUp { resizing = false; return }
        }
        super.sendEvent(event)
        // SwiftUI 处理完事件后再设置，避免其内部光标区域覆盖边缘反馈。
        if event.type == .mouseMoved || event.type == .cursorUpdate || event.type == .mouseEntered {
            let point = event.locationInWindow
            if point.x >= 0, point.x < 4, point.y >= 0, point.y <= frame.height {
                NSCursor.resizeLeftRight.set()
            }
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PanelController {
    private struct Attachment {
        let window: AXUIElement
        let panel: SpacePanel
    }

    private var attachments: [Attachment] = []
    private var width: CGFloat { model.panelWidth }
    private let accessibility = BrowserAccessibility()
    private let model: SpaceModel
    private var polling: Timer?
    private var activationObserver: NSObjectProtocol?
    var applicationMenu: NSMenu? {
        didSet {
            for attachment in attachments {
                (attachment.panel.contentView as? PanelContentView)?.hostingView.applicationMenu = applicationMenu
            }
        }
    }

    init(model: SpaceModel) {
        self.model = model
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.followBrowser() }
        }
        polling = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followBrowser() }
        }
        followBrowser()
    }

    deinit {
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
        }
        polling?.invalidate()
    }

    private func makePanel() -> SpacePanel {
        let panel = SpacePanel(
            contentRect: NSRect(x: 0, y: 0, width: model.panelWidth, height: 400),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.spaceModel = model
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = false
        panel.level = .normal
        panel.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        let hostingView = PanelHostingView(rootView: SpaceList(model: model))
        // 窗口尺寸由跟随逻辑统一管理，折叠和按钮按下态不参与窗口最小尺寸协商。
        hostingView.sizingOptions = []
        hostingView.spaceModel = model
        panel.contentView = PanelContentView(hostingView: hostingView)
        hostingView.applicationMenu = applicationMenu
        panel.isMovableByWindowBackground = false
        return panel
    }

    func followBrowser() {
        let application = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.citrolabs.ego.lite").first
        let browserIsFrontmost = application.map {
            NSWorkspace.shared.frontmostApplication?.processIdentifier == $0.processIdentifier
        } ?? false
        guard let application else {
            reconcile(windows: [])
            return
        }
        let windows = accessibility.browserWindows()
        let targets = model.pinned ? windows : Array(windows.prefix(1))
        reconcile(windows: targets)
        for attachment in attachments {
            let panel = attachment.panel
            panel.collectionBehavior = model.pinned
                ? [.fullScreenAuxiliary, .canJoinAllSpaces]
                : [.fullScreenAuxiliary, .moveToActiveSpace]
            guard !application.isHidden, model.pinned || browserIsFrontmost else {
                panel.orderOut(nil)
                continue
            }
            follow(panel: panel, window: attachment.window, application: application)
        }
    }

    private func reconcile(windows: [AXUIElement]) {
        // AX 窗口身份保持绑定；焦点和返回顺序变化不会把已有浮层挪到另一个窗口。
        for attachment in attachments where !windows.contains(where: { CFEqual($0, attachment.window) }) {
            attachment.panel.orderOut(nil)
        }
        attachments = windows.map { window in
            attachments.first(where: { CFEqual($0.window, window) })
                ?? Attachment(window: window, panel: makePanel())
        }
    }

    private func follow(panel: SpacePanel, window: AXUIElement, application: NSRunningApplication) {
        guard var bounds = browserBounds(window),
              let screen = NSScreen.screens.max(by: { intersection($0, bounds) < intersection($1, bounds) }) else {
            panel.orderOut(nil)
            return
        }
        let visible = screen.visibleFrame
        if model.reserveSpace, bounds.minX - visible.minX < width,
           NSEvent.pressedMouseButtons & 1 == 0,
           !application.isHidden,
           NSWorkspace.shared.frontmostApplication?.processIdentifier == application.processIdentifier {
            do {
                try accessibility.reserveSidebar(width: width, window: window)
                guard let adjusted = browserBounds(window) else { return }
                bounds = adjusted
            } catch {
                let message = error.localizedDescription
                if model.error != message { model.error = message }
            }
        }
        let gap: CGFloat = 0
        let contentHeight = model.measuredContentHeight ?? model.estimatedContentHeight
        let height = model.heightMode.height(contentHeight: contentHeight,
                                            browserHeight: bounds.height)
        guard height > 0 else { panel.orderOut(nil); return }
        let rect = NSRect(
            x: bounds.minX - width - gap,
            y: bounds.maxY - height,
            width: width, height: height)
        if panel.frame != rect {
            panel.setFrame(rect, display: true)
        }
        followWindowOrder(panel: panel, window: window, application: application, bounds: bounds)
    }

    private func followWindowOrder(panel: SpacePanel, window: AXUIElement,
                                   application: NSRunningApplication, bounds: CGRect) {
        // 只相对当前桌面的目标排序，避免同坐标的其他 Space 窗口将浮层重新抬到前台。
        let desktopTop = NSScreen.screens.first?.frame.maxY ?? 0
        let targetBounds = CGRect(x: bounds.minX, y: desktopTop - bounds.maxY,
                                  width: bounds.width, height: bounds.height)
        let entries = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        guard let number = Self.targetWindowNumber(in: entries, pid: application.processIdentifier,
                                                  bounds: targetBounds,
                                                  title: accessibility.browserWindowTitle(window)) else {
            panel.orderOut(nil)
            return
        }
        let normalWindows = entries.filter {
            ($0[kCGWindowLayer as String] as? NSNumber)?.intValue == 0
        }.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        let alreadyAbove = normalWindows.firstIndex(of: number).map { index in
            index > 0 && normalWindows[index - 1] == panel.windowNumber
        } ?? false
        if !panel.isVisible || !alreadyAbove {
            panel.order(.above, relativeTo: number)
        }
    }

    static func targetWindowNumber(in entries: [[String: Any]], pid: pid_t,
                                   bounds: CGRect, title: String?) -> Int? {
        let matches = entries.filter { entry in
            guard (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (entry[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  (entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue == true,
                  let dictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dictionary) else { return false }
            return abs(frame.minX - bounds.minX) < 2 && abs(frame.minY - bounds.minY) < 2 &&
                abs(frame.width - bounds.width) < 2 && abs(frame.height - bounds.height) < 2
        }
        let candidates: [[String: Any]]
        if let title, !title.isEmpty, matches.contains(where: { $0[kCGWindowName as String] is String }) {
            candidates = matches.filter { $0[kCGWindowName as String] as? String == title }
        } else {
            candidates = matches
        }
        guard candidates.count == 1 else { return nil }
        return (candidates[0][kCGWindowNumber as String] as? NSNumber)?.intValue
    }

    private func intersection(_ screen: NSScreen, _ bounds: CGRect) -> CGFloat {
        let rect = screen.frame.intersection(bounds)
        return rect.isNull ? 0 : rect.width * rect.height
    }

    private func browserBounds(_ window: AXUIElement) -> CGRect? {
        guard let rect = accessibility.browserWindowBounds(window) else { return nil }
        let originY = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: rect.minX, y: originY - rect.maxY, width: rect.width, height: rect.height)
    }
}
