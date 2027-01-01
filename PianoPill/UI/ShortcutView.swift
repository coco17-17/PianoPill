import AppKit

@MainActor
final class ShortcutView: PressSurface {
    static let size = CGSize(width: 304, height: 272)
    private let edits: [PillAction] = [.selectAll, .copy, .paste, .lineEnd, .undo, .redo, .enter, .backspace]
    private var pressed: PillAction? { didSet { needsDisplay = true } }
    var keyboardVisible = false { didSet { needsDisplay = true } }
    var onSelect: ((PillAction) -> Void)?
    var onCancel: (() -> Void)?

    func frame(for action: PillAction) -> CGRect {
        let inset: CGFloat = 12
        let gap: CGFloat = 8
        let width = bounds.width - inset * 2
        if action == .keyboard {
            return CGRect(x: inset, y: bounds.height - inset - 52, width: width, height: 52)
        }
        if action == .clipboard {
            return CGRect(x: inset, y: bounds.height - inset - 52 - gap - 48, width: width, height: 48)
        }
        guard let index = edits.firstIndex(of: action) else { return .zero }
        let w = (width - gap * 3) / 4
        let h = (bounds.height - inset * 2 - 52 - 48 - gap * 3) / 2
        return CGRect(x: inset + CGFloat(index % 4) * (w + gap), y: inset + CGFloat(1 - index / 4) * (h + gap),
                      width: w, height: h)
    }

    private func action(at point: CGPoint) -> PillAction? {
        guard let window else { return nil }
        let local = convert(window.convertPoint(fromScreen: point), from: nil)
        return PillAction.allCases.first { frame(for: $0).contains(local) }
    }

    override func pressBegan(at point: CGPoint, time: TimeInterval) {
        pressed = action(at: point)
    }

    override func pressMoved(at point: CGPoint, time: TimeInterval) {
        if pressed != action(at: point) { pressed = nil }
    }

    override func pressEnded(at point: CGPoint, time: TimeInterval) {
        guard let action = pressed else { return }
        pressed = nil
        if action == self.action(at: point) { onSelect?(action) }
    }

    override func pressCancelled() {
        pressed = nil
        onCancel?()
    }

    func resetPress() { pressed = nil }

    override func draw(_ dirtyRect: NSRect) {
        Ink.surface(bounds, radius: 23)
        let top = frame(for: .keyboard)
        let button = NSBezierPath(roundedRect: top, xRadius: 14, yRadius: 14)
        let pale = NSColor(srgbRed: 0.70, green: 0.97, blue: 0.90, alpha: 1)
        NSGradient(starting: pressed == .keyboard ? .white : pale, ending: Ink.mint)?.draw(in: button, angle: -20)
        let title = keyboardVisible ? L10n.text("收起键盘", "Hide Keyboard") : L10n.text("打开键盘", "Open Keyboard")
        let icon = keyboardVisible ? "keyboard.chevron.compact.down" : "keyboard"
        Ink.icon(icon, at: CGPoint(x: top.minX + 29, y: top.midY), size: 18, color: Ink.graphite)
        Ink.label(title, at: top.center, size: 16, color: Ink.graphite, weight: .semibold)
        Ink.icon("chevron.right", at: CGPoint(x: top.maxX - 22, y: top.midY), size: 12, color: Ink.graphite)

        let history = frame(for: .clipboard)
        let row = NSBezierPath(roundedRect: history, xRadius: 13, yRadius: 13)
        Ink.mint.withAlphaComponent(pressed == .clipboard ? 0.30 : 0.11).setFill()
        row.fill()
        Ink.icon(PillAction.clipboard.symbol, at: CGPoint(x: history.minX + 29, y: history.midY), size: 18, color: Ink.mint)
        Ink.label(PillAction.clipboard.title, at: history.center, size: 15, color: Ink.mint, weight: .semibold)
        Ink.icon("chevron.right", at: CGPoint(x: history.maxX - 22, y: history.midY), size: 12, color: Ink.mint)

        for action in edits {
            let rect = frame(for: action)
            let face = NSBezierPath(roundedRect: rect, xRadius: 13, yRadius: 13)
            let selected = action == pressed
            (selected ? Ink.mint : NSColor.white.withAlphaComponent(0.085)).setFill()
            face.fill()
            NSColor.white.withAlphaComponent(0.09).setStroke()
            face.lineWidth = 0.7
            face.stroke()
            let accent = action == .backspace ? NSColor.systemOrange : NSColor.white
            Ink.icon(action.symbol, at: CGPoint(x: rect.midX, y: rect.midY + 9),
                     size: 18, color: selected ? Ink.graphite : accent)
            Ink.label(action.title, at: CGPoint(x: rect.midX, y: rect.midY - 14), size: 12,
                      color: selected ? Ink.graphite : .white, maxWidth: rect.width - 6)
        }
    }
}
