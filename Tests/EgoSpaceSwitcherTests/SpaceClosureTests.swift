// 文件说明: 验证关闭前的保留项选择、乐观移除及真实列表回填。
import XCTest
@testable import EgoSpaceSwitcher

final class SpaceClosureTests: XCTestCase {
    private let before = BrowserSnapshot(profiles: [
        BrowserProfile(id: "p", name: "Profile", spaces: [
            BrowserSpace(id: "a", name: "Space"), BrowserSpace(id: "b", name: "Space"),
            BrowserSpace(id: "c", name: "Space")
        ]),
        BrowserProfile(id: "q", name: "Other", spaces: [BrowserSpace(id: "d", name: "Space")])
    ], activeSpaceID: "b")

    @MainActor
    func testClosingImmediatelyHidesTargetsAndHighlightsReplacementWithoutChangingNativeSnapshot() {
        let model = SpaceModel()
        model.apply(before)
        let revision = model.selectionRevision
        model.busy = true
        model.removeSpaces(["b", "c"])
        model.switchingSpaceID = "a"

        XCTAssertEqual(model.snapshot?.profiles[0].spaces.map(\.id), ["a"])
        XCTAssertEqual(model.highlightedSpaceID, "a")
        XCTAssertNil(model.snapshot?.activeSpaceID)
        XCTAssertNotEqual(model.selectionRevision, revision)
        XCTAssertEqual(before.profiles[0].spaces.map(\.id), ["a", "b", "c"])
    }

    @MainActor
    func testRealReadRestoresOnlySpacesThatWereNotClosed() {
        let model = SpaceModel()
        model.apply(before)
        model.removeSpaces(["b", "c"])
        model.switchingSpaceID = "a"
        model.switchingSpaceID = nil
        var actual = before.removingSpaces(["c"])
        actual.activeSpaceID = "a"
        model.apply(actual)

        XCTAssertEqual(model.snapshot?.profiles[0].spaces.map(\.id), ["a", "b"])
        XCTAssertEqual(model.highlightedSpaceID, "a")
    }

    @MainActor
    func testBackgroundClosingKeepsSelectionAndReadFailureKeepsOptimisticList() {
        let model = SpaceModel()
        model.apply(before)
        model.removeSpaces(["d"])
        model.error = "读取失败"

        XCTAssertEqual(model.highlightedSpaceID, "b")
        XCTAssertEqual(model.snapshot?.activeSpaceID, "b")
        XCTAssertEqual(model.snapshot?.profiles[1].spaces, [])
        model.apply(before)
        XCTAssertEqual(model.snapshot?.profiles[1].spaces.map(\.id), ["d"])
    }

    @MainActor
    func testPreparingBlankSpaceKeepsOldTargetsHiddenUntilFinalRead() {
        let model = SpaceModel()
        model.apply(before)
        let ids = Set(before.profiles.flatMap(\.spaces).map(\.id))
        model.removeSpaces(ids)
        XCTAssertTrue(model.snapshot?.profiles.allSatisfy { $0.spaces.isEmpty } == true)
        XCTAssertNil(model.highlightedSpaceID)

        var prepared = before
        prepared.profiles[0].spaces.append(BrowserSpace(id: "new", name: "Space"))
        model.apply(prepared.removingSpaces(ids))
        model.switchingSpaceID = "new"
        XCTAssertEqual(model.snapshot?.profiles.flatMap(\.spaces).map(\.id), ["new"])
        XCTAssertEqual(model.highlightedSpaceID, "new")
        XCTAssertEqual(prepared.profiles[0].spaces.map(\.id), ["a", "b", "c", "new"])
    }

    func testClosingLastSpacePreparesBlankSpace() {
        let snapshot = BrowserSnapshot(profiles: [BrowserProfile(id: "p", name: "Profile", spaces: [
            BrowserSpace(id: "only", name: "Space")
        ])], activeSpaceID: "only")
        XCTAssertTrue(snapshot.wouldBeEmpty(afterClosing: ["only"]))
        XCTAssertFalse(snapshot.wouldBeEmpty(afterClosing: ["other"]))
    }

    func testClosingLastNonemptyProfilePreparesBlankSpace() {
        var snapshot = before
        XCTAssertFalse(snapshot.wouldBeEmpty(afterClosing: ["a", "b", "c"]))
        snapshot.profiles[1].spaces = []
        XCTAssertTrue(snapshot.wouldBeEmpty(afterClosing: ["a", "b", "c"]))
    }

    func testGlobalClosingPreparesBlankSpaceButBackgroundClosingDoesNot() {
        XCTAssertTrue(before.wouldBeEmpty(afterClosing: ["a", "b", "c", "d"]))
        XCTAssertFalse(before.wouldBeEmpty(afterClosing: ["d"]))
        XCTAssertFalse(before.wouldBeEmpty(afterClosing: ["b"]))
    }

    func testSwitchDestinationExcludesEveryClosingID() {
        XCTAssertEqual(before.firstSpace(preferredProfileID: "p", excluding: ["a", "b"])?.id, "c")
        XCTAssertEqual(before.firstSpace(preferredProfileID: "p", excluding: ["a", "b", "c"])?.id, "d")
        XCTAssertNil(before.firstSpace(preferredProfileID: "p", excluding: ["a", "b", "c", "d"]))
    }

    func testCurrentProfileFirstSpaceWinsOverOtherEvidenceAndNeighbour() {
        var remaining = before
        remaining.profiles[0].spaces.remove(at: 1)
        remaining.activeSpaceID = "d"
        XCTAssertEqual(remaining.firstSpace(preferredProfileID: "p")?.id, "a")
    }

    func testEmptyOrMissingCurrentProfileUsesFirstNonemptyProfile() {
        var remaining = before
        remaining.activeSpaceID = nil
        remaining.profiles[0].spaces.removeAll()
        XCTAssertEqual(remaining.firstSpace(preferredProfileID: "p")?.id, "d")
        XCTAssertEqual(remaining.firstSpace(preferredProfileID: "missing")?.id, "d")
        XCTAssertEqual(remaining.firstSpace(preferredProfileID: nil)?.id, "d")
        remaining.profiles[1].spaces.removeAll()
        XCTAssertNil(remaining.firstSpace(preferredProfileID: "p"))
    }

    func testFallbackUsesDisplayedProfileOrderAndMatchesProfileByID() {
        let snapshot = BrowserSnapshot(profiles: [
            BrowserProfile(id: "empty", name: "Profile", spaces: []),
            BrowserProfile(id: "q", name: "Profile", spaces: [BrowserSpace(id: "d", name: "Space")]),
            BrowserProfile(id: "p", name: "Profile", spaces: [BrowserSpace(id: "a", name: "Space")])
        ], activeSpaceID: nil)
        XCTAssertEqual(snapshot.firstSpace(preferredProfileID: "p")?.id, "a")
        XCTAssertEqual(snapshot.firstSpace(preferredProfileID: "empty")?.id, "d")
    }
}
