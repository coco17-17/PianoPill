import CoreGraphics
import Foundation

enum DockEdge: String {
    case left, right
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

    func nearestEdge(to point: CGPoint) -> DockEdge {
        point.x < visible.midX ? .left : .right
    }

    func edgeHandle(on edge: DockEdge, y: CGFloat, size: CGSize) -> CGRect {
        let height = min(size.height, visible.height)
        let width = min(size.width, visible.width)
        let x = edge == .left ? visible.minX : visible.maxX - width
        let bottom = min(visible.maxY - height, max(visible.minY, (y - height / 2).rounded()))
        return CGRect(x: x, y: bottom, width: width, height: height)
    }

    func shortcuts(size: CGSize, nextTo handle: CGRect, avoiding panels: [CGRect]) -> CGRect {
        let dx = handle.width / 2 + size.width / 2 + 10
        let dy = handle.height / 2 + size.height / 2 + 10
        let right = handle.midX < visible.midX ? dx : -dx
        let above = handle.midY < visible.midY ? dy : -dy
        let centers = [
            CGPoint(x: handle.midX + right, y: handle.midY), CGPoint(x: handle.midX - right, y: handle.midY),
            CGPoint(x: handle.midX, y: handle.midY + above), CGPoint(x: handle.midX, y: handle.midY - above)
        ]
        let frames = centers.map { floatingRect(size: size, center: $0) }
        let clear = frames.filter { !$0.intersects(handle) }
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
