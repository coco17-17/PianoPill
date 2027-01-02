import AppKit
import Carbon.HIToolbox
import XCTest
@testable import PianoPill

@MainActor
final class RecordingSink: EventSink {
    var pid: pid_t? = 100
    var launchDate: Date?
    var canPost = true
    var axTrusted = true
    var hardwareFlags: CGEventFlags = []
    var hardwareKeys: Set<CGKeyCode> = []
    var onPost: ((CGEvent) -> Void)?
    var holdLimit: VoiceLimit = .cancelled
    var dictationResult: DictationResult = .pressed
    var beforeDictation: (() -> Void)?
    var onDictation: (() -> Void)?
    var isListening: (() -> Bool?) = { nil }
    private(set) var dictationTargets: [pid_t] = []
    private(set) var stopRequests: [Bool] = []
    private(set) var events: [CGEvent] = []
    private(set) var failures: [String] = []
    private(set) var missingAccess: [AccessKind] = []

    var frontmost: EventTarget? {
        pid.map { EventTarget(pid: $0, launchDate: launchDate) }
    }

    var codes: [Int] {
        events.map { Int($0.getIntegerValueField(.keyboardEventKeycode)) }
    }

    func makeDispatcher(onFailure: @escaping (String) -> Void = { _ in }) -> ActionDispatcher {
        ActionDispatcher(sink: self) { failure in
            if case .access(let kind) = failure { self.missingAccess.append(kind) }
            self.failures.append(failure.message)
            onFailure(failure.message)
        }
    }

    func isKeyDown(_ code: CGKeyCode) -> Bool { hardwareKeys.contains(code) }

    func post(_ event: CGEvent) {
        events.append(event)
        onPost?(event)
    }

    func waitForVoiceLimit() async -> VoiceLimit {
        holdLimit
    }

    func dictationActive(pid: pid_t) async -> Bool? { isListening() }

    func startDictation(pid: pid_t, stopping: Bool, authorize: @escaping @MainActor @Sendable () -> Bool) async -> DictationResult {
        beforeDictation?()
        guard dictationResult != .unavailable else { return .unavailable }
        guard authorize() else { return .invalidated }
        dictationTargets.append(pid)
        stopRequests.append(stopping)
        onDictation?()
        return dictationResult
    }
}

