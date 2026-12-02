// 文件说明: 验证系统语言选择、用户覆盖保存及包含用户名称的双语格式化。
import Foundation
import XCTest
@testable import EgoSpaceSwitcher

final class LocalizationTests: XCTestCase {
    func testSimplifiedAndTraditionalChineseUseChinese() {
        for system in ["zh", "zh-Hans", "zh-Hant-TW", "zh-CN", "zh_HK"] {
            XCTAssertEqual(AppLanguage.resolve(saved: nil, preferredLanguages: [system]), .chinese)
        }
    }

    func testFirstPreferredLanguageDeterminesDefault() {
        for preferred in [["en-US", "zh-Hans"], ["ja-JP"], []] {
            XCTAssertEqual(AppLanguage.resolve(saved: nil, preferredLanguages: preferred), .english)
        }
        XCTAssertEqual(AppLanguage.resolve(saved: "invalid", preferredLanguages: ["zh-Hant"]), .chinese)
    }

    func testSavedChoiceOverridesSystemAfterReload() throws {
        let suite = "LocalizationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        AppLanguage.english.save(in: defaults)
        XCTAssertEqual(AppLanguage.current(defaults: defaults), .english)
        XCTAssertEqual(AppLanguage.resolve(saved: defaults.string(forKey: "language"), preferredLanguages: ["zh-Hant"]), .english)
        AppLanguage.chinese.save(in: defaults)
        XCTAssertEqual(AppLanguage.resolve(saved: defaults.string(forKey: "language"), preferredLanguages: ["en-US"]), .chinese)
    }

    func testTranslationPreservesUserNamesAndFormatsMultipleArguments() {
        let name = "Work (100%) 工作"
        XCTAssertEqual(L10n.text("在 \(name) 中新建 Space", language: .english), "New Space in Work (100%) 工作")
        XCTAssertEqual(L10n.text("在 \(name) 中新建 Space", language: .chinese), "在 Work (100%) 工作 中新建 Space")
        XCTAssertEqual(L10n.text("宽度 \(175) pt", language: .english), "Width 175 pt")
        XCTAssertEqual(L10n.text("已关闭 \(2) 个 Space，还有 \(1) 个未关闭，可能有任务正在运行。请稍后重试。", language: .english),
                       "Closed 2 Spaces. 1 could not be closed and may have running tasks. Try again later.")
        XCTAssertEqual(L10n.text("Agent 控制", language: .english), "Agent Controlled")
        XCTAssertEqual(L10n.text("人工接管", language: .english), "Handed Off to User")
        XCTAssertEqual(L10n.text("开机启动", language: .english), "Launch at Login")
    }
}
