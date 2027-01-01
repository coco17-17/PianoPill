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
        for action in PillAction.allCases {
            let rect = frame(for: action)
            let selected = action == pressed
            let color: NSColor = selected ? .white : Ink.foreground
            drawFace(rect, primary: action == .keyboard, selected: selected)
            if action == .keyboard || action == .clipboard {
                let title = action == .clipboard ? action.title :
                    keyboardVisible ? L10n.text("收起键盘", "Hide Keyboard") : L10n.text("打开键盘", "Open Keyboard")
                let icon = action == .keyboard && keyboardVisible ? "keyboard.chevron.compact.down" : action.symbol
                Ink.icon(icon, at: CGPoint(x: rect.minX + 29, y: rect.midY),
                         size: 18, color: selected ? .white : Ink.accent)
                Ink.label(title, at: rect.center, size: 16, color: color, weight: .semibold)
                Ink.icon("chevron.right", at: CGPoint(x: rect.maxX - 22, y: rect.midY),
                         size: 12, color: selected ? .white : Ink.soft)
            } else {
                Ink.icon(action.symbol, at: CGPoint(x: rect.midX, y: rect.midY + 9), size: 18, color: color)
                Ink.label(action.title, at: CGPoint(x: rect.midX, y: rect.midY - 14), size: 12,
                          color: color, maxWidth: rect.width - 6)
            }
        }
    }

    private func drawFace(_ rect: CGRect, primary: Bool, selected: Bool) {
        let face = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
        if selected {
            Ink.accent.setFill()
            face.fill()
        } else {
            let tint: NSColor = primary ? Ink.accent : .white
            NSGradient(starting: tint.withAlphaComponent(primary ? 0.14 : 0.48),
                       ending: tint.withAlphaComponent(primary ? 0.06 : 0.88))?.draw(in: face, angle: 85)
        }
        Ink.soft.withAlphaComponent(0.18).setStroke()
        face.lineWidth = 0.8
        face.stroke()
    }
}
