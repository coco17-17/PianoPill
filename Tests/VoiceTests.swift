import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem
import XCTest
@testable import PianoPill

@MainActor
final class VoiceTests: XCTestCase {
    func testRightModifiersAndFnUseTheirOwnKeyCodeAndFlags() {
        let keys: [(Int, CGEventFlags, Int32)] = [
            (kVK_RightOption, .maskAlternate, NX_DEVICERALTKEYMASK),
            (kVK_RightCommand, .maskCommand, NX_DEVICERCMDKEYMASK),
            (kVK_Function, .maskSecondaryFn, 0)
        ]
        for (code, flag, side) in keys {
            let sink = RecordingSink()
            let dispatcher = sink.makeDispatcher()
            let session = dispatcher.begin()
            XCTAssertTrue(dispatcher.voiceShortcut(keyCode: CGKeyCode(code), flags: [], hold: true, in: session))
            XCTAssertFalse(dispatcher.voiceShortcut(keyCode: CGKeyCode(code), flags: [], hold: true, in: session))
            XCTAssertEqual(sink.codes, [code])
            let expected = flag.union(CGEventFlags(rawValue: UInt64(side)))
            XCTAssertEqual(sink.events.first?.flags, expected)
            sink.hardwareFlags = expected
            dispatcher.end(session)
            dispatcher.cancelAll()
            XCTAssertEqual(sink.codes, [code, code])
            XCTAssertEqual(sink.events.map(\.type), [.flagsChanged, .flagsChanged])
            XCTAssertEqual(sink.events.last?.flags, [])
        }
    }

