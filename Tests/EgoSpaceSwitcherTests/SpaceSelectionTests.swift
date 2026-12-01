// 文件说明: 验证原生卡片点击与 Helper 点击共享高亮及异步读取失效规则。
import XCTest
@testable import EgoSpaceSwitcher

final class SpaceSelectionTests: XCTestCase {
    @MainActor
    func testCreationSelectsNewIDAfterProfileMenuWaitEvenWithOldEvidence() {
        let model = SpaceModel()
        let before = BrowserSnapshot(profiles: [BrowserProfile(id: "p", name: "Profile", spaces: [
            BrowserSpace(id: "old", name: "Space")
        ])], activeSpaceID: "old")
        model.apply(before)
        let revision = model.selectionRevision
        model.expectNativeCreation(existingIDs: ["old"])
        XCTAssertNotEqual(model.selectionRevision, revision)
        model.apply(before) // 下拉菜单尚未选择 Profile，列表仍未新增。
        XCTAssertEqual(model.highlightedSpaceID, "old")
        var after = before
        after.profiles.append(BrowserProfile(id: "other", name: "Other Profile", spaces: [
            BrowserSpace(id: "new", name: "Space")
        ]))
        model.apply(after)
        XCTAssertEqual(model.highlightedSpaceID, "new")
        after.activeSpaceID = nil
        model.apply(after)
        XCTAssertEqual(model.highlightedSpaceID, "new")
    }

    @MainActor
    func testSelectingExistingSpaceCancelsPendingCreation() {
        let model = SpaceModel()
        var snapshot = BrowserSnapshot(profiles: [BrowserProfile(id: "p", name: "Profile", spaces: [
            BrowserSpace(id: "old", name: "Space")
        ])], activeSpaceID: nil)
        model.apply(snapshot)
        model.expectNativeCreation(existingIDs: ["old"])
        model.selectSpace("old")
        snapshot.profiles[0].spaces.append(BrowserSpace(id: "new", name: "Space"))
        model.apply(snapshot)
        XCTAssertEqual(model.highlightedSpaceID, "old")
    }

    @MainActor
    func testMultipleNewSpacesDoNotChooseOneOrLeavePendingCreation() {
        let model = SpaceModel()
        var snapshot = BrowserSnapshot(profiles: [BrowserProfile(id: "p", name: "Profile", spaces: [
            BrowserSpace(id: "old", name: "Space")
        ])], activeSpaceID: "old")
        model.apply(snapshot)
        model.expectNativeCreation(existingIDs: ["old"])
        snapshot.profiles[0].spaces += [BrowserSpace(id: "a", name: "Space"), BrowserSpace(id: "b", name: "Space")]
        model.apply(snapshot)
        XCTAssertEqual(model.highlightedSpaceID, "old")
        snapshot.profiles[0].spaces.removeLast()
        model.apply(snapshot)
        XCTAssertEqual(model.highlightedSpaceID, "old")
    }

    @MainActor
    func testNativeClickInvalidatesEarlierReadAndSurvivesUnknownSelection() {
        let model = SpaceModel()
        let snapshot = BrowserSnapshot(profiles: [BrowserProfile(id: "p", name: "Profile", spaces: [
            BrowserSpace(id: "1", name: "Space"), BrowserSpace(id: "2", name: "Space")
        ])], activeSpaceID: "1")
        model.apply(snapshot)
        let earlierRevision = model.selectionRevision
        model.selectSpace("2")
        XCTAssertEqual(model.highlightedSpaceID, "2")
        XCTAssertNotEqual(model.selectionRevision, earlierRevision)
        var unknown = snapshot
        unknown.activeSpaceID = nil
        model.apply(unknown)
        XCTAssertEqual(model.highlightedSpaceID, "2")
        let revision = model.selectionRevision
        model.selectSpace("missing")
        XCTAssertEqual(model.highlightedSpaceID, "2")
        XCTAssertEqual(model.selectionRevision, revision)
        model.switchingSpaceID = "1"
        XCTAssertEqual(model.highlightedSpaceID, "1")
        XCTAssertNotEqual(model.selectionRevision, revision)
    }
}
