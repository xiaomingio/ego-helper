// 文件说明: 验证浮窗只绑定当前桌面的浏览器窗口，重叠时按标题区分并拒绝歧义。
import AppKit
import XCTest
@testable import EgoSpaceSwitcher

final class PanelWindowOrderTests: XCTestCase {
    private let bounds = CGRect(x: 169, y: 34, width: 1541, height: 1019)

    private func window(_ number: Int, title: String = "Space 1", onscreen: Bool = true,
                        pid: Int = 42, layer: Int = 0) -> [String: Any] {
        [kCGWindowNumber as String: number,
         kCGWindowName as String: title,
         kCGWindowOwnerPID as String: pid,
         kCGWindowLayer as String: layer,
         kCGWindowIsOnscreen as String: onscreen,
         kCGWindowBounds as String: bounds.dictionaryRepresentation]
    }

    @MainActor
    func testWindowOnAnotherDesktopCannotAttractPanelAtSamePosition() {
        let entries = [window(1, onscreen: false), window(2)]
        XCTAssertEqual(PanelController.targetWindowNumber(in: entries, pid: 42,
                                                         bounds: bounds, title: "Space 1"), 2)
        XCTAssertNil(PanelController.targetWindowNumber(in: [window(1, onscreen: false)], pid: 42,
                                                       bounds: bounds, title: "Space 1"))
    }

    @MainActor
    func testOverlappingBrowserWindowsUseTheirOwnTitles() {
        let entries = [window(1, title: "Space 2"), window(2)]
        XCTAssertEqual(PanelController.targetWindowNumber(in: entries, pid: 42,
                                                         bounds: bounds, title: "Space 1"), 2)
        XCTAssertNil(PanelController.targetWindowNumber(in: entries, pid: 42,
                                                       bounds: bounds, title: nil))
    }

    @MainActor
    func testDifferentSpaceAtSamePositionCannotSubstituteForTarget() {
        XCTAssertNil(PanelController.targetWindowNumber(in: [window(1, title: "Space 2")], pid: 42,
                                                       bounds: bounds, title: "Space 1"))
        var unnamed = window(2)
        unnamed.removeValue(forKey: kCGWindowName as String)
        XCTAssertEqual(PanelController.targetWindowNumber(in: [unnamed], pid: 42,
                                                         bounds: bounds, title: "Space 1"), 2)
    }

    @MainActor
    func testIndistinguishableWindowsDoNotRaisePanelAboveWrongWindow() {
        XCTAssertNil(PanelController.targetWindowNumber(in: [window(1), window(2)], pid: 42,
                                                       bounds: bounds, title: "Space 1"))
    }

    @MainActor
    func testOtherApplicationsAndNonstandardLayersCannotBecomeTarget() {
        let entries = [window(1, pid: 99), window(2, layer: 3), window(3)]
        XCTAssertEqual(PanelController.targetWindowNumber(in: entries, pid: 42,
                                                         bounds: bounds, title: "Space 1"), 3)
        XCTAssertNil(PanelController.targetWindowNumber(in: entries, pid: 42,
                                                       bounds: bounds.offsetBy(dx: 20, dy: 0), title: "Space 1"))
    }
}