@MainActor
final class DispatcherTests: XCTestCase {
    func testEditCommandsGenerateExactlyOneBalancedPairPerGesture() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let cases: [(PillAction, Int, CGEventFlags)] = [
            (.selectAll, kVK_ANSI_A, .maskCommand),
            (.copy, kVK_ANSI_C, .maskCommand),
            (.lineEnd, kVK_RightArrow, .maskCommand),
            (.paste, kVK_ANSI_V, .maskCommand),
            (.undo, kVK_ANSI_Z, .maskCommand),
            (.redo, kVK_ANSI_Z, [.maskShift, .maskCommand]),
            (.enter, kVK_Return, []),
            (.backspace, kVK_Delete, [])
        ]
        for (index, item) in cases.enumerated() {
            let (action, code, flags) = item
            let session = dispatcher.begin()
            dispatcher.perform(action, in: session)
            dispatcher.perform(action, in: session)
            dispatcher.end(session)
            XCTAssertEqual(sink.events.count, (index + 1) * 2)
            XCTAssertEqual(sink.events.suffix(2).map(\.type), [.keyDown, .keyUp])
            for event in sink.events.suffix(2) {
                XCTAssertEqual(event.getIntegerValueField(.keyboardEventKeycode), Int64(code))
                XCTAssertEqual(event.flags, event.type == .keyDown ? flags : [])
            }
        }
        dispatcher.perform(.keyboard, in: dispatcher.begin())
        XCTAssertEqual(sink.events.count, 16)
        XCTAssertTrue(sink.failures.isEmpty)
    }

    func testBackspaceChecksTargetAndRejectsAdjacentActionsAndLateTicks() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: session, repeating: true)
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: session, repeating: true)
        dispatcher.perform(.paste, in: session)
        XCTAssertTrue(dispatcher.targets(100))
        sink.pid = 101
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: session, repeating: true)
        sink.pid = 100
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: session, repeating: true)
        XCTAssertFalse(dispatcher.isCurrent(session))
        let next = dispatcher.begin()
        dispatcher.end(next)
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: next, repeating: true)
        XCTAssertEqual(sink.events.map(\.type), [.keyDown, .keyUp, .keyDown, .keyUp])
        XCTAssertEqual(sink.failures.count, 1)
    }

    func testExpiredSessionOrReusedPIDCannotSend() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let stale = dispatcher.begin()
        let current = dispatcher.begin()
        dispatcher.perform(.copy, in: stale)
        dispatcher.end(stale)
        XCTAssertTrue(dispatcher.isCurrent(current))
        sink.launchDate = Date(timeIntervalSince1970: 1000)
        dispatcher.perform(.copy, in: current)
        sink.pid = nil
        dispatcher.perform(.paste, in: dispatcher.begin())
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertEqual(sink.failures.count, 2)
    }

    func testMissingPermissionCancelsAndProvidesRecovery() {
        let sink = RecordingSink()
        sink.canPost = false
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        XCTAssertTrue(dispatcher.isCurrent(session))
        XCTAssertTrue(sink.failures.isEmpty)
        dispatcher.perform(.undo, in: session)
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_ANSI_F), in: dispatcher.begin())
        sink.canPost = true
        dispatcher.perform(.undo, in: session)
        XCTAssertEqual(sink.failures.count, 2)
        XCTAssertTrue(sink.failures.allSatisfy {
            $0.contains(L10n.text("设置", "Settings")) && $0.contains(L10n.text("授权", "allow"))
        })
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testVirtualKeysKeepPinyinAndCandidateSelectionAsKeyCodes() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let keys = [kVK_ANSI_N, kVK_ANSI_I, kVK_ANSI_H, kVK_ANSI_A, kVK_ANSI_O, kVK_ANSI_1, kVK_Space]
        for code in keys {
            let session = dispatcher.begin()
            XCTAssertTrue(dispatcher.sendKey(keyCode: CGKeyCode(code), in: session))
            XCTAssertFalse(dispatcher.sendKey(keyCode: CGKeyCode(code), in: session))
        }
        XCTAssertEqual(sink.codes, keys.flatMap { [$0, $0] })
        XCTAssertTrue(sink.events.allSatisfy { $0.flags.isEmpty })
        XCTAssertTrue(sink.failures.isEmpty)
    }

    func testSpaceDragRepeatsDirectionsAndDoesNotCommitSpace() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        let arrows = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow]
        for arrow in arrows {
            XCTAssertTrue(dispatcher.sendKey(keyCode: CGKeyCode(arrow), flags: .maskShift, in: session, repeating: true))
        }
        XCTAssertFalse(dispatcher.sendKey(keyCode: CGKeyCode(kVK_Space), in: session))
        dispatcher.end(session)
        XCTAssertEqual(sink.codes, arrows.flatMap { [$0, $0] })
        XCTAssertEqual(sink.events.map(\.flags), arrows.flatMap { _ in [CGEventFlags.maskShift, []] })
    }

    func testModifiedDeleteAndOrdinaryLettersNeverRepeat() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        let session = dispatcher.begin()
        XCTAssertFalse(dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), flags: .maskCommand,
                                          in: session, repeating: true))
        XCTAssertFalse(dispatcher.sendKey(keyCode: CGKeyCode(kVK_ANSI_Z), in: session, repeating: true))
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testCancellationDuringPressReleasesExactlyOnce() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        sink.onPost = { [weak dispatcher, weak sink] event in
            if event.type == .keyDown {
                sink?.canPost = false
                dispatcher?.cancelAll()
            }
        }
        dispatcher.perform(.redo, in: dispatcher.begin())
        dispatcher.cancelAll()
        XCTAssertEqual(sink.events.map(\.type), [.keyDown, .keyUp])
        XCTAssertFalse(dispatcher.targets(100))
    }

    func testPhysicalKeyCannotBePressedOrReleasedByThePill() {
        let sink = RecordingSink()
        sink.hardwareKeys = [CGKeyCode(kVK_Delete)]
        let dispatcher = sink.makeDispatcher()
        dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: dispatcher.begin())
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertEqual(sink.failures.count, 1)
    }

    func testShiftedColonDoesNotBlockFollowingSlashesWhenHIDReflectsPostedFlags() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        sink.onPost = { [weak sink] event in
            sink?.hardwareFlags = event.flags
            sink?.hardwareKeys = event.flags.contains(.maskShift) ? [CGKeyCode(kVK_Shift)] : []
        }
        XCTAssertTrue(dispatcher.sendKey(keyCode: CGKeyCode(kVK_ANSI_Semicolon),
                                         flags: .maskShift, in: dispatcher.begin()))
        XCTAssertEqual(sink.events.map(\.flags), [.maskShift, []])
        for _ in 0..<2 {
            XCTAssertTrue(dispatcher.sendKey(keyCode: CGKeyCode(kVK_ANSI_Slash), in: dispatcher.begin()))
        }
        XCTAssertTrue(sink.failures.isEmpty)
        XCTAssertTrue(sink.hardwareKeys.isEmpty)
    }

    func testPhysicalShiftStaysHeldAndStillBlocksConflictingInput() {
        let sink = RecordingSink()
        let dispatcher = sink.makeDispatcher()
        sink.hardwareFlags = [.maskShift, .maskAlphaShift]
        sink.hardwareKeys = [CGKeyCode(kVK_RightShift)]
        XCTAssertTrue(dispatcher.sendKey(keyCode: CGKeyCode(kVK_ANSI_A),
                                         flags: [.maskShift, .maskCommand], in: dispatcher.begin()))
        let released = sink.events.last?.flags ?? []
        XCTAssertTrue(released.contains([.maskShift, .maskAlphaShift]))
        XCTAssertFalse(released.contains(.maskCommand))
        XCTAssertFalse(dispatcher.sendKey(keyCode: CGKeyCode(kVK_ANSI_B), in: dispatcher.begin()))
        XCTAssertEqual(sink.events.count, 2)
        XCTAssertEqual(sink.failures.count, 1)
    }
}
