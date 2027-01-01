import Foundation

struct WheelGesture {
    enum Mode { case pending, wheel, drag }

    let geometry: WheelGeometry
    let layout: WheelLayout
    private let start: CGPoint
    private let startTime: TimeInterval
    private var active = true
    private var didRepeat = false
    private var repeatDeadline: TimeInterval?
    private(set) var mode = Mode.pending
    private(set) var selection: WheelSlot?
    private(set) var nextRepeatTime: TimeInterval?

    var action: PillAction? { selection.flatMap { layout[$0] } }

    init(start: CGPoint, at time: TimeInterval, geometry: WheelGeometry, layout: WheelLayout = WheelLayout()) {
        self.start = start
        startTime = time
        self.geometry = geometry
        self.layout = layout
    }

    mutating func move(to point: CGPoint, at time: TimeInterval) {
        guard active else { return }
        if mode == .pending {
            guard hypot(point.x - start.x, point.y - start.y) >= 8 else { return }
            mode = time < startTime + 0.5 ? .wheel : .drag
        }
        guard mode == .wheel else { return }
        if let repeatDeadline, time >= repeatDeadline {
            cancel()
            return
        }
        let slot = geometry.slot(at: point, previous: selection, visibleSlots: layout.visibleSlots)
        guard slot != selection else { return }
        if didRepeat {
            cancel()
            return
        }
        selection = slot
        nextRepeatTime = action == .backspace ? time + 0.380 : nil
        repeatDeadline = action == .backspace ? time + 12 : nil
    }

    mutating func repeatIfDue(at time: TimeInterval) -> PillAction? {
        guard active, let due = nextRepeatTime, let repeatDeadline, time >= due else { return nil }
        guard time < repeatDeadline else {
            cancel()
            return nil
        }
        didRepeat = true
        // 主线程迟到时只发一次, 不补发已错过的间隔.
        nextRepeatTime = min(time + 0.095, repeatDeadline)
        return .backspace
    }

    mutating func end(at point: CGPoint, time: TimeInterval) -> PillAction? {
        defer { cancel() }
        guard active, mode == .wheel else { return nil }
        move(to: point, at: time)
        return didRepeat ? nil : action
    }

    mutating func cancel() {
        active = false
        selection = nil
        nextRepeatTime = nil
        repeatDeadline = nil
    }
}
