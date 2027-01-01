import AppKit
import Carbon.HIToolbox

@MainActor
final class KeyboardView: PressSurface {
    typealias PressHandler = (KeyboardKey, CGPoint, TimeInterval) -> Void

    let part: KeyboardPart
    var onDown: PressHandler?
    var onDragged: PressHandler?
    var onUp: PressHandler?
    var onCancel: (() -> Void)?

    private var sourceName = ""
    private var chinese: Bool?
    private var shift = false
    private var control = false
    private var option = false
    private var command = false
    private var speaking = false
    private var pressed: KeyboardLayout.Cell?
    private var highlighted = false
    private var keys: KeyboardLayout { KeyboardLayout(part: part, bounds: bounds) }

    init(part: KeyboardPart, frame: CGRect) {
        self.part = part
        super.init(frame: frame)
    }

    func update(sourceName: String, chinese: Bool?, shift: Bool, command: Bool, speaking: Bool,
                control: Bool = false, option: Bool = false) {
        self.sourceName = sourceName
        self.chinese = chinese
        self.shift = shift
        self.control = control
        self.option = option
        self.command = command
        self.speaking = speaking
        setAccessibilityLabel(L10n.text("屏幕键盘", "On-screen keyboard") + " " + sourceName)
        needsDisplay = true
    }

    func key(at point: CGPoint) -> KeyboardKey? { keys.key(at: point) }

    func key(atScreenPoint point: CGPoint) -> KeyboardKey? {
        localPoint(point).flatMap { key(at: $0) }
    }

    private func localPoint(_ screenPoint: CGPoint) -> CGPoint? {
        guard let window else { return nil }
        return convert(window.convertPoint(fromScreen: screenPoint), from: nil)
    }

    override func pressBegan(at point: CGPoint, time: TimeInterval) {
        guard pressed == nil, let local = localPoint(point), let cell = keys.cell(at: local) else { return }
        pressed = cell
        highlighted = true
        setNeedsDisplay(cell.rect)
        onDown?(cell.key, point, time)
    }

    override func pressMoved(at point: CGPoint, time: TimeInterval) {
        guard let pressed else { return }
        let inside = pressed.key == .handle || pressed.key == .space ||
            localPoint(point).map { pressed.rect.contains($0) } == true
        if highlighted && !inside {
            highlighted = false
            setNeedsDisplay(pressed.rect)
        }
        onDragged?(pressed.key, point, time)
    }

    override func pressEnded(at point: CGPoint, time: TimeInterval) {
        guard let pressed else { return }
        cancelPress()
        onUp?(pressed.key, point, time)
    }

    override func pressCancelled() {
        guard pressed != nil else { return }
        cancelPress()
        onCancel?()
    }

    func cancelPress() {
        if let pressed { setNeedsDisplay(pressed.rect) }
        pressed = nil
        highlighted = false
    }

    override func draw(_ dirtyRect: NSRect) {
        Ink.surface(bounds, radius: 20)
        for cell in keys.cells where cell.rect.intersects(dirtyRect) {
            let down = highlighted && pressed?.rect == cell.rect
            switch cell.key {
            case .handle: drawHandle(cell.rect, down: down)
            case .language, .voice, .split, .close: drawControl(cell, down: down)
            default: drawKey(cell, down: down)
            }
        }
    }