    func testShortcutTapReleasesInReverseOrderWithoutAX() {
        let sink = RecordingSink()
        sink.axTrusted = false
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        XCTAssertTrue(dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_Space), flags: [.maskControl, .maskAlternate],
                                               hold: false, in: session))
        dispatcher.end(session)
        XCTAssertEqual(sink.codes, [kVK_Control, kVK_Option, kVK_Space, kVK_Space, kVK_Option, kVK_Control])
        XCTAssertEqual(sink.events.map(\.type), [.flagsChanged, .flagsChanged, .keyDown, .keyUp, .flagsChanged, .flagsChanged])
        XCTAssertEqual(sink.events.map { $0.flags.intersection(VoiceModifiers.mask) },
                       [.maskControl, [.maskControl, .maskAlternate], [.maskControl, .maskAlternate],
                        [.maskControl, .maskAlternate], .maskControl, []])
        XCTAssertFalse(dispatcher.isCurrent(session))
        XCTAssertTrue(sink.failures.isEmpty)
    }

    func testPhysicalFlagsAreBorrowedButNeverReleased() {
        let sink = RecordingSink()
        sink.hardwareFlags = .maskAlternate
        sink.hardwareKeys = [CGKeyCode(kVK_RightOption)]
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        XCTAssertTrue(dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_ANSI_Z), flags: .maskAlternate,
                                               hold: true, in: session))
        dispatcher.cancelAll()
        XCTAssertEqual(sink.codes, [kVK_ANSI_Z, kVK_ANSI_Z])
        XCTAssertTrue(sink.events.allSatisfy { $0.flags.contains(.maskAlternate) })
        XCTAssertFalse(dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_RightOption), flags: [],
                                                hold: true, in: dispatcher.begin()))
        dispatcher.perform(.backspace, in: dispatcher.begin())
        XCTAssertEqual(sink.events.count, 2)
    }

    func testPhysicalModifierPressedDuringHoldSurvivesRelease() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_RightOption), flags: [], hold: true, in: session)
        sink.hardwareFlags = [.maskAlternate, .maskCommand]
        sink.hardwareKeys = [CGKeyCode(kVK_Command), CGKeyCode(kVK_Option)]
        dispatcher.end(session)
        XCTAssertEqual(sink.codes, [kVK_RightOption, kVK_RightOption])
        let flags = sink.events.last?.flags ?? []
        XCTAssertTrue(flags.contains([.maskCommand, .maskAlternate]))
        XCTAssertEqual(flags.rawValue & UInt64(NX_DEVICERALTKEYMASK), 0)
        XCTAssertNotEqual(flags.rawValue & UInt64(NX_DEVICELALTKEYMASK), 0)
    }

    func testChangingPhysicalModifiersAbortsIncompleteChord() {
        let sink = RecordingSink()
        sink.hardwareFlags = .maskAlternate
        sink.hardwareKeys = [CGKeyCode(kVK_Option)]
        sink.onPost = { [weak sink] _ in
            sink?.hardwareFlags = []
            sink?.hardwareKeys = []
        }
        let dispatcher = sink.makeDispatcher()
        XCTAssertFalse(dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_Space), flags: [.maskControl, .maskAlternate],
                                                hold: true, in: dispatcher.begin()))
        XCTAssertEqual(sink.codes, [kVK_Control, kVK_Control])
        XCTAssertEqual(sink.events.last?.flags, [])
    }

    func testFocusChangeDuringPressReleasesOnlySentModifiers() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        sink.onPost = { [weak sink] _ in sink?.pid = 201 }
        let session = dispatcher.begin()
        XCTAssertFalse(dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_ANSI_D), flags: .maskSecondaryFn,
                                                hold: true, in: session))
        XCTAssertEqual(sink.codes, [kVK_Function, kVK_Function])
        XCTAssertEqual(sink.events.last?.flags, [])
        XCTAssertFalse(dispatcher.isCurrent(session))
        XCTAssertEqual(sink.failures.count, 1)
    }

    func testEndAfterLostFocusAndNextSessionCannotDoubleRelease() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let held = dispatcher.begin()
        dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_ANSI_Z), flags: .maskAlternate, hold: true, in: held)
        sink.pid = 201
        XCTAssertFalse(dispatcher.isCurrent(held))
        let next = dispatcher.begin()
        dispatcher.end(held)
        dispatcher.perform(.enter, in: next)
        XCTAssertEqual(sink.codes, [kVK_Option, kVK_ANSI_Z, kVK_ANSI_Z, kVK_Option, kVK_Return, kVK_Return])
        XCTAssertEqual(sink.events.last?.flags, [])
    }

    func testTimeoutOrPermissionRevocationReleasesHeldShortcut() async {
        for reason in [VoiceLimit.timeout, .permissionRevoked] {
            let sink = RecordingSink()
            sink.holdLimit = reason
            let released = expectation(description: "已释放语音键")
            let dispatcher = sink.makeDispatcher { _ in released.fulfill() }
            let session = dispatcher.begin()
            dispatcher.voiceShortcut(keyCode: CGKeyCode(kVK_Space), flags: .maskCommand, hold: true, in: session)
            if reason == .permissionRevoked { sink.canPost = false }
            await fulfillment(of: [released], timeout: 1)
            dispatcher.end(session)
            XCTAssertEqual(sink.codes, [kVK_Command, kVK_Space, kVK_Space, kVK_Command])
            XCTAssertEqual(sink.events.last?.flags, [])
            XCTAssertFalse(dispatcher.targets(100))
            XCTAssertEqual(sink.failures.count, 1)
        }
    }

    func testLocalizedMenuNamesExcludeOtherSpeechCommands() {
        for title in ["Edit", "编辑", "編輯"] { XCTAssertTrue(DictationMenu.isEdit(title)) }
        XCTAssertFalse(DictationMenu.isEdit("Editing"))
        for title in ["开始听写…", " 停止听写 ", "啟動聽寫", "Start Dictation...", "Stop Dictation"] {
            XCTAssertTrue(DictationMenu.isDictation(title))
        }
        for title in ["开始朗读", "听写设置", "Stop Speaking", "Start Dictation Settings"] {
            XCTAssertFalse(DictationMenu.isDictation(title))
        }
        for title in ["开始听写…", "Start Dictation...", "啟動聽寫", "音声入力を開始"] {
            XCTAssertEqual(DictationMenu.active(for: title), false)
        }
        for title in ["停止听写", "stop Dictation ", "停止聽寫", "音声入力を停止"] {
            XCTAssertEqual(DictationMenu.active(for: title), true)
        }
        XCTAssertNil(DictationMenu.active(for: "Start Speaking"))
    }

    func testLightWaitsForTheMenuThenFollowsAnExternalStop() async {
        let sink = RecordingSink()
        var readings = [false, true, false]
        sink.isListening = { readings.isEmpty ? nil : readings.removeFirst() }
        let dispatcher = sink.makeDispatcher()
        let finished = expectation(description: "系统结束听写后熄灭")
        var states = [ActionDispatcher.DictationState]()
        dispatcher.onDictationChange = { [weak dispatcher] in
            guard let state = dispatcher?.dictationState else { return }
            states.append(state)
            if state == .idle { finished.fulfill() }
        }
        XCTAssertTrue(dispatcher.startDictation(in: dispatcher.begin()))
        XCTAssertEqual(dispatcher.dictationState, .starting)
        await fulfillment(of: [finished], timeout: 3)
        XCTAssertEqual(states, [.starting, .listening, .idle])
        XCTAssertEqual(sink.stopRequests, [false])
        XCTAssertFalse(dispatcher.targets(100))
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testLostTrustOrFocusDuringConfirmationCannotLightTheMic() async {
        for lostFocus in [true, false] {
            let sink = RecordingSink()
            let dispatcher = sink.makeDispatcher()
            let cancelled = expectation(description: "目标或授权已改变")
            sink.isListening = { [weak sink] in
                if lostFocus { sink?.pid = 201 } else { sink?.axTrusted = false }
                return true
            }
            dispatcher.onDictationChange = { [weak dispatcher] in
                if dispatcher?.dictationState == .idle { cancelled.fulfill() }
                if dispatcher?.dictationState == .listening { XCTFail("Unexpected microphone light") }
            }
            XCTAssertTrue(dispatcher.startDictation(in: dispatcher.begin()))
            await fulfillment(of: [cancelled], timeout: 2)
            XCTAssertEqual(sink.stopRequests, [false])
            XCTAssertTrue(sink.events.isEmpty)
        }
    }

    func testUnknownDictationStatusDoesNotProduceALightOrRetry() async {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let finished = expectation(description: "无法确认听写")
        dispatcher.onDictationChange = { [weak dispatcher] in
            if dispatcher?.dictationState == .idle { finished.fulfill() }
            if dispatcher?.dictationState == .listening { XCTFail("Unexpected microphone light") }
        }
        XCTAssertTrue(dispatcher.startDictation(in: dispatcher.begin()))
        await fulfillment(of: [finished], timeout: 4)
        XCTAssertEqual(sink.stopRequests, [false])
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testDictationCommitsOnceAndDoesNotRequireKeyPostingPermission() async {
        let sink = RecordingSink()
        sink.canPost = false
        let completed = expectation(description: "只请求一次菜单动作")
        sink.onDictation = { completed.fulfill() }
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        XCTAssertTrue(dispatcher.startDictation(in: session))
        XCTAssertFalse(dispatcher.startDictation(in: session))
        dispatcher.end(session)
        XCTAssertTrue(dispatcher.targets(100))
        await fulfillment(of: [completed], timeout: 1)
        XCTAssertEqual(sink.dictationTargets, [100])
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(sink.failures.isEmpty)
    }

    func testDictationRechecksFocusAndAXAfterLookup() async {
        for changeFocus in [true, false] {
            let sink = RecordingSink()
            let rejected = expectation(description: "听写目标失效")
            sink.beforeDictation = { [weak sink] in
                if changeFocus { sink?.pid = 201 } else { sink?.axTrusted = false }
            }
            let dispatcher = sink.makeDispatcher { _ in rejected.fulfill() }
            dispatcher.startDictation(in: dispatcher.begin())
            await fulfillment(of: [rejected], timeout: 1)
            XCTAssertTrue(sink.dictationTargets.isEmpty)
            XCTAssertTrue(sink.events.isEmpty)
        }
    }

    func testUnconfirmedMenuActionNeverRetriesOrFallsBackToTyping() async {
        let sink = RecordingSink()
        let rejected = expectation(description: "听写未确认")
        sink.dictationResult = .unconfirmed
        let dispatcher = sink.makeDispatcher { _ in rejected.fulfill() }
        dispatcher.startDictation(in: dispatcher.begin())
        await fulfillment(of: [rejected], timeout: 1)
        XCTAssertEqual(sink.dictationTargets, [100])
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertEqual(sink.failures.count, 1)
    }

    func testCancellationDuringMenuLookupInvalidatesOnlyThePendingAction() async {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let cancelled = expectation(description: "听写菜单查询中取消")
        sink.beforeDictation = { [weak dispatcher] in
            dispatcher?.cancelAll()
            cancelled.fulfill()
        }
        dispatcher.startDictation(in: dispatcher.begin())
        await fulfillment(of: [cancelled], timeout: 1)
        XCTAssertTrue(sink.dictationTargets.isEmpty)
        XCTAssertTrue(sink.failures.isEmpty)
        dispatcher.perform(.enter, in: dispatcher.begin())
        XCTAssertEqual(sink.codes, [kVK_Return, kVK_Return])
    }

    func testMissingMenuOffersShortcutWithoutPosting() async {
        let sink = RecordingSink()
        let rejected = expectation(description: "听写菜单不可用")
        sink.dictationResult = .unavailable
        let dispatcher = sink.makeDispatcher { _ in rejected.fulfill() }
        dispatcher.startDictation(in: dispatcher.begin())
        await fulfillment(of: [rejected], timeout: 1)
        XCTAssertTrue(sink.dictationTargets.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(sink.failures.first?.contains(L10n.text("快捷键", "shortcut")) == true)
    }

    func testDeniedMenuOpensOnlyDictationGuideEvenAfterSuccessfulPreflight() async {
        let sink = RecordingSink()
        sink.dictationResult = .accessDenied
        let rejected = expectation(description: "Menu access denied")
        let dispatcher = sink.makeDispatcher { _ in rejected.fulfill() }
        XCTAssertTrue(dispatcher.startDictation(in: dispatcher.begin()))
        await fulfillment(of: [rejected], timeout: 1)
        XCTAssertEqual(sink.missingAccess, [.dictation])
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testNoAXRequestsNoMenuAndNoFallbackKey() {
        let sink = RecordingSink()
        sink.axTrusted = false
        let dispatcher = sink.makeDispatcher()
        XCTAssertFalse(dispatcher.startDictation(in: dispatcher.begin()))
        XCTAssertTrue(sink.dictationTargets.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(sink.failures.first?.contains(L10n.text("语音快捷键", "voice shortcut")) == true)
    }
}
