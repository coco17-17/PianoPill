import ApplicationServices
import XCTest
@testable import PianoPill

@MainActor
private final class SimulatedFocus: InputFocusSource {
    let events: AsyncStream<Void>
    let signal: AsyncStream<Void>.Continuation
    var read: () -> InputFocus? = { .editor }
    var removed: (() -> Void)?

    init() {
        (events, signal) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    func install() async {}

    func readChange() async -> InputFocus? { read() }

    func remove() async {
        signal.finish()
        removed?()
    }
}

@MainActor
final class FocusedInputObserverTests: XCTestCase {
    func testMissingEnabledAttributeCanUseWritabilityButAnAccessErrorCannot() throws {
        var unsupported = AXError.attributeUnsupported
        let missing = try XCTUnwrap(AXValueCreate(.axError, &unsupported))
        let state = FocusedInputObserver.enabledState(missing)
        XCTAssertEqual(state, true)
        for writable in [true, false] {
            XCTAssertEqual(FocusedInputObserver.editable(role: kAXTextAreaRole, subrole: nil, enabled: state,
                                                        protected: nil, writable: writable), writable)
        }
        var denied = AXError.apiDisabled
        let failure = try XCTUnwrap(AXValueCreate(.axError, &denied))
        XCTAssertNil(FocusedInputObserver.enabledState(failure))
        XCTAssertNil(FocusedInputObserver.enabledState(NSNull()))
        XCTAssertEqual(FocusedInputObserver.enabledState(false), false)
    }

    func testStartupBaselineSuppressesOnlyTheInitialFieldAndItsDuplicates() {
        var history = InputFocusHistory<Int>(includeCurrent: false)
        XCTAssertNil(history.receive(1))
        XCTAssertNil(history.receive(1))
        XCTAssertEqual(history.receive(2), .editor)
        XCTAssertNil(history.receive(2))
        XCTAssertEqual(history.receive(nil), .inactive)
        XCTAssertNil(history.receive(nil))
        XCTAssertEqual(history.receive(2), .editor)

        var empty = InputFocusHistory<Int>(includeCurrent: false)
        XCTAssertNil(empty.receive(nil))
        XCTAssertEqual(empty.receive(1), .editor)
        var activated = InputFocusHistory<Int>(includeCurrent: true)
        XCTAssertEqual(activated.receive(1), .editor)
        XCTAssertNil(activated.receive(1))
    }

    func testOnlyEnabledUnprotectedWritableFieldsQualify() {
        func editable(_ role: String, subrole: String? = nil, enabled: Bool? = true,
                      protected: Bool? = nil, writable: Bool? = true) -> Bool? {
            FocusedInputObserver.editable(role: role, subrole: subrole, enabled: enabled,
                                          protected: protected, writable: writable)
        }
        for role in [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole] {
            XCTAssertEqual(editable(role), true)
            XCTAssertEqual(editable(role, enabled: false), false)
            XCTAssertEqual(editable(role, enabled: nil), false)
            XCTAssertEqual(editable(role, protected: true), false)
            XCTAssertEqual(editable(role, writable: false), false)
            XCTAssertNil(editable(role, writable: nil))
        }
        XCTAssertEqual(editable(kAXTextFieldRole, subrole: kAXSearchFieldSubrole), true)
        XCTAssertEqual(editable(kAXButtonRole, subrole: kAXSearchFieldSubrole), false)
        for subrole in [kAXSecureTextFieldSubrole, "AXPasswordField"] {
            XCTAssertEqual(editable(kAXTextFieldRole, subrole: subrole), false)
        }
        for role in [kAXButtonRole, kAXStaticTextRole, kAXWindowRole] {
            XCTAssertEqual(editable(role), false)
        }
    }

    func testOnlyTheObservedAppAndIndependentlyAuthorizedSpotlightAreEligible() {
        let front = EventTarget(pid: 100, launchDate: nil)
        let spotlight = EventTarget(pid: 200, launchDate: Date(timeIntervalSince1970: 15))
        var requests = [AccessTarget]()
        func resolve(_ target: EventTarget, _ identifier: String?, allowed: Bool = true) -> InputFocus {
            InputFocus.destination(target, observing: front.pid, bundleID: identifier) {
                requests.append($0)
                return allowed
            }
        }
        XCTAssertEqual(resolve(front, "com.apple.finder"), .editor)
        XCTAssertEqual(resolve(spotlight, "com.apple.Spotlight.helper"), .inactive)
        XCTAssertEqual(resolve(spotlight, nil), .inactive)
        XCTAssertEqual(resolve(EventTarget(pid: getpid(), launchDate: nil), "com.apple.Spotlight"), .inactive)
        XCTAssertTrue(requests.isEmpty)
        XCTAssertEqual(resolve(spotlight, "com.apple.Spotlight", allowed: false), .inactive)
        XCTAssertEqual(resolve(spotlight, "com.apple.Spotlight"), .spotlight(spotlight))
        XCTAssertEqual(requests.map(\.id), ["com.apple.Spotlight", "com.apple.Spotlight"])
    }

    func testSpotlightAndOrdinaryEditorsHaveSeparateFocusHistories() {
        var history = InputFocusHistory<Int>(includeCurrent: false)
        let spotlight = InputFocus.spotlight(EventTarget(pid: 200, launchDate: nil))
        XCTAssertNil(history.receive(1))
        XCTAssertEqual(history.receive(1, as: spotlight), spotlight)
        XCTAssertNil(history.receive(1, as: spotlight))
        XCTAssertEqual(history.receive(nil), .inactive)
        XCTAssertEqual(history.receive(1), .editor)
    }

