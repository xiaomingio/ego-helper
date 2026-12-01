// 文件说明: 将非激活浮窗固定在 Ego Lite 窗口左侧的外部。
// 始终显示时按窗口分别绑定浮层，共享列表；激活时显示则只跟随当前目标。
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
        // 切换其他应用时立即降低全部浮层；同应用内按焦点窗口分别决定层级。
        if !browserIsFrontmost {
            for attachment in attachments where attachment.panel.level != .normal {
                attachment.panel.level = .normal
            }
        }
        guard let application else {
            reconcile(windows: [])
            return
        }
        let windows = accessibility.browserWindows()
        let targets = model.pinned ? windows : Array(windows.prefix(1))
        reconcile(windows: targets)
        for attachment in attachments {
            let panel = attachment.panel
            let isActiveWindow = browserIsFrontmost && windows.first.map { CFEqual($0, attachment.window) } == true
            let level: NSWindow.Level = isActiveWindow ? .floating : .normal
            if panel.level != level { panel.level = level }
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
        followWindowOrder(panel: panel, application: application, bounds: bounds)
    }

    private func followWindowOrder(panel: SpacePanel, application: NSRunningApplication, bounds: CGRect) {
        // 仅激活窗口的浮层保持覆盖，点击该浏览器窗口无需再次抬升。
        if panel.level == .floating {
            if !panel.isVisible { panel.orderFront(nil) }
            return
        }
        // 后台窗口的浮层紧邻各自窗口上方，可被其他 Ego 窗口或其他应用遮挡。
        let desktopTop = NSScreen.screens.first?.frame.maxY ?? 0
        let targetBounds = CGRect(x: bounds.minX, y: desktopTop - bounds.maxY,
                                  width: bounds.width, height: bounds.height)
        let entries = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        let target = entries.first { entry in
            guard (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == application.processIdentifier,
                  (entry[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let dictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dictionary) else { return false }
            return abs(frame.minX - targetBounds.minX) < 2 && abs(frame.minY - targetBounds.minY) < 2 &&
                abs(frame.width - targetBounds.width) < 2 && abs(frame.height - targetBounds.height) < 2
        }
        if let number = target?[kCGWindowNumber as String] as? NSNumber {
            let normalWindows = entries.filter {
                ($0[kCGWindowLayer as String] as? NSNumber)?.intValue == 0
            }.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
            let alreadyAbove = normalWindows.firstIndex(of: number.intValue).map { index in
                index > 0 && normalWindows[index - 1] == panel.windowNumber
            } ?? false
            if !panel.isVisible || !alreadyAbove {
                panel.order(.above, relativeTo: number.intValue)
            }
        } else if !panel.isVisible {
            panel.orderBack(nil)
        }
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
