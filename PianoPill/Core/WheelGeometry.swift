import CoreGraphics
import Foundation

enum WheelSlot: Hashable {
    case inner(Int)
    case outer(Int)

    static let all = (0..<8).map(Self.inner) + (0..<16).map(Self.outer)

    fileprivate var storageKey: String {
        switch self {
        case .inner(let index): return "inner.\(index)"
        case .outer(let index): return "outer.\(index)"
        }
    }

    fileprivate var index: Int {
        switch self {
        case .inner(let index), .outer(let index): return index
        }
    }

    fileprivate var isOuter: Bool {
        if case .outer = self { return true }
        return false
    }
}

struct WheelLayout: Equatable {
    private static let defaults: [WheelSlot: PillAction] = [
        .inner(0): .copy, .inner(1): .redo, .inner(4): .paste,
        .inner(6): .undo, .inner(7): .selectAll,
        .outer(0): .keyboard, .outer(4): .enter,
        .outer(6): .backspace, .outer(15): .lineEnd
    ]

    private let actions: [WheelSlot: PillAction]
    let visibleSlots: [WheelSlot]

    init(saved: [String: String]? = nil) {
        let restored = Dictionary(uniqueKeysWithValues: WheelSlot.all.compactMap { slot -> (WheelSlot, PillAction)? in
            guard let value = saved?[slot.storageKey], let action = PillAction(rawValue: value) else { return nil }
            return (slot, action)
        })
        let valid = restored.count == Self.defaults.count && Set(restored.values) == Set(Self.defaults.values)
        let mapping = valid ? restored : Self.defaults
        actions = mapping
        visibleSlots = WheelSlot.all.filter { mapping[$0] != nil }
    }

    var saved: [String: String] {
        Dictionary(uniqueKeysWithValues: actions.map { ($0.key.storageKey, $0.value.rawValue) })
    }

    subscript(_ slot: WheelSlot) -> PillAction? {
        actions[slot]
    }
}

struct WheelGeometry {
    static let diameter: CGFloat = 366
    static let buttonRadius: CGFloat = 26
    static let cancelRadius: CGFloat = 24
    static let ringBoundary: CGFloat = 114
    let frame: CGRect

    var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }

    init(anchor: CGPoint, visibleFrame: CGRect) {
        let inset = Self.diameter / 2 + 6
        func clamped(_ value: CGFloat, from minEdge: CGFloat, to maxEdge: CGFloat) -> CGFloat {
            guard maxEdge - minEdge >= inset * 2 else { return (maxEdge + minEdge) / 2 }
            return min(max(value, minEdge + inset), maxEdge - inset)
        }
        let x = clamped(anchor.x, from: visibleFrame.minX, to: visibleFrame.maxX)
        let y = clamped(anchor.y, from: visibleFrame.minY, to: visibleFrame.maxY)
        frame = CGRect(x: x - Self.diameter / 2, y: y - Self.diameter / 2,
                       width: Self.diameter, height: Self.diameter)
    }

    func buttonCenter(_ slot: WheelSlot) -> CGPoint {
        let angle = CGFloat(slot.index) * 2 * .pi / (slot.isOuter ? 16 : 8)
        let radius: CGFloat = slot.isOuter ? 148 : 83
        return CGPoint(x: center.x + radius * sin(angle), y: center.y + radius * cos(angle))
    }

    func slot(at point: CGPoint, previous: WheelSlot? = nil,
              visibleSlots: [WheelSlot] = WheelSlot.all) -> WheelSlot? {
        let x = point.x - center.x
        let y = point.y - center.y
        let distance = hypot(x, y)
        guard (Self.cancelRadius...212).contains(distance) else { return nil }

        for slot in visibleSlots {
            let target = buttonCenter(slot)
            if hypot(point.x - target.x, point.y - target.y) <= Self.buttonRadius { return slot }
        }

        let outer: Bool
        switch previous {
        case .inner: outer = distance > 122
        case .outer: outer = distance > 106
        case nil: outer = distance > Self.ringBoundary
        }

        // AppKit 的 Y 轴向上. 交换 atan2 参数使正上方为 0, 顺时针递增.
        let count = outer ? 16 : 8
        let angle = atan2(x, y)
        let sector = (angle < 0 ? angle + 2 * .pi : angle) * CGFloat(count) / (2 * .pi)
        if let previous, previous.isOuter == outer {
            let delta = abs(sector - CGFloat(previous.index))
            if min(delta, CGFloat(count) - delta) <= 0.58 { return previous }
        }
        let index = Int(sector.rounded()) % count
        return outer ? .outer(index) : .inner(index)
    }
}
