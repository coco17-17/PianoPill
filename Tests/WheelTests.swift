import CoreGraphics
import XCTest
@testable import PianoPill

final class WheelTests: XCTestCase {
    private let geometry = WheelGeometry(
        anchor: .zero, visibleFrame: CGRect(x: -900, y: -500, width: 1800, height: 1000)
    )

    func testActionPositionsAndStorage() {
        let layout = WheelLayout()
        XCTAssertEqual(layout.visibleSlots.count, 9)
        XCTAssertEqual(layout[.inner(0)], .copy)
        XCTAssertEqual(layout[.inner(1)], .redo)
        XCTAssertEqual(layout[.inner(4)], .paste)
        XCTAssertEqual(layout[.inner(6)], .undo)
        XCTAssertEqual(layout[.inner(7)], .selectAll)
        XCTAssertEqual(layout[.outer(0)], .keyboard)
        XCTAssertEqual(layout[.outer(4)], .enter)
        XCTAssertEqual(layout[.outer(6)], .backspace)
        XCTAssertEqual(layout[.outer(15)], .lineEnd)
        XCTAssertEqual(WheelLayout(saved: layout.saved), layout)
        var mapping = layout.saved
        mapping["inner.0"] = "paste"
        mapping["inner.4"] = "copy"
        XCTAssertEqual(WheelLayout(saved: mapping).saved, mapping)
        mapping["inner.4"] = "invalid"
        XCTAssertEqual(WheelLayout(saved: mapping), layout)
    }

    func testClockwiseAnglesUseAppKitCoordinatesAndLogicalPoints() {
        XCTAssertEqual(geometry.buttonCenter(.inner(0)), CGPoint(x: 0, y: 83))
        XCTAssertEqual(geometry.buttonCenter(.outer(4)).x, 148, accuracy: 0.001)
        XCTAssertEqual(geometry.buttonCenter(.inner(4)).y, -83, accuracy: 0.001)
        XCTAssertEqual(geometry.buttonCenter(.inner(6)).x, -83, accuracy: 0.001)
        XCTAssertEqual(geometry.slot(at: CGPoint(x: -59, y: 59)), .inner(7))
        XCTAssertEqual(geometry.slot(at: CGPoint(x: -57, y: 137)), .outer(15))
        XCTAssertEqual(geometry.slot(at: CGPoint(x: 57, y: 137)), .outer(1))
    }

    func testAllButtonCentersHitAfterClampingAtEveryCorner() {
        let screen = CGRect(x: -1600, y: 40, width: 1600, height: 900)
        XCTAssertEqual(WheelSlot.all.count, 24)
        for x in [screen.minX, screen.maxX] {
            for y in [screen.minY, screen.maxY] {
                let anchor = CGPoint(x: x, y: y)
                let wheel = WheelGeometry(anchor: anchor, visibleFrame: screen)
                XCTAssertEqual(wheel.frame.size, CGSize(width: 366, height: 366))
                XCTAssertTrue(screen.insetBy(dx: 6, dy: 6).contains(wheel.frame))
                XCTAssertEqual(abs(wheel.center.x - x), 189)
                XCTAssertEqual(abs(wheel.center.y - y), 189)
                for slot in WheelSlot.all {
                    let point = wheel.buttonCenter(slot)
                    XCTAssertEqual(wheel.slot(at: point), slot)
                    var gesture = WheelGesture(start: anchor, at: 1, geometry: wheel)
                    gesture.move(to: point, at: 1.1)
                    XCTAssertEqual(gesture.end(at: point, time: 1.2), gesture.layout[slot])
                }
            }
        }
    }

    func testRingHysteresisOutsideButtonsAndCancellationRadii() {
        func slot(_ radius: CGFloat, previous: WheelSlot? = nil) -> WheelSlot? {
            geometry.slot(at: CGPoint(x: 0, y: radius), previous: previous, visibleSlots: [])
        }
        XCTAssertNil(slot(23))
        XCTAssertEqual(slot(24), .inner(0))
        XCTAssertEqual(slot(114), .inner(0))
        XCTAssertEqual(slot(115), .outer(0))
        XCTAssertEqual(slot(122, previous: .inner(0)), .inner(0))
        XCTAssertEqual(slot(123, previous: .inner(0)), .outer(0))
        XCTAssertEqual(slot(107, previous: .outer(0)), .outer(0))
        XCTAssertEqual(slot(106, previous: .outer(0)), .inner(0))
        XCTAssertEqual(slot(212), .outer(0))
        XCTAssertNil(slot(213))
    }

    func testVisibleButtonsTakePriorityAndSectorRetentionWrapsAtNorth() {
        let buttonEdge = CGPoint(x: 0, y: 109)
        XCTAssertEqual(geometry.slot(at: buttonEdge, previous: .outer(0)), .inner(0))
        XCTAssertEqual(geometry.slot(at: buttonEdge, previous: .outer(0), visibleSlots: [.outer(0)]), .outer(0))
        func sector(_ position: CGFloat) -> WheelSlot? {
            let angle = position * .pi / 4
            return geometry.slot(at: CGPoint(x: 45 * sin(angle), y: 45 * cos(angle)), previous: .inner(0))
        }
        XCTAssertEqual(sector(0.57), .inner(0))
        XCTAssertEqual(sector(0.59), .inner(1))
        XCTAssertEqual(sector(-0.57), .inner(0))
        XCTAssertEqual(sector(-0.59), .inner(7))
    }