    func testPollingHandlesTransientFailureAndSearchButtonBecomingEditableWithoutANotification() async {
        let source = SimulatedFocus()
        var reads = 0
        var history = InputFocusHistory<Int>(includeCurrent: false)
        source.read = {
            reads += 1
            switch reads {
            case 1: return nil
            case 2: return history.receive(nil)
            default: return history.receive(1)
            }
        }
        let stopped = expectation(description: "未收到通知时通过复查发现搜索框")
        source.removed = { stopped.fulfill() }
        let observer = FocusedInputObserver(sink: RecordingSink()) { _, _ in source }
        var changes = [InputFocus]()
        observer.onChange = { [weak observer] focus in
            changes.append(focus)
            observer?.stop()
        }
        observer.start(includeCurrent: false)
        await fulfillment(of: [stopped], timeout: 2)
        observer.stop()
        XCTAssertEqual(changes, [.editor])
        XCTAssertEqual(reads, 3)
    }

    func testNoSubscriptionForMissingSelfOrUnauthorizedTarget() {
        let sink = RecordingSink()
        let observer = FocusedInputObserver(sink: sink) { _, _ in
            XCTFail("Unexpected focus subscription")
            return SimulatedFocus()
        }
        sink.pid = nil
        observer.start()
        sink.pid = getpid()
        observer.start()
        sink.pid = 100
        sink.axTrusted = false
        observer.start()
    }

    func testRepeatedStartKeepsBaselineAndReplacingTargetCancelsPendingRead() async {
        let sink = RecordingSink()
        let old = SimulatedFocus()
        let next = SimulatedFocus()
        let released = expectation(description: "旧订阅已撤销")
        let changed = expectation(description: "新目标已聚焦")
        let stopped = expectation(description: "当前订阅已撤销")
        old.removed = { released.fulfill() }
        next.removed = { stopped.fulfill() }
        var flags = [Bool]()
        let observer = FocusedInputObserver(sink: sink) { _, includeCurrent in
            flags.append(includeCurrent)
            return flags.count == 1 ? old : next
        }
        old.read = { [weak observer] in
            sink.launchDate = Date(timeIntervalSince1970: 200)
            observer?.start()
            return .editor
        }
        var changes = [InputFocus]()
        observer.onChange = { changes.append($0); changed.fulfill() }
        observer.start(includeCurrent: false)
        observer.start()
        await fulfillment(of: [released, changed], timeout: 1)
        observer.stop()
        next.signal.yield()
        await fulfillment(of: [stopped], timeout: 1)
        XCTAssertEqual(flags, [false, true])
        XCTAssertEqual(changes, [.editor])
    }

    func testPermissionRevocationDuringReadDiscardsResultAndEndsSubscription() async {
        let sink = RecordingSink()
        let source = SimulatedFocus()
        let stopped = expectation(description: "权限变化后停止观察")
        source.read = {
            sink.axTrusted = false
            return .editor
        }
        source.removed = { stopped.fulfill() }
        let observer = FocusedInputObserver(sink: sink) { _, _ in source }
        observer.onChange = { _ in XCTFail("Unexpected focus event") }
        observer.start()
        await fulfillment(of: [stopped], timeout: 1)
        observer.stop()
    }

    func testLosingPermissionWhileSpotlightIsFocusedClearsTheTargetWithoutANotification() async {
        let sink = RecordingSink()
        let source = SimulatedFocus()
        let spotlight = InputFocus.spotlight(EventTarget(pid: 200, launchDate: nil))
        var reads = 0
        source.read = {
            reads += 1
            return spotlight
        }
        let cleared = expectation(description: "失去授权后清理搜索目标")
        let observer = FocusedInputObserver(sink: sink) { _, _ in source }
        var changes = [InputFocus]()
        observer.onChange = { focus in
            changes.append(focus)
            if focus == spotlight { sink.axTrusted = false }
            if focus == .inactive { cleared.fulfill() }
        }
        observer.start()
        await fulfillment(of: [cleared], timeout: 1)
        observer.stop()
        XCTAssertEqual(changes, [spotlight, .inactive])
        XCTAssertEqual(reads, 1)
    }

    func testFocusTransitionsIgnoreDuplicatesAndQueuedNotificationAfterStop() async {
        let source = SimulatedFocus()
        let stopped = expectation(description: "停止后忽略排队的通知")
        var fields: [Int?] = [1, 1, 2, nil, nil, 3, nil]
        var history = InputFocusHistory<Int>(includeCurrent: true)
        source.read = { [signal = source.signal] in
            guard !fields.isEmpty else { return nil }
            signal.yield()
            return history.receive(fields.removeFirst())
        }
        source.removed = { stopped.fulfill() }
        let observer = FocusedInputObserver(sink: RecordingSink()) { _, _ in source }
        var changes = [InputFocus]()
        observer.onChange = { [weak observer] active in
            changes.append(active)
            if changes.count == 4 { observer?.stop() }
        }
        observer.start()
        await fulfillment(of: [stopped], timeout: 1)
        XCTAssertEqual(changes, [.editor, .editor, .inactive, .editor])
        XCTAssertEqual(fields.count, 1)
    }
}
