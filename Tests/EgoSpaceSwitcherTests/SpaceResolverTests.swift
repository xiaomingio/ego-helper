// 文件说明: 验证当前 Space 按证据优先级匹配，来源缺失可降级，歧义继续降级且无法确定时返回未知。
import XCTest
@testable import EgoSpaceSwitcher

final class SpaceResolverTests: XCTestCase {
    private var snapshot: BrowserSnapshot {
        BrowserSnapshot(profiles: [
            BrowserProfile(id: "p1", name: "Profile 1", spaces: [
                BrowserSpace(id: "1", name: "Work", recentTabTitles: ["New Tab"]),
                BrowserSpace(id: "2", name: "Personal", recentTabTitles: ["New Tab", "Mail"])
            ]),
            BrowserProfile(id: "p2", name: "Profile 2", spaces: [
                BrowserSpace(id: "3", name: "Work", recentTabTitles: ["New Tab"])
            ])
        ], activeSpaceID: nil)
    }

    func testConflictingSourcesRemainUnselected() {
        let evidence = SpaceEvidence(selectedSpaceIDs: ["1"],
                                     spaceButtonName: "Work", profileName: "Profile 1",
                                     selectedTabTitle: "Mail")
        XCTAssertNil(SpaceResolver.resolve(snapshot, evidence: evidence).spaceID)
    }

    func testEachUnavailableSourceFallsThroughToNextSource() {
        var evidence = SpaceEvidence(selectedSpaceIDs: ["1"],
                                     profileName: "Profile 1")
        XCTAssertEqual(SpaceResolver.resolve(snapshot, evidence: evidence).spaceID, "1")
        evidence.selectedSpaceIDs = []
        evidence.spaceButtonName = "Personal"
        XCTAssertEqual(SpaceResolver.resolve(snapshot, evidence: evidence).spaceID, "2")
        evidence.spaceButtonName = nil
        evidence.selectedTabTitle = "Mail"
        XCTAssertEqual(SpaceResolver.resolve(snapshot, evidence: evidence).spaceID, "2")
    }

    func testProfileDisambiguatesNamesAndIdenticalTabsRemainUnselected() {
        XCTAssertEqual(SpaceResolver.resolve(snapshot, evidence: SpaceEvidence(spaceButtonName: "Work", profileName: "Profile 1")).spaceID, "1")
        XCTAssertNil(SpaceResolver.resolve(snapshot, evidence: SpaceEvidence(spaceButtonName: "Work")).spaceID)
        XCTAssertNil(SpaceResolver.resolve(snapshot, evidence: SpaceEvidence(profileName: "Profile 1", selectedTabTitle: "New Tab")).spaceID)
        XCTAssertEqual(SpaceResolver.resolve(snapshot, evidence: SpaceEvidence(profileName: "Profile 2")).spaceID, "3")
        XCTAssertNil(SpaceResolver.resolve(snapshot, evidence: SpaceEvidence()).spaceID)
    }

    func testDuplicateNamesContinueToOtherEvidenceAndRemainUnselectedWithoutUniqueEvidence() {
        var duplicate = snapshot
        duplicate.profiles[0].spaces[1] = BrowserSpace(id: "2", name: "Work", recentTabTitles: ["Mail"])
        XCTAssertEqual(SpaceResolver.resolve(duplicate, evidence: SpaceEvidence(spaceButtonName: "Work", profileName: "Profile 1", selectedTabTitle: "Mail")).spaceID, "2")
        XCTAssertNil(SpaceResolver.resolve(duplicate, evidence: SpaceEvidence(spaceButtonName: "Work", profileName: "Profile 1")).spaceID)
        duplicate.profiles[1] = BrowserProfile(id: "p2", name: "Profile 1", spaces: duplicate.profiles[1].spaces)
        XCTAssertNil(SpaceResolver.resolve(duplicate, evidence: SpaceEvidence(spaceButtonName: "Personal", profileName: "Profile 1")).spaceID)
    }
}
