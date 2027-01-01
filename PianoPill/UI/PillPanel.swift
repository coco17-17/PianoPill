import AppKit

@MainActor
final class PillPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(content: NSView, preview: Bool = false) {
        super.init(contentRect: content.bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        contentView = content
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        ignoresMouseEvents = preview
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .ignoresCycle]
        animationBehavior = .none
        hasShadow = true
        appearance = NSAppearance(named: .darkAqua)
    }
}

extension DisplayArea {
    @MainActor static var screens: [DisplayArea] {
        NSScreen.screens.map { DisplayArea(frame: $0.frame, visible: $0.visibleFrame) }
    }
}

@MainActor
enum Ink {
    static let mint = NSColor(srgbRed: 0.40, green: 0.902, blue: 0.765, alpha: 1)
    static let graphite = NSColor(srgbRed: 0.075, green: 0.086, blue: 0.105, alpha: 1)
    static let soft = NSColor.white.withAlphaComponent(0.68)

    static func surface(_ rect: CGRect, radius: CGFloat) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        let light = NSColor(srgbRed: 0.16, green: 0.173, blue: 0.20, alpha: 0.98)
        NSGradient(starting: graphite, ending: light)?.draw(in: path, angle: 90)
        NSColor.white.withAlphaComponent(0.20).setStroke()
        path.stroke()
    }

    static func label(_ string: String, at center: CGPoint, size: CGFloat, color: NSColor = .white,
                      weight: NSFont.Weight = .medium, maxWidth: CGFloat? = nil) {
        func styled(_ size: CGFloat) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color
            ])
        }
        var text = styled(size)
        if let maxWidth, text.size().width > maxWidth {
            text = styled(size * maxWidth / text.size().width)
        }
        let extent = text.size()
        text.draw(at: CGPoint(x: center.x - extent.width / 2, y: center.y - extent.height / 2))
    }

    static func icon(_ symbol: String, at center: CGPoint, size: CGFloat, color: NSColor) {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
            .applying(.init(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        image.draw(at: CGPoint(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2),
                   from: .zero, operation: .sourceOver, fraction: 1)
    }

    static func dot(_ center: CGPoint, radius: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius,
                                    width: 2 * radius, height: 2 * radius))
    }
}

@MainActor
final class PillView: PressSurface {
    enum Zone { case handle, keyboard, voice, wheel }

    var onDown: ((Zone, CGPoint, TimeInterval) -> Void)?
    var onMove: ((CGPoint, TimeInterval) -> Void)?
    var onUp: ((CGPoint, TimeInterval) -> Void)?
    var onCancel: (() -> Void)?
    var onWake: (() -> Void)?
    var expanded = false { didSet { needsDisplay = true } }
    var speaking = false { didSet { needsDisplay = true } }
    var pressed: Zone? { didSet { needsDisplay = true } }
    private var hover: NSTrackingArea?

    var wheelCenter: CGPoint { CGPoint(x: bounds.width - bounds.height / 2, y: bounds.midY) }

    var handleEnd: CGFloat { (bounds.height * 0.51).rounded() }
    var voiceStart: CGFloat { (bounds.width - bounds.height - bounds.height * 0.79).rounded() }

    func zone(at point: CGPoint) -> Zone {
        if point.x >= bounds.width - bounds.height { return .wheel }
        if point.x >= voiceStart { return .voice }
        return point.x < handleEnd ? .handle : .keyboard
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hover { removeTrackingArea(hover) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        hover = area
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) { onWake?() }

    override func pressBegan(at point: CGPoint, time: TimeInterval) {
        guard let window else { return }
        let zone = zone(at: convert(window.convertPoint(fromScreen: point), from: nil))
        pressed = zone
        onDown?(zone, point, time)
    }

    override func pressMoved(at point: CGPoint, time: TimeInterval) {
        if pressed != nil { onMove?(point, time) }
    }

    override func pressEnded(at point: CGPoint, time: TimeInterval) {
        guard pressed != nil else { return }
        pressed = nil
        onUp?(point, time)
    }

    override func pressCancelled() {
        pressed = nil
        onCancel?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let h = bounds.height
        Ink.surface(bounds, radius: h / 2)
        (pressed == .handle ? Ink.mint : Ink.soft).setFill()
        for x in [-3.0, 3.0] {
            for y in [-6.5, 0, 6.5] {
                Ink.dot(CGPoint(x: handleEnd * 0.60 + x, y: bounds.midY + y), radius: 1.65).fill()
            }
        }
        let key = CGRect(x: handleEnd + 2, y: 6, width: voiceStart - handleEnd - 2, height: h - 12)
        (pressed == .keyboard ? NSColor.white : Ink.mint).setFill()
        NSBezierPath(roundedRect: key, xRadius: 14, yRadius: 14).fill()
        Ink.icon(expanded ? "keyboard.chevron.compact.down" : "keyboard",
                 at: CGPoint(x: key.midX, y: key.midY + 7), size: 17, color: Ink.graphite)
        let title = expanded ? L10n.text("收起", "Hide") : PillAction.keyboard.title
        Ink.label(title, at: CGPoint(x: key.midX, y: key.midY - 11),
                  size: 11, color: Ink.graphite, weight: .semibold, maxWidth: key.width - 5)

        let mic = CGPoint(x: (voiceStart + bounds.width - h) / 2, y: bounds.midY)
        let micColor: NSColor = speaking ? .systemOrange : (pressed == .voice ? Ink.mint : .white)
        Ink.icon(speaking ? "waveform" : "mic.fill", at: CGPoint(x: mic.x, y: mic.y + 7),
                 size: 17, color: micColor)
        Ink.label(L10n.text("语音", "Voice"), at: CGPoint(x: mic.x, y: mic.y - 11),
                  size: 11, color: micColor)
        NSColor.white.withAlphaComponent(0.10).setFill()
        Ink.dot(wheelCenter, radius: h / 2 - 6).fill()
        (pressed == .wheel ? NSColor.white : Ink.mint).setFill()
        Ink.dot(wheelCenter, radius: h * 0.062).fill()
        for index in 0..<8 {
            let angle = CGFloat(index) * .pi / 4
            let point = CGPoint(x: wheelCenter.x + h * 0.215 * sin(angle),
                                y: wheelCenter.y + h * 0.215 * cos(angle))
            Ink.dot(point, radius: h * (index == 2 ? 0.055 : 0.038)).fill()
        }
    }
}

@MainActor
final class HintView: NSView {
    var message = "" { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        Ink.surface(bounds, radius: 15)
        Ink.label(message, at: bounds.center, size: 13, maxWidth: bounds.width - 24)
    }
}
