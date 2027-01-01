import XCTest
@testable import PianoPill

final class LocalizationTests: XCTestCase {
    func testVoiceKeyTitlesPreserveShortcutNames() {
        let names = Dictionary(uniqueKeysWithValues: VoiceBinding.keys.map { ($0.name, $0.title) })
        XCTAssertEqual(names["Right Option"], L10n.text("右侧 Option", "Right Option"))
        XCTAssertEqual(names["Right Command"], L10n.text("右侧 Command", "Right Command"))
        XCTAssertEqual(names["Right Control"], L10n.text("右侧 Control", "Right Control"))
        XCTAssertEqual(names["Space"], L10n.text("空格", "Space"))
        XCTAssertEqual(names["D"], "D")
        XCTAssertEqual(names["F12"], "F12")
    }

    func testSystemFollowsFirstSupportedLanguageAndFallsBackToEnglish() {
        let choice = L10n.Language.system
        XCTAssertEqual(choice.resolved(for: ["zh-Hans-CN", "en-US"]), .zhHans)
        XCTAssertEqual(choice.resolved(for: ["en-GB", "zh-Hans"]), .english)
        XCTAssertEqual(choice.resolved(for: ["fr-FR", "zh-Hant-TW"]), .zhHans)
        XCTAssertEqual(choice.resolved(for: ["ja-JP"]), .english)
        XCTAssertEqual(choice.resolved(for: []), .english)
    }

    func testManualSelectionOverridesSystemAndUsesStableIdentifiers() {
        XCTAssertEqual(L10n.Language.english.resolved(for: ["zh-Hans"]), .english)
        XCTAssertEqual(L10n.Language.zhHans.resolved(for: ["en-US"]), .zhHans)
        XCTAssertEqual(L10n.Language.allCases.map(\.id), ["system", "zh-Hans", "en"])
        XCTAssertEqual(PillAction.selectAll.rawValue, "selectAll")
        XCTAssertEqual(PillAction.selectAll.title, L10n.text("全选", "Select All"))
        XCTAssertEqual(HandleSize.medium.title, L10n.text("中", "Medium"))
    }
}