    func testFirstThresholdCrossingLocksMode() {
        var quick = WheelGesture(start: .zero, at: 0, geometry: geometry)
        quick.move(to: CGPoint(x: 7, y: 0), at: 0.49)
        XCTAssertEqual(quick.mode, .pending)
        var slow = quick
        let crossing = CGPoint(x: 8, y: 0)
        quick.move(to: crossing, at: 0.499)
        slow.move(to: crossing, at: 0.5)
        let copy = geometry.buttonCenter(.inner(0))
        quick.move(to: copy, at: 1)
        slow.move(to: copy, at: 1)
        XCTAssertEqual(quick.mode, .wheel)
        XCTAssertEqual(slow.mode, .drag)
        XCTAssertNil(slow.end(at: copy, time: 2))
        XCTAssertEqual(quick.end(at: copy, time: 2), .copy)
        XCTAssertNil(quick.end(at: copy, time: 2))
    }

    func testLiftingInsideHubOutsideWheelOrOnHiddenSlotDoesNothing() {
        for end in [CGPoint.zero, CGPoint(x: 0, y: 213), geometry.buttonCenter(.inner(2))] {
            var gesture = WheelGesture(start: .zero, at: 0, geometry: geometry)
            gesture.move(to: geometry.buttonCenter(.inner(0)), at: 0.1)
            XCTAssertEqual(gesture.action, .copy)
            XCTAssertNil(gesture.end(at: end, time: 0.2))
        }
    }

    func testBackspaceRepeatsWithoutCatchUpOrExtraRelease() {
        let key = geometry.buttonCenter(.outer(6))
        var gesture = WheelGesture(start: .zero, at: 0, geometry: geometry)
        gesture.move(to: key, at: 0)
        var short = gesture
        XCTAssertEqual(short.end(at: key, time: 0.379), .backspace)
        XCTAssertNil(short.repeatIfDue(at: 0.38))
        XCTAssertNil(gesture.repeatIfDue(at: 0.379))
        XCTAssertEqual(gesture.repeatIfDue(at: 0.38), .backspace)
        XCTAssertNil(gesture.repeatIfDue(at: 0.474))
        XCTAssertEqual(gesture.repeatIfDue(at: 0.475), .backspace)
        XCTAssertEqual(gesture.repeatIfDue(at: 2), .backspace)
        XCTAssertNil(gesture.repeatIfDue(at: 2))
        XCTAssertNil(gesture.end(at: key, time: 2.03))
        XCTAssertNil(gesture.repeatIfDue(at: 3))
    }

    func testCancellationTimeoutAndLeavingAfterRepeatAreTerminal() {
        let key = geometry.buttonCenter(.outer(6))
        let adjacent = geometry.buttonCenter(.outer(4))
        var gesture = WheelGesture(start: .zero, at: 0, geometry: geometry)
        gesture.move(to: key, at: 0)
        var cancelled = gesture
        cancelled.cancel()
        XCTAssertNil(cancelled.repeatIfDue(at: 0.5))
        XCTAssertNil(cancelled.end(at: key, time: 0.6))
        XCTAssertEqual(gesture.repeatIfDue(at: 0.38), .backspace)
        var timedOut = gesture
        XCTAssertEqual(timedOut.repeatIfDue(at: 11.999), .backspace)
        XCTAssertNil(timedOut.repeatIfDue(at: 12))
        XCTAssertNil(timedOut.nextRepeatTime)
        XCTAssertNil(timedOut.end(at: key, time: 12.1))
        gesture.move(to: adjacent, at: 0.4)
        XCTAssertNil(gesture.action)
        XCTAssertNil(gesture.repeatIfDue(at: 0.5))
        XCTAssertNil(gesture.end(at: adjacent, time: 0.6))
    }

    func testLeavingBackspaceBeforeFirstRepeatResetsDwellTime() {
        let key = geometry.buttonCenter(.outer(6))
        var gesture = WheelGesture(start: .zero, at: 0, geometry: geometry)
        gesture.move(to: key, at: 0)
        gesture.move(to: geometry.center, at: 0.2)
        XCTAssertNil(gesture.nextRepeatTime)
        gesture.move(to: key, at: 0.3)
        XCTAssertNil(gesture.repeatIfDue(at: 0.38))
        XCTAssertNil(gesture.repeatIfDue(at: 0.679))
        XCTAssertEqual(gesture.repeatIfDue(at: 0.68), .backspace)
        gesture.cancel()
        XCTAssertNil(gesture.repeatIfDue(at: 0.8))
        XCTAssertNil(gesture.end(at: key, time: 1))
    }
}
