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
final class BallView: PressSurface {
    var onDown: ((CGPoint, TimeInterval) -> Void)?
    var onMove: ((CGPoint, TimeInterval) -> Void)?
    var onUp: ((CGPoint, TimeInterval) -> Void)?
    var onCancel: (() -> Void)?
    var onTap: (() -> Void)?
    var menuOpen = false { didSet { if oldValue != menuOpen { needsDisplay = true } } }
    var dragging = false { didSet { if oldValue != dragging { animatePress() } } }
    var pressed = false { didSet { if oldValue != pressed { animatePress() } } }
    private var pressure: CGFloat = 0
    private var animation: Task<Void, Never>?

    deinit { animation?.cancel() }

    private func animatePress() {
        animation?.cancel()
        let target: CGFloat = dragging ? 0.28 : pressed ? 1 : 0
        needsDisplay = true
        guard window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              pressure != target else { pressure = target; return }
        let from = pressure
        let duration = pressed && !dragging ? 0.085 : 0.15
        let start = ProcessInfo.processInfo.systemUptime
        animation = Task { [weak self] in
            while !Task.isCancelled, let self {
                let t = min(1, (ProcessInfo.processInfo.systemUptime - start) / duration)
                pressure = target + (from - target) * (1 - t) * (1 - t) * (1 - t)
                needsDisplay = true
                if t >= 1 { return }
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            }
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard let onTap else { return false }
        onTap()
        return true
    }

    func contains(_ local: CGPoint) -> Bool {
        hypot(local.x - bounds.midX, local.y - bounds.midY) <= bounds.width / 2
    }

    override func pressBegan(at point: CGPoint, time: TimeInterval) {
        guard !pressed, let window, contains(convert(window.convertPoint(fromScreen: point), from: nil)) else { return }
        pressed = true
        onDown?(point, time)
    }

    override func pressMoved(at point: CGPoint, time: TimeInterval) {
        if pressed { onMove?(point, time) }
    }

    override func pressEnded(at point: CGPoint, time: TimeInterval) {
        guard pressed else { return }
        pressed = false
        onUp?(point, time)
    }

    override func pressCancelled() {
        guard pressed else { return }
        pressed = false
        onCancel?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let center = bounds.center
        let r = (min(bounds.width, bounds.height) / 2 - 1) * (1 - 0.065 * pressure)
        let frame = Ink.dot(center, radius: r)
        let sea = NSColor(srgbRed: 0.06, green: 0.65, blue: 0.65, alpha: 1)
        let night = NSColor(srgbRed: 0.04, green: 0.075, blue: 0.12, alpha: 1)
        let sky = NSColor(srgbRed: 0.50, green: 0.73, blue: 1, alpha: 1)
        let pearl = NSColor(srgbRed: 0.87, green: 1, blue: 0.98, alpha: 1)
        NSGradient(colors: [pearl, sea, night, sky])?.draw(in: frame, angle: -57)
        (dragging ? Ink.mint : NSColor.white.withAlphaComponent(0.56)).setStroke()
        frame.lineWidth = dragging ? 2 : 0.7
        frame.stroke()

        let shell = Ink.dot(center, radius: r * 0.92)
        NSGradient(colors: [night, Ink.graphite, sea.withAlphaComponent(0.52)])?
            .draw(in: shell, relativeCenterPosition: CGPoint(x: -0.18, y: 0.34))
        let inner = Ink.dot(center, radius: r * 0.82)
        NSGradient(colors: [night, Ink.graphite, night])?.draw(in: inner, angle: -55)
        NSColor.white.withAlphaComponent(0.20).setStroke()
        inner.lineWidth = 0.7
        inner.stroke()

        let radius = r * 0.61
        let sphere = Ink.dot(center, radius: radius)
        NSGradient(colors: [.white, pearl, Ink.mint, sea, sky])?
            .draw(in: sphere, relativeCenterPosition: CGPoint(x: -0.30, y: 0.40))
        pearl.withAlphaComponent(0.80).setStroke()
        sphere.lineWidth = 0.8
        sphere.stroke()
        if menuOpen {
            Ink.icon("xmark", at: center, size: r * 0.54, color: night)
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

@MainActor
final class EdgeHandle: PressSurface {
    var edge: DockEdge = .right { didSet { needsDisplay = true } }
    var onReveal: ((CGFloat) -> Void)?
    private var origin: CGPoint?
    private var pull: CGFloat = 0 { didSet { needsDisplay = true } }

    override func pressBegan(at point: CGPoint, time: TimeInterval) {
        guard origin == nil else { return }
        origin = point
        pull = 0
    }

    override func pressMoved(at point: CGPoint, time: TimeInterval) {
        guard let origin else { return }
        pull = edge.distance(from: origin, to: point)
    }

    override func pressEnded(at point: CGPoint, time: TimeInterval) {
        guard let origin else { return }
        let distance = edge.distance(from: origin, to: point)
        pressCancelled()
        if distance >= 22 { onReveal?(distance) }
    }

    override func pressCancelled() {
        origin = nil
        pull = 0
    }

    override func accessibilityPerformPress() -> Bool {
        guard let onReveal else { return false }
        onReveal(60)
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let distance = 6 + min(pull * 0.36, 12)
        let x = edge == .left ? distance : bounds.width - distance
        let length = min(bounds.height, origin == nil ? 64 : 80)
        let rect = CGRect(x: x - 2.5, y: bounds.midY - length / 2, width: 5, height: length)
        let line = NSBezierPath(roundedRect: rect, xRadius: 2.5, yRadius: 2.5)
        Ink.graphite.withAlphaComponent(0.65).setStroke()
        line.lineWidth = 2
        line.stroke()
        let sky = NSColor(srgbRed: 0.36, green: 0.71, blue: 1, alpha: 1)
        NSGradient(starting: origin == nil ? sky : .white, ending: Ink.mint)?.draw(in: line, angle: 90)
    }
}
