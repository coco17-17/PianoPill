import AppKit

@MainActor
final class WheelView: NSView {
    private var gesture: WheelGesture?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(_ current: WheelGesture) {
        guard gesture?.selection != current.selection || gesture?.layout != current.layout else { return }
        gesture = current
        refreshLanguage()
    }

    func refreshLanguage() {
        setAccessibilityLabel(gesture?.action?.title ?? L10n.text("取消", "Cancel"))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let gesture else { return }
        let geometry = gesture.geometry
        let center = bounds.center
        let hintWidth: CGFloat = L10n.isChinese ? 48 : 84
        let hintRect = CGRect(x: center.x - hintWidth / 2, y: center.y - 45, width: hintWidth, height: 16)
        func localCenter(_ slot: WheelSlot) -> CGPoint {
            let point = geometry.buttonCenter(slot)
            return CGPoint(x: point.x - geometry.frame.minX, y: point.y - geometry.frame.minY)
        }

        Ink.surface(bounds, radius: bounds.width / 2)
        NSColor.white.withAlphaComponent(0.08).setStroke()
        Ink.dot(center, radius: WheelGeometry.ringBoundary).stroke()

        if let selection = gesture.selection, gesture.action != nil {
            NSGraphicsContext.saveGraphicsState()
            let mask = NSBezierPath(rect: bounds)
            mask.append(NSBezierPath(rect: hintRect))
            mask.windingRule = .evenOdd
            mask.addClip()
            let line = NSBezierPath()
            line.move(to: center)
            line.line(to: localCenter(selection))
            line.lineWidth = 2
            Ink.mint.withAlphaComponent(0.50).setStroke()
            line.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }

        for slot in gesture.layout.visibleSlots {
            guard let action = gesture.layout[slot] else { continue }
            drawButton(action, at: localCenter(slot), selected: slot == gesture.selection)
        }

        let hub = Ink.dot(center, radius: WheelGeometry.cancelRadius)
        Ink.graphite.setFill()
        hub.fill()
        let color = gesture.action == nil ? NSColor.white : Ink.mint
        color.withAlphaComponent(0.36).setStroke()
        hub.stroke()
        let title = gesture.action?.title ?? L10n.text("取消", "Cancel")
        Ink.label(title, at: center, size: 13, color: color, maxWidth: 39)
        let hint = switch gesture.action {
        case nil: L10n.text("滑向操作", "Slide to choose")
        case .backspace: L10n.text("按住连删", "Hold to repeat")
        default: L10n.text("回中取消", "Center to cancel")
        }
        Ink.label(hint, at: hintRect.center, size: 11, color: Ink.soft, maxWidth: hintWidth - 4)
    }

    private func drawButton(_ action: PillAction, at point: CGPoint, selected: Bool) {
        let button = Ink.dot(point, radius: WheelGeometry.buttonRadius)
        let color = selected ? Ink.graphite : NSColor.white
        if selected {
            Ink.mint.withAlphaComponent(0.17).setFill()
            Ink.dot(point, radius: WheelGeometry.buttonRadius + 4).fill()
        }
        (selected ? Ink.mint : NSColor(srgbRed: 0.218, green: 0.231, blue: 0.256, alpha: 1)).setFill()
        button.fill()
        NSColor.white.withAlphaComponent(0.12).setStroke()
        button.stroke()

        Ink.icon(action.symbol, at: CGPoint(x: point.x, y: point.y + 8), size: 15, color: color)
        Ink.label(action.title, at: CGPoint(x: point.x, y: point.y - 10), size: 11.5, color: color, maxWidth: 40)
    }
}
