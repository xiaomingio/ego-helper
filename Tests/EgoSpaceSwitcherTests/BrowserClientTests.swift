// 文件说明: 验证 CLI 通知与命令结果同时输出时的数据读取边界。
import XCTest
@testable import EgoSpaceSwitcher

final class BrowserClientTests: XCTestCase {
    func testReadsSpaceListWithUpdateNotice() throws {
        let output = """
        [ego-browser:notice] Ego Lite update is available (current 0.6.4.23).
        __EGO_SPACE_SWITCHER_RESULT__{"profiles":[{"id":"p","name":"Profile"}],"spaces":[{"id":4,"name":"Space 1","profileId":"p"}]}
        """
        let data = try BrowserClient.decodeOutput(Data(output.utf8))
        let snapshot = try JSONDecoder().decode(NativeSnapshot.self, from: data).snapshot
        XCTAssertEqual(snapshot.profiles.first?.spaces.first?.id, "4")
    }

    func testReadsCommandResultWithDiagnosticsBeforeAndAfter() throws {
        let output = """
        Diagnostic with {braces}
        __EGO_SPACE_SWITCHER_RESULT__{"deletedSpaceIds":[4]}
        [ego-browser:notice] Update available.
        """
        struct Closed: Decodable { let deletedSpaceIds: [Int] }
        let data = try BrowserClient.decodeOutput(Data(output.utf8))
        XCTAssertEqual(try JSONDecoder().decode(Closed.self, from: data).deletedSpaceIds, [4])
    }

    func testMissingCommandResultFails() {
        XCTAssertThrowsError(try BrowserClient.decodeOutput(Data("[ego-browser:notice] Update available.".utf8)))
        XCTAssertThrowsError(try BrowserClient.decodeOutput(Data()))
    }

    func testMalformedCommandResultIsNotReplacedByDiagnosticJSON() throws {
        let output = """
        {"profiles":[],"spaces":[]}
        __EGO_SPACE_SWITCHER_RESULT__invalid
        """
        let data = try BrowserClient.decodeOutput(Data(output.utf8))
        XCTAssertThrowsError(try JSONDecoder().decode(NativeSnapshot.self, from: data))
    }
}
