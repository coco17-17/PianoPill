import ApplicationServices
import XCTest
@testable import PianoPill

@MainActor
private final class SimulatedFocus: InputFocusSource {
    let events: AsyncStream<Void>
    let signal: AsyncStream<Void>.Continuation
    var read: () -> Bool? = { true }
    var removed: (() -> Void)?

    init() {
        (events, signal) = AsyncStream.makeStream()
    }

    func install() async -> Bool {
        signal.yield()
        return true
    }

    func readChange() async -> Bool? { read() }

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
        XCTAssertEqual(history.receive(2), true)
        XCTAssertNil(history.receive(2))
        XCTAssertEqual(history.receive(nil), false)
        XCTAssertNil(history.receive(nil))
        XCTAssertEqual(history.receive(2), true)

        var empty = InputFocusHistory<Int>(includeCurrent: false)
        XCTAssertNil(empty.receive(nil))
        XCTAssertEqual(empty.receive(1), true)
        var activated = InputFocusHistory<Int>(includeCurrent: true)
        XCTAssertEqual(activated.receive(1), true)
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
        for subrole in [kAXSecureTextFieldSubrole, "AXPasswordField"] {
            XCTAssertEqual(editable(kAXTextFieldRole, subrole: subrole), false)
        }
        for role in [kAXButtonRole, kAXStaticTextRole, kAXWindowRole] {
            XCTAssertEqual(editable(role), false)
        }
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
            return true
        }
        var changes = [Bool]()
        observer.onChange = { changes.append($0); changed.fulfill() }
        observer.start(includeCurrent: false)
        observer.start()
        await fulfillment(of: [released, changed], timeout: 1)
        observer.stop()
        next.signal.yield()
        await fulfillment(of: [stopped], timeout: 1)
        XCTAssertEqual(flags, [false, true])
        XCTAssertEqual(changes, [true])
    }

    func testPermissionRevocationDuringReadDiscardsResultAndEndsSubscription() async {
        let sink = RecordingSink()
        let source = SimulatedFocus()
        let stopped = expectation(description: "权限变化后停止观察")
        source.read = { sink.axTrusted = false; return true }
        source.removed = { stopped.fulfill() }
        let observer = FocusedInputObserver(sink: sink) { _, _ in source }
        observer.onChange = { _ in XCTFail("Unexpected focus event") }
        observer.start()
        await fulfillment(of: [stopped], timeout: 1)
        observer.stop()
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
        var changes = [Bool]()
        observer.onChange = { [weak observer] active in
            changes.append(active)
            if changes.count == 4 { observer?.stop() }
        }
        observer.start()
        await fulfillment(of: [stopped], timeout: 1)
        XCTAssertEqual(changes, [true, true, false, true])
        XCTAssertEqual(fields.count, 1)
    }
}
