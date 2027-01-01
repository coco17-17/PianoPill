import XCTest
@testable import PianoPill

@MainActor
final class SimulatedKeyboards: KeyboardSourceProvider {
    var available: [KeyboardSource]
    var current: KeyboardSource?
    var onChange: (() -> Void)?
    var status: OSStatus = 0
    var acceptsSelection = true
    private(set) var requests: [String] = []

    init(_ sources: [KeyboardSource], current: KeyboardSource? = nil) {
        available = sources
        self.current = current
    }

    func select(id: String) -> OSStatus {
        requests.append(id)
        if status == 0, acceptsSelection { current = available.first { $0.id == id } }
        return status
    }
}

@MainActor
final class InputSourcesTests: XCTestCase {
    private let pinyin = KeyboardSource(id: "com.apple.inputmethod.SCIM.ITABC", name: "拼音", languages: ["zh-Hans"])
    private let abc = KeyboardSource(id: "com.apple.keylayout.ABC", name: "ABC", languages: ["en", "af"])
    private let thirdParty = KeyboardSource(id: "test.input.zh", name: "中文", languages: ["zh-Hant-TW", "en"])
    private let british = KeyboardSource(id: "test.layout.uk", name: "British", languages: ["en-GB"])
    private let other = KeyboardSource(id: "test.layout.fr", name: "Français", languages: ["fr", "en"])

    private func isolatedDefaults() -> UserDefaults {
        let suite = "PianoPill.InputSourcesTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return UserDefaults(suiteName: suite)!
    }

    func testDetectsPrimaryLanguageOfThirdPartyModesAndLayouts() {
        let cantonese = KeyboardSource(id: "test.input.yue", name: "Cantonese", languages: ["yue-Hant"])
        let unknown = KeyboardSource(id: "test.other", name: "", languages: ["", "en"])
        let provider = SimulatedKeyboards([thirdParty, british, cantonese, other, unknown], current: other)
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        XCTAssertEqual(sources.options(for: .chinese), [thirdParty, cantonese])
        XCTAssertEqual(sources.options(for: .english), [british])
        XCTAssertEqual(sources.current, other)
        XCTAssertNil(sources.current?.language)
        XCTAssertEqual(unknown.name, unknown.id)
        XCTAssertTrue(provider.requests.isEmpty)
        XCTAssertNil(sources.select(.chinese))
        XCTAssertNil(sources.select(.english))
        XCTAssertEqual(provider.requests, [thirdParty.id, british.id])
    }

    func testAutomaticChinesePrefersSimplifiedPinyinAndAvoidsDuplicateSwitches() {
        XCTAssertEqual(KeyboardSource(id: pinyin.id, name: "", languages: []).language, .chinese)
        XCTAssertEqual(KeyboardSource(id: abc.id, name: "", languages: []).language, .english)
        let provider = SimulatedKeyboards([thirdParty, british, pinyin, abc], current: thirdParty)
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        XCTAssertNil(sources.select(.chinese))
        XCTAssertEqual(provider.requests, [pinyin.id])
        XCTAssertNil(sources.toggleLanguage())
        XCTAssertEqual(sources.current, abc)
        XCTAssertNil(sources.select(.chinese))
        XCTAssertEqual(sources.current, pinyin)
        XCTAssertNil(sources.select(.chinese))
        XCTAssertEqual(provider.requests, [pinyin.id, abc.id, pinyin.id])
    }

    func testToggleUsesSimplifiedChineseWhenBuiltInPinyinIsUnavailableAndFollowsExternalChanges() {
        let simplified = KeyboardSource(id: "test.hans", name: "简体", languages: ["zh-Hans"])
        let provider = SimulatedKeyboards([thirdParty, simplified, abc], current: abc)
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        XCTAssertNil(sources.toggleLanguage())
        XCTAssertEqual(sources.current, simplified)
        provider.current = abc
        XCTAssertNil(sources.toggleLanguage())
        XCTAssertEqual(sources.current, simplified)
        XCTAssertNil(sources.toggleLanguage())
        XCTAssertEqual(sources.current, abc)
        XCTAssertEqual(provider.requests, [simplified.id, simplified.id, abc.id])
    }

    func testSavingPreferencesNeverSwitchesAndOnlyAcceptsEnabledMatchingIDs() {
        let provider = SimulatedKeyboards([thirdParty, pinyin, abc, british], current: pinyin)
        let defaults = isolatedDefaults()
        let sources = InputSources(provider: provider, defaults: defaults)
        sources.setPreferredID(thirdParty.id, for: .chinese)
        sources.setPreferredID(british.id, for: .english)
        sources.setPreferredID(abc.id, for: .chinese)
        sources.setPreferredID("missing", for: .english)
        let restored = InputSources(provider: provider, defaults: defaults)
        XCTAssertEqual(restored.preferredID(for: .chinese), thirdParty.id)
        XCTAssertEqual(restored.preferredID(for: .english), british.id)
        XCTAssertTrue(provider.requests.isEmpty)
        XCTAssertNil(restored.select(.chinese))
        XCTAssertNil(restored.select(.english))
        restored.setPreferredID("", for: .chinese)
        XCTAssertNil(restored.select(.chinese))
        XCTAssertEqual(provider.requests, [thirdParty.id, british.id, pinyin.id])
    }

    func testFollowsExternalChangesWithoutChangingTheSystem() {
        let provider = SimulatedKeyboards([abc, pinyin], current: abc)
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        var changes = 0
        sources.onChange = { changes += 1 }
        provider.current = pinyin
        provider.onChange?()
        XCTAssertEqual(sources.current, pinyin)
        provider.available = [pinyin, british]
        provider.onChange?()
        provider.onChange?()
        XCTAssertEqual(sources.options(for: .english), [british])
        XCTAssertEqual(changes, 2)
        XCTAssertTrue(provider.requests.isEmpty)
    }

    func testDisabledPreferenceDoesNotSilentlySwitchToAnotherInputMethod() {
        let provider = SimulatedKeyboards([abc, pinyin, thirdParty], current: abc)
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        sources.setPreferredID(thirdParty.id, for: .chinese)
        provider.available = [abc, pinyin]
        XCTAssertTrue(sources.select(.chinese)?.contains("PianoPill") == true)
        XCTAssertEqual(sources.current, abc)
        XCTAssertTrue(provider.requests.isEmpty)
    }

    func testMissingInputSourceGivesSystemSettingsPath() {
        let provider = SimulatedKeyboards([other])
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        for language in InputLanguage.allCases {
            XCTAssertTrue(sources.select(language)?.contains(L10n.text("文字输入", "Text Input")) == true)
        }
        XCTAssertNil(sources.current)
        XCTAssertTrue(provider.requests.isEmpty)
    }

    func testChecksBothReturnStatusAndExactSelectedID() {
        let provider = SimulatedKeyboards([abc, thirdParty, pinyin], current: thirdParty)
        let sources = InputSources(provider: provider, defaults: isolatedDefaults())
        sources.setPreferredID(pinyin.id, for: .chinese)
        provider.status = -50
        XCTAssertTrue(sources.select(.chinese)?.contains(pinyin.name) == true)
        provider.status = 0
        provider.acceptsSelection = false
        XCTAssertTrue(sources.select(.chinese)?.contains(L10n.text("输入法菜单", "Input menu")) == true)
        XCTAssertEqual(sources.current, thirdParty)
        XCTAssertEqual(provider.requests, [pinyin.id, pinyin.id])
    }
}
