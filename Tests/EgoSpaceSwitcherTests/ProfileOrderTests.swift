// 文件说明: 验证 Profile 顺序在刷新、新增、暂时缺席和重新启动后的持久化行为。
import XCTest
@testable import EgoSpaceSwitcher

final class ProfileOrderTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() {
        suite = "EgoSpaceSwitcherTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
    }

    private func profiles(_ ids: [String]) -> [BrowserProfile] {
        ids.map { BrowserProfile(id: $0, name: $0, spaces: []) }
    }

    func testRefreshPreservesOrderAndAppendsNewProfiles() {
        let order = ProfileOrder(defaults: defaults)
        XCTAssertEqual(order.arranged(profiles(["a", "b"])).map(\.id), ["a", "b"])
        XCTAssertEqual(order.arranged(profiles(["c", "b", "a", "d"])).map(\.id), ["a", "b", "c", "d"])
    }

    func testMovesPersistAfterRestartAndMissingProfilesReturnToTheirPosition() {
        let order = ProfileOrder(defaults: defaults)
        _ = order.arranged(profiles(["a", "b", "c"]))
        XCTAssertTrue(order.move(profileID: "c", beforeID: "a"))
        XCTAssertEqual(order.arranged(profiles(["a", "c"])).map(\.id), ["c", "a"])
        let restarted = ProfileOrder(defaults: defaults)
        XCTAssertEqual(restarted.arranged(profiles(["a", "b", "c"])).map(\.id), ["c", "a", "b"])
        XCTAssertTrue(restarted.move(profileID: "c", beforeID: nil))
        XCTAssertEqual(restarted.arranged(profiles(["c", "b", "a"])).map(\.id), ["a", "b", "c"])
    }

    func testInvalidMovesDoNotChangeSavedOrder() {
        let order = ProfileOrder(defaults: defaults)
        _ = order.arranged(profiles(["a", "b"]))
        XCTAssertFalse(order.move(profileID: "unknown", beforeID: "a"))
        XCTAssertFalse(order.move(profileID: "a", beforeID: "unknown"))
        XCTAssertFalse(order.move(profileID: "a", beforeID: "a"))
        XCTAssertEqual(ProfileOrder(defaults: defaults).arranged(profiles(["b", "a"])).map(\.id), ["a", "b"])
    }

    @MainActor
    func testUnidentifiedRefreshPreservesPreviousHighlight() {
        let model = SpaceModel(profileOrder: ProfileOrder(defaults: defaults))
        let profiles = [BrowserProfile(id: "a", name: "A", spaces: [BrowserSpace(id: "space-7", name: "Space")])]
        model.apply(BrowserSnapshot(profiles: profiles, activeSpaceID: "space-7"))
        model.apply(BrowserSnapshot(profiles: profiles, activeSpaceID: nil))
        XCTAssertNil(model.snapshot?.activeSpaceID)
        XCTAssertEqual(model.highlightedSpaceID, "space-7")
    }

    @MainActor
    func testClickHighlightSurvivesUnidentifiedRefreshAndSwitchCompletion() {
        let model = SpaceModel(profileOrder: ProfileOrder(defaults: defaults))
        let profiles = [BrowserProfile(id: "a", name: "A", spaces: [
            BrowserSpace(id: "old", name: "Old"), BrowserSpace(id: "new", name: "New")
        ])]
        model.apply(BrowserSnapshot(profiles: profiles, activeSpaceID: "old"))
        model.switchingSpaceID = "new"
        XCTAssertEqual(model.highlightedSpaceID, "new")
        model.apply(BrowserSnapshot(profiles: profiles, activeSpaceID: nil))
        model.switchingSpaceID = nil
        XCTAssertEqual(model.highlightedSpaceID, "new")
        XCTAssertNil(model.snapshot?.activeSpaceID)
        model.apply(BrowserSnapshot(profiles: profiles, activeSpaceID: "old"))
        XCTAssertEqual(model.highlightedSpaceID, "old")
        model.apply(BrowserSnapshot(profiles: [], activeSpaceID: nil))
        XCTAssertNil(model.highlightedSpaceID)
    }

    @MainActor
    func testModelRejectsForeignDragPayloadAndKeepsActiveSpaceOnReorder() {
        let model = SpaceModel(profileOrder: ProfileOrder(defaults: defaults))
        model.apply(BrowserSnapshot(profiles: profiles(["a", "b", "c"]), activeSpaceID: "space-7"))
        let foreign = SpaceModel(profileOrder: ProfileOrder(defaults: defaults))
        XCTAssertFalse(model.acceptDrop([foreign.dragPayload(for: "a")], beforeID: "b"))
        XCTAssertFalse(model.acceptDrop([model.dragPayload(for: "missing")], beforeID: "b"))
        XCTAssertTrue(model.acceptDrop([model.dragPayload(for: "c")], beforeID: "a"))
        XCTAssertEqual(model.snapshot?.profiles.map(\.id), ["c", "a", "b"])
        XCTAssertEqual(model.snapshot?.activeSpaceID, "space-7")
        model.move("c", by: 1)
        XCTAssertEqual(model.snapshot?.profiles.map(\.id), ["a", "c", "b"])
    }
}
