import CoreGraphics
import Foundation

enum DockEdge: String {
    case left, right

    var inward: CGFloat { self == .left ? 1 : -1 }

    func distance(from start: CGPoint, to end: CGPoint) -> CGFloat {
        let dx = (end.x - start.x) * inward
        return dx > abs(end.y - start.y) ? dx : 0
    }
}

struct DisplayArea {
    let frame: CGRect
    let visible: CGRect

    func constrained(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, frame.minX), frame.maxX.nextDown),
                y: min(max(point.y, frame.minY), frame.maxY.nextDown))
    }

    func floatingRect(size: CGSize, center: CGPoint) -> CGRect {
        let area = visible.insetBy(dx: 6, dy: 6)
        let x = max(area.minX, min(center.x - size.width / 2, area.maxX - size.width))
        let y = max(area.minY, min(center.y - size.height / 2, area.maxY - size.height))
        return CGRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: size)
    }

    func pill(size: CGSize, at center: CGPoint?) -> CGRect {
        let fallback = CGPoint(x: visible.maxX - size.width / 2 - 28, y: visible.midY)
        return floatingRect(size: size, center: center ?? fallback)
    }

    func dockingEdge(for ball: CGRect) -> DockEdge? {
        if ball.minX - visible.minX <= 18 { return .left }
        if visible.maxX - ball.maxX <= 18 { return .right }
        return nil
    }

    func edgeHandle(on edge: DockEdge, y: CGFloat) -> CGRect {
        let height = min(94, visible.height)
        let width: CGFloat = 26
        let x = edge == .left ? visible.minX : visible.maxX - width
        let top = min(visible.maxY - height, max(visible.minY, y - height / 2))
        return CGRect(x: x, y: top.rounded(), width: width, height: height)
    }

    func shortcuts(size: CGSize, nextTo ball: CGRect, avoiding panels: [CGRect]) -> CGRect {
        let dx = ball.width / 2 + size.width / 2 + 10
        let dy = ball.height / 2 + size.height / 2 + 10
        let right = ball.midX < visible.midX ? dx : -dx
        let above = ball.midY < visible.midY ? dy : -dy
        let centers = [
            CGPoint(x: ball.midX + right, y: ball.midY), CGPoint(x: ball.midX - right, y: ball.midY),
            CGPoint(x: ball.midX, y: ball.midY + above), CGPoint(x: ball.midX, y: ball.midY - above)
        ]
        let frames = centers.map { floatingRect(size: size, center: $0) }
        let clear = frames.filter { !$0.intersects(ball) }
        return clear.first { frame in !panels.contains(where: frame.intersects) } ?? clear.first ?? frames[0]
    }
}

extension Array where Element == DisplayArea {
    func nearest(to point: CGPoint) -> DisplayArea? {
        func distance(_ display: DisplayArea) -> CGFloat {
            let nearest = display.constrained(point)
            return hypot(point.x - nearest.x, point.y - nearest.y)
        }
        return first { $0.frame.contains(point) } ?? self.min { distance($0) < distance($1) }
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
