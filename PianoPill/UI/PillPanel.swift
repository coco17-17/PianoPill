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
    }
}

extension DisplayArea {
    @MainActor static var screens: [DisplayArea] {
        NSScreen.screens.map { DisplayArea(frame: $0.frame, visible: $0.visibleFrame) }
    }
}

@MainActor
enum Ink {
    static var isDark: Bool {
        NSApp?.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    static var foreground: NSColor {
        isDark ? NSColor(srgbRed: 243/255, green: 246/255, blue: 252/255, alpha: 1)
               : NSColor(srgbRed: 29/255, green: 41/255, blue: 60/255, alpha: 1)
    }

    static var soft: NSColor {
        isDark ? NSColor(srgbRed: 187/255, green: 199/255, blue: 218/255, alpha: 1)
               : NSColor(srgbRed: 83/255, green: 97/255, blue: 117/255, alpha: 1)
    }

    static var accent: NSColor {
        isDark ? NSColor(srgbRed: 20/255, green: 97/255, blue: 201/255, alpha: 1)
               : NSColor(srgbRed: 7/255, green: 93/255, blue: 199/255, alpha: 1)
    }

    static var accentText: NSColor {
        isDark ? NSColor(srgbRed: 146/255, green: 198/255, blue: 1, alpha: 1) : accent
    }

    static var surfaceTop: NSColor {
        isDark ? NSColor(srgbRed: 50/255, green: 62/255, blue: 80/255, alpha: 0.95)
               : NSColor.white.withAlphaComponent(0.94)
    }

    static var surfaceBottom: NSColor {
        isDark ? NSColor(srgbRed: 31/255, green: 40/255, blue: 55/255, alpha: 0.93)
               : NSColor(srgbRed: 239/255, green: 244/255, blue: 251/255, alpha: 0.89)
    }

    static func surface(_ rect: CGRect, radius: CGFloat) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        NSGradient(starting: surfaceBottom, ending: surfaceTop)?.draw(in: path, angle: 90)
        soft.withAlphaComponent(0.22).setStroke()
        path.stroke()
        NSColor.white.withAlphaComponent(isDark ? 0.08 : 0.88).setStroke()
        NSBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5),
                     xRadius: radius - 1, yRadius: radius - 1).stroke()
    }

    static func label(_ string: String, at center: CGPoint, size: CGFloat, color: NSColor? = nil,
                      weight: NSFont.Weight = .medium, maxWidth: CGFloat? = nil) {
        func styled(_ size: CGFloat) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color ?? foreground
            ])
        }
        var text = styled(size)
        if let maxWidth, text.size().width > maxWidth {
            text = styled(size * maxWidth / text.size().width)
        }
        let extent = text.size()
        text.draw(at: CGPoint(x: center.x - extent.width / 2, y: center.y - extent.height / 2))
    }

    static func icon(_ symbol: String, at center: CGPoint, size: CGFloat, color: NSColor? = nil) {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
            .applying(.init(paletteColors: [color ?? foreground]))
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
final class EdgeHandle: PressSurface {
    var edge: DockEdge = .right { didSet { if oldValue != edge { needsDisplay = true } } }
    var onDown: ((CGPoint, TimeInterval) -> Void)?
    var onMove: ((CGPoint, TimeInterval) -> Void)?
    var onUp: ((CGPoint, TimeInterval) -> Void)?
    var onCancel: (() -> Void)?
    var onTap: (() -> Void)?
    var menuOpen = false { didSet { if oldValue != menuOpen { animatePress() } } }
    var dragging = false { didSet { if oldValue != dragging { animatePress() } } }
    var pressed = false { didSet { if oldValue != pressed { animatePress() } } }
    private var pressure: CGFloat = 0
    private var animation: Task<Void, Never>?

    deinit { animation?.cancel() }

    private func animatePress() {
        animation?.cancel()
        let target: CGFloat = dragging ? 1 : pressed ? 0.75 : menuOpen ? 0.4 : 0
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
        bounds.contains(local)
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
        // 在几乎透明的条带上保留完整的触控区域.
        NSColor(white: 0.5, alpha: 2 / 255).setFill()
        bounds.fill()
        let base = min(6.5, max(5, bounds.width / 6))
        let width = base + pressure
        let inset = bounds.width * 0.22 + 3 * pressure
        let x = edge == .left ? bounds.minX + inset : bounds.maxX - inset
        let length = bounds.height - 16 + 6 * pressure
        let rect = CGRect(x: x - width / 2, y: bounds.midY - length / 2, width: width, height: length)
        let line = NSBezierPath(roundedRect: rect, xRadius: width / 2, yRadius: width / 2)
        let dark = Ink.isDark

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = CGSize(width: 0, height: -0.8)
        shadow.shadowBlurRadius = 3 + pressure
        shadow.shadowColor = (dark ? Ink.surfaceBottom : Ink.foreground).withAlphaComponent(0.45)
        shadow.set()
        let baseColor = dark ? Ink.surfaceBottom : NSColor.white
        baseColor.withAlphaComponent(dark ? 0.78 + pressure * 0.12 : 0.61 + pressure * 0.20).setFill()
        line.fill()
        NSGraphicsContext.restoreGraphicsState()

        let rim = NSColor.white.withAlphaComponent(dark ? 0.18 : 0.85)
        let pearl = dark ? Ink.surfaceTop : NSColor(srgbRed: 0.88, green: 0.91, blue: 0.96, alpha: 0.36)
        NSGradient(colors: [rim, pearl, .white.withAlphaComponent(dark ? 0.05 : 0.45)])?.draw(in: line, angle: 0)
        Ink.foreground.withAlphaComponent(0.25 + pressure * 0.08).setStroke()
        line.lineWidth = 0.7
        line.stroke()
        if dark {
            Ink.foreground.setFill()
            Ink.dot(rect.center, radius: min(1.75, width * 0.28)).fill()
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