    private func drawHandle(_ rect: CGRect, down: Bool) {
        let title = sourceName.isEmpty ? L10n.text("当前输入法", "Current input source") : sourceName
        let center = CGPoint(x: rect.minX + 12, y: rect.midY)
        (down ? Ink.mint : Ink.soft).setFill()
        for x in [-3.0, 3.0] {
            for y in [-6.0, 0, 6.0] {
                Ink.dot(CGPoint(x: center.x + x, y: center.y + y), radius: 1.6).fill()
            }
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: min(14, rect.height * 0.44), weight: .semibold),
            .foregroundColor: down ? Ink.mint : NSColor.white,
            .paragraphStyle: style
        ])
        let h = text.size().height
        text.draw(in: CGRect(x: rect.minX + 30, y: rect.midY - h / 2, width: rect.width - 34, height: h))
    }

    private func drawControl(_ cell: KeyboardLayout.Cell, down: Bool) {
        let rect = cell.rect
        let symbol: String
        let title: String
        let color: NSColor
        switch cell.key {
        case .language:
            symbol = "globe"
            title = chinese.map { $0 ? "中" : "EN" } ?? ""
            color = Ink.mint
        case .voice:
            symbol = speaking ? "waveform" : "mic.fill"
            title = L10n.text("语音", "Voice")
            color = speaking ? .systemOrange : Ink.mint
        case .split:
            symbol = part == .whole ? "rectangle.split.2x1" : "rectangle"
            title = part == .whole ? L10n.text("分体", "Split") : L10n.text("合并", "Merge")
            color = .white
        default:
            symbol = "keyboard.chevron.compact.down"
            title = ""
            color = .white
        }
        let mic = cell.key == .voice
        let button = NSBezierPath(roundedRect: rect, xRadius: rect.height * 0.3, yRadius: rect.height * 0.3)
        if mic {
            (down ? NSColor.white : color).setFill()
        } else {
            color.withAlphaComponent(down ? 0.27 : 0.09).setFill()
        }
        button.fill()
        symbolLabel(symbol, title: title, in: rect, color: mic ? Ink.graphite : color,
                    preferTitle: cell.key == .language)
    }

    private func drawKey(_ cell: KeyboardLayout.Cell, down: Bool) {
        let selected = switch cell.key {
        case .shift: shift
        case .control: control
        case .option: option
        case .command: command
        default: false
        }
        let rect = cell.rect
        let radius = min(10, rect.height * 0.2)
        NSColor.black.withAlphaComponent(0.48).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        let face = rect.insetBy(dx: 0, dy: 1).offsetBy(dx: 0, dy: down ? -1 : 1)
        let path = NSBezierPath(roundedRect: face, xRadius: radius, yRadius: radius)
        let accent = selected || cell.key == .key(CGKeyCode(kVK_Return))
        let fill: NSColor
        if down {
            fill = .white
        } else if accent {
            fill = Ink.mint
        } else if !cell.normal.isEmpty || cell.key == .space {
            fill = NSColor(srgbRed: 0.275, green: 0.293, blue: 0.330, alpha: 1)
        } else {
            fill = NSColor(srgbRed: 0.19, green: 0.205, blue: 0.24, alpha: 1)
        }
        fill.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.11).setStroke()
        path.lineWidth = 0.7
        path.stroke()
        let color = down || accent ? Ink.graphite : NSColor.white
        switch cell.key {
        case .key(let code) where cell.normal.isEmpty:
            drawSpecial(Int(code), in: face, color: color)
        case .key:
            let size = min(23, face.height * 0.46, face.width * 0.58)
            let alternate = cell.shifted != nil && face.width >= 25 && face.height >= 29
            if alternate {
                let corner = CGPoint(x: face.midX + face.width * 0.27, y: face.midY + face.height * 0.24)
                Ink.label(cell.legend(shift: !shift, chinese: chinese == true), at: corner,
                          size: min(12, face.height * 0.27), color: color.withAlphaComponent(0.65))
            }
            let center = CGPoint(x: face.midX, y: face.midY - (alternate ? 3 : 0))
            Ink.label(cell.legend(shift: shift, chinese: chinese == true), at: center, size: size,
                      color: color, weight: .regular)
        case .shift: symbolLabel(shift ? "shift.fill" : "shift", title: "Shift", in: face, color: color)
        case .control: drawModifier("control", title: "Control", in: face, color: color)
        case .option: drawModifier("option", title: "Option", in: face, color: color)
        case .command: drawModifier("command", title: "Command", in: face, color: color)
        case .backspace: symbolLabel("delete.left", title: L10n.text("退格", "Delete"), in: face, color: color)
        case .space:
            Ink.label(L10n.text("空格", "Space"), at: face.center, size: min(15, face.height * 0.4),
                      color: color, maxWidth: face.width - 6)
            if face.width >= 120 {
                for (symbol, x) in [("chevron.left", face.minX + 16), ("chevron.right", face.maxX - 16)] {
                    Ink.icon(symbol, at: CGPoint(x: x, y: face.midY), size: 10, color: color.withAlphaComponent(0.45))
                }
            }
        default: break
        }
    }

    private func drawModifier(_ symbol: String, title: String, in rect: CGRect, color: NSColor) {
        guard bounds.width >= (part == .whole ? 640 : 340), rect.height >= 38 else {
            symbolLabel(symbol, title: "", in: rect, color: color)
            return
        }
        Ink.icon(symbol, at: CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.17),
                 size: min(17, rect.height * 0.34), color: color)
        Ink.label(title, at: CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.22),
                  size: min(13, rect.height * 0.27), color: color, maxWidth: rect.width - 8)
    }

    private func drawSpecial(_ code: Int, in rect: CGRect, color: NSColor) {
        switch code {
        case kVK_Escape:
            Ink.label("esc", at: rect.center, size: min(15, rect.height * 0.4), color: color, maxWidth: rect.width - 5)
        case kVK_Tab: symbolLabel("arrow.right.to.line", title: "Tab", in: rect, color: color)
        case kVK_Return: symbolLabel("return", title: L10n.text("回车", "Return"), in: rect, color: color)
        case kVK_LeftArrow: symbolLabel("arrow.left", title: "", in: rect, color: color)
        case kVK_DownArrow: symbolLabel("arrow.down", title: "", in: rect, color: color)
        case kVK_UpArrow: symbolLabel("arrow.up", title: "", in: rect, color: color)
        case kVK_RightArrow: symbolLabel("arrow.right", title: "", in: rect, color: color)
        default: break
        }
    }

    private func symbolLabel(_ symbol: String, title: String, in rect: CGRect, color: NSColor,
                             preferTitle: Bool = false) {
        let size = min(18, rect.height * 0.46, rect.width * 0.48)
        let textSize = min(14, rect.height * 0.38)
        let width = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: textSize)]).width
        guard !title.isEmpty, width + size + 25 <= rect.width else {
            if preferTitle && !title.isEmpty {
                Ink.label(title, at: rect.center, size: textSize, color: color, weight: .semibold,
                          maxWidth: rect.width - 6)
            } else {
                Ink.icon(symbol, at: rect.center, size: size, color: color)
            }
            return
        }
        Ink.icon(symbol, at: CGPoint(x: rect.midX - width / 2 - 4, y: rect.midY), size: size, color: color)
        Ink.label(title, at: CGPoint(x: rect.midX + size / 2 + 4, y: rect.midY), size: textSize, color: color)
    }
}
