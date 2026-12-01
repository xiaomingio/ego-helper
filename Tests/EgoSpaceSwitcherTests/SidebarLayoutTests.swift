// 文件说明: 验证自动留位只在空间不足时调整窗口，并保持重复检查稳定。
import XCTest
@testable import EgoSpaceSwitcher

final class SidebarLayoutTests: XCTestCase {
    @MainActor
    func testFullWidthWindowShrinksToFitSidebarAndRepeatedCheckDoesNothing() throws {
        let area = CGRect(x: 0, y: 25, width: 1440, height: 875)
        let bounds = CGRect(x: 0, y: 40, width: 1440, height: 820)
        for mode in PanelWidthMode.allCases {
            let adjusted = try XCTUnwrap(BrowserAccessibility.frameReservingSidebar(bounds, visibleFrame: area, width: mode.width))
            XCTAssertEqual(adjusted.minX - area.minX, mode.width)
            XCTAssertEqual(adjusted.maxX, bounds.maxX)
            XCTAssertEqual(adjusted.minY, bounds.minY)
            XCTAssertEqual(adjusted.height, bounds.height)
            XCTAssertNil(BrowserAccessibility.frameReservingSidebar(adjusted, visibleFrame: area, width: mode.width))
        }
    }

    @MainActor
    func testEnoughRoomLeavesWindowUntouchedAndSmallWindowOnlyMoves() throws {
        let area = CGRect(x: -1440, y: 0, width: 1440, height: 900)
        let width = PanelWidthMode.medium.width
        let spacious = CGRect(x: -1200, y: 30, width: 1000, height: 800)
        XCTAssertNil(BrowserAccessibility.frameReservingSidebar(spacious, visibleFrame: area, width: width))
        let cramped = CGRect(x: -1430, y: 30, width: 1000, height: 800)
        let adjusted = try XCTUnwrap(BrowserAccessibility.frameReservingSidebar(cramped, visibleFrame: area, width: width))
        XCTAssertEqual(adjusted.minX, area.minX + width)
        XCTAssertEqual(adjusted.size, cramped.size)
    }
    @MainActor
    func testOnlyInsufficientLeftRoomTriggersAdjustmentEvenWhenRightSideOverflows() throws {
        let area = CGRect(x: 0, y: 25, width: 1440, height: 875)
        let enoughLeftRoom = CGRect(x: 900, y: 40, width: 900, height: 820)
        XCTAssertNil(BrowserAccessibility.frameReservingSidebar(enoughLeftRoom, visibleFrame: area, width: 120))
        let cramped = CGRect(x: 100, y: 40, width: 1440, height: 820)
        let adjusted = try XCTUnwrap(BrowserAccessibility.frameReservingSidebar(cramped, visibleFrame: area, width: 120))
        XCTAssertEqual(adjusted.minX, 120)
        XCTAssertEqual(adjusted.maxX, area.maxX)
        XCTAssertEqual(adjusted.minY, cramped.minY)
        XCTAssertEqual(adjusted.height, cramped.height)
        XCTAssertNil(BrowserAccessibility.frameReservingSidebar(adjusted, visibleFrame: area, width: 120))
    }

    func testBothHeightModesUseBrowserHeightIncludingWhenPartlyOffscreen() {
        XCTAssertEqual(PanelHeightMode.browser.height(contentHeight: 200, browserHeight: 800), 800)
        XCTAssertEqual(PanelHeightMode.content.height(contentHeight: 200, browserHeight: 800), 200)
        for mode in PanelHeightMode.allCases {
            XCTAssertEqual(mode.height(contentHeight: 1200, browserHeight: 800), 800)
            XCTAssertEqual(mode.height(contentHeight: 1200, browserHeight: 40), 40)
        }
    }

}
