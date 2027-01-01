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

    private static var letterKey: NSColor {
        Ink.isDark ? NSColor(srgbRed: 0.255, green: 0.302, blue: 0.369, alpha: 0.96)
            : NSColor.white.withAlphaComponent(0.90)
    }

    private static var functionKey: NSColor {
        Ink.isDark ? NSColor(srgbRed: 0.176, green: 0.208, blue: 0.267, alpha: 0.94)
            : NSColor(srgbRed: 0.90, green: 0.925, blue: 0.955, alpha: 0.83)
    }

    private var sourceName = ""
    private var chinese: Bool?
    private var shift = false
    private var control = false
    private var option = false
    private var command = false
    private enum VoiceState {
        case idle, pending, active

        var title: String {
            switch self {
            case .idle: L10n.text("语音", "Voice")
            case .pending: L10n.text("等待中", "Waiting")
            case .active: L10n.text("停止", "Stop")
            }
        }
    }

    private var voice = VoiceState.idle
    private var voiceTitle = VoiceState.idle.title
    private var light: CGFloat = 0
    private var pressure: CGFloat = 0
    private var voiceTime: TimeInterval = 0
    private var voiceTask: Task<Void, Never>?
    private var reduceMotion = false
    private var pressed: KeyboardLayout.Cell?
    private var highlighted = false
    private var cached: (bounds: CGRect, layout: KeyboardLayout)?
    private var keys: KeyboardLayout {
        if let cached, cached.bounds == bounds { return cached.layout }
        let layout = KeyboardLayout(part: part, bounds: bounds)
        cached = (bounds, layout)
        return layout
    }

    init(part: KeyboardPart, frame: CGRect) {
        self.part = part
        super.init(frame: frame)
    }

    deinit { voiceTask?.cancel() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard part != .right else { return }
        let occlusion = NSWindow.didChangeOcclusionStateNotification
        let motion = NSWorkspace.accessibilityDisplayOptionsDidChangeNotification
        let workspace = NSWorkspace.shared.notificationCenter
        NotificationCenter.default.removeObserver(self, name: occlusion, object: nil)
        workspace.removeObserver(self, name: motion, object: nil)
        if let window {
            let selector = #selector(voiceEnvironmentChanged(_:))
            NotificationCenter.default.addObserver(self, selector: selector, name: occlusion, object: window)
            workspace.addObserver(self, selector: selector, name: motion, object: nil)
        }
        updateVoice()
    }

    override func viewDidHide() {
        super.viewDidHide()
        updateVoice()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateVoice()
    }

    func update(sourceName: String, chinese: Bool?, shift: Bool, command: Bool, speaking: Bool,
                control: Bool = false, option: Bool = false, pending: Bool = false) {
        self.sourceName = sourceName
        self.chinese = chinese
        self.shift = shift
        self.control = control
        self.option = option
        self.command = command
        let state: VoiceState = pending ? .pending : (speaking ? .active : .idle)
        voiceTitle = state.title
        if state != voice {
            voice = state
            updateVoice()
        }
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
        if cell.key == .voice { updateVoice() }
        setNeedsDisplay(cell.rect)
        onDown?(cell.key, point, time)
    }

    override func pressMoved(at point: CGPoint, time: TimeInterval) {
        guard let pressed else { return }
        let inside = pressed.key == .handle || pressed.key == .space ||
            localPoint(point).map { pressed.rect.contains($0) } == true
        if highlighted && !inside {
            highlighted = false
            if pressed.key == .voice { updateVoice() }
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
        guard let pressed else { return }
        self.pressed = nil
        highlighted = false
        if pressed.key == .voice { updateVoice() }
        setNeedsDisplay(pressed.rect)
    }

    override func draw(_ dirtyRect: NSRect) {
        Ink.surface(bounds, radius: 20)
        for cell in keys.cells where cell.rect.intersects(dirtyRect) {
            let down = highlighted && pressed?.rect == cell.rect
            switch cell.key {
            case .handle: drawHandle(cell.rect, down: down)
            case .voice: drawVoice(in: cell.rect)
            case .language, .split, .close: drawControl(cell, down: down)
            default: drawKey(cell, down: down)
            }
        }
    }

    private func drawHandle(_ rect: CGRect, down: Bool) {
        let title = sourceName.isEmpty ? L10n.text("当前输入法", "Current input source") : sourceName
        let center = CGPoint(x: rect.minX + 12, y: rect.midY)
        (down ? Ink.accentText : Ink.soft).setFill()
        for x in [-3.0, 3.0] {
            for y in [-6.0, 0, 6.0] {
                Ink.dot(CGPoint(x: center.x + x, y: center.y + y), radius: 1.6).fill()
            }
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: min(14, rect.height * 0.44), weight: .semibold),
            .foregroundColor: down ? Ink.accentText : Ink.foreground,
            .paragraphStyle: style
        ])
        let h = text.size().height
        text.draw(in: CGRect(x: rect.minX + 30, y: rect.midY - h / 2, width: rect.width - 34, height: h))
    }

    private func keyFace(_ rect: CGRect, fill: NSColor, depth: CGFloat) -> CGRect {
        let radius = min(10, rect.height * 0.24)
        let shadow = rect.insetBy(dx: 0.5, dy: 1.25).offsetBy(dx: 0, dy: -0.75)
        let shade = Ink.isDark ? NSColor.black.withAlphaComponent(0.32) : Ink.soft.withAlphaComponent(0.20)
        shade.setFill()
        NSBezierPath(roundedRect: shadow, xRadius: radius, yRadius: radius).fill()

        let face = shadow.offsetBy(dx: 0, dy: 1.5 * (1 - depth))
        let path = NSBezierPath(roundedRect: face, xRadius: radius, yRadius: radius)
        fill.setFill()
        path.fill()
        Ink.foreground.withAlphaComponent(0.13).setStroke()
        path.lineWidth = 0.8
        path.stroke()
        let rim = NSBezierPath(roundedRect: face.insetBy(dx: 0.8, dy: 0.8), xRadius: radius - 0.8, yRadius: radius - 0.8)
        NSColor.white.withAlphaComponent(Ink.isDark ? 0.08 : 0.38).setStroke()
        rim.lineWidth = 0.7
        rim.stroke()
        return face
    }

    private func drawControl(_ cell: KeyboardLayout.Cell, down: Bool) {
        let symbol: String
        let title: String
        switch cell.key {
        case .language:
            symbol = "globe"
            title = chinese.map { $0 ? "中" : "EN" } ?? ""
        case .split:
            symbol = part == .whole ? "rectangle.split.2x1" : "rectangle"
            title = part == .whole ? L10n.text("分体", "Split") : L10n.text("合并", "Merge")
        default:
            symbol = "keyboard.chevron.compact.down"
            title = ""
        }
        let color = cell.key == .language ? Ink.accentText : Ink.foreground
        let face = keyFace(cell.rect, fill: down ? Ink.accent : Self.letterKey, depth: down ? 1 : 0)
        symbolLabel(symbol, title: title, in: face, color: down ? .white : color, preferTitle: cell.key == .language)
    }

    private func drawKey(_ cell: KeyboardLayout.Cell, down: Bool) {
        let selected = switch cell.key {
        case .shift: shift
        case .control: control
        case .option: option
        case .command: command
        default: false
        }
        let accent = down || selected || cell.key == .key(CGKeyCode(kVK_Return))
        let fill = cell.normal.isEmpty && cell.key != .space ? Self.functionKey : Self.letterKey
        let face = keyFace(cell.rect, fill: accent ? Ink.accent : fill, depth: down ? 1 : 0)
        let color = accent ? NSColor.white : Ink.foreground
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

private extension KeyboardView {
    var voiceDown: Bool { highlighted && pressed?.key == .voice }

    @objc func voiceEnvironmentChanged(_ notification: Notification) {
        updateVoice()
    }

    func updateVoice() {
        guard part != .right else { return }
        voiceTask?.cancel()
        voiceTask = nil
        invalidateVoice()
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduceMotion, !isHiddenOrHasHiddenAncestor, let window,
              window.isVisible, window.occlusionState.contains(.visible) else {
            voiceTime = 0
            light = voice == .active ? 1 : 0
            pressure = voiceDown ? 1 : 0
            return
        }
        if voice == .pending { light = 0 }
        guard voice != .idle || voiceDown || light > 0 || pressure > 0 else { return }
        voiceTask = Task { [weak self] in
            var last = ProcessInfo.processInfo.systemUptime - 0.008
            while !Task.isCancelled {
                let now = ProcessInfo.processInfo.systemUptime
                guard let delay = self?.advanceVoice(by: now - last) else { return }
                last = now
                try? await Task.sleep(for: delay)
            }
        }
    }

    func invalidateVoice() {
        if let button = keys.cells.first(where: { $0.key == .voice }) {
            setNeedsDisplay(button.rect)
        }
    }

    func advanceVoice(by elapsed: TimeInterval) -> Duration? {
        func ease(_ value: CGFloat, toward target: CGFloat, rate: CGFloat) -> CGFloat {
            let next = target + (value - target) * exp(-elapsed * rate)
            return abs(next - target) < 0.005 ? target : next
        }
        let active: CGFloat = voice == .active ? 1 : 0
        let down: CGFloat = voiceDown ? 1 : 0
        pressure = ease(pressure, toward: down, rate: voiceDown ? 48 : 30)
        light = ease(light, toward: active, rate: voice == .active ? 24 : 32)
        voiceTime += elapsed
        invalidateVoice()
        if light != active || pressure != down { return .milliseconds(16) }
        if voice != .idle { return .milliseconds(33) }
        voiceTask = nil
        return nil
    }

    func drawVoice(in rect: CGRect) {
        let depth = reduceMotion ? 0 : pressure
        let frame = rect.insetBy(dx: rect.width * 0.03 * depth, dy: 0.8 * depth)
        let fill: NSColor
        let color: NSColor
        if voice == .pending {
            fill = Ink.isDark ? NSColor(srgbRed: 0.32, green: 0.248, blue: 0.15, alpha: 0.96)
                : NSColor(srgbRed: 1, green: 0.943, blue: 0.82, alpha: 0.96)
            color = Ink.isDark ? NSColor(srgbRed: 1, green: 0.84, blue: 0.56, alpha: 1)
                : NSColor(srgbRed: 0.54, green: 0.31, blue: 0.02, alpha: 1)
        } else {
            fill = Self.functionKey.blended(withFraction: light, of: Ink.accent) ?? Self.functionKey
            color = light > 0.58 ? .white : Ink.foreground
        }
        let pressedFill = fill.blended(withFraction: pressure * 0.13, of: Ink.isDark ? .black : Ink.foreground) ?? fill
        let face = keyFace(frame, fill: pressedFill, depth: depth)
        let compact = rect.width < 80
        let size = min(compact ? 14 : 18, rect.height * 0.46, rect.width * 0.42)
        let textSize = min(compact ? 12 : 14, rect.height * 0.38)
        let font = NSFont.systemFont(ofSize: textSize, weight: .semibold)
        let width = (voiceTitle as NSString).size(withAttributes: [.font: font]).width
        let gap: CGFloat = compact ? 5 : 7
        let showTitle = size + width + gap + 11 <= rect.width
        let stop = voice == .active && !showTitle
        let shift = showTitle ? (width + gap) / 2 : (stop ? size * 0.35 : 0)
        let icon = CGPoint(x: face.midX - shift, y: face.midY)
        switch voice {
        case .idle:
            Ink.icon("mic.fill", at: icon, size: size * (1 - light * 0.25), color: color)
        case .pending:
            let arc = NSBezierPath()
            let angle = 90 - voiceTime.truncatingRemainder(dividingBy: 1) * 360
            arc.appendArc(withCenter: icon, radius: size * 0.41, startAngle: angle, endAngle: angle + 264)
            arc.lineWidth = min(2.3, size * 0.14)
            arc.lineCapStyle = .round
            color.setStroke()
            arc.stroke()
        case .active:
            drawWave(at: icon, size: stop ? size * 0.8 : size, color: color)
        }
        if showTitle {
            let center = CGPoint(x: face.midX + (size + gap) / 2, y: face.midY)
            Ink.label(voiceTitle, at: center, size: textSize, color: color, weight: .semibold)
        } else if stop {
            let square = CGRect(x: face.midX + size * 0.24, y: face.midY - size * 0.25,
                                width: size * 0.5, height: size * 0.5)
            color.setFill()
            NSBezierPath(roundedRect: square, xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    func drawWave(at center: CGPoint, size: CGFloat, color: NSColor) {
        color.setFill()
        let width = size * 0.13
        for i in -2...2 {
            let offset = CGFloat(i)
            let energy = 0.7 + 0.21 * sin(voiceTime * 9 + offset * 1.6) + 0.09 * cos(voiceTime * 14 - offset)
            let height = max(width, size * (1 - abs(offset) * 0.18) * energy * (0.4 + 0.6 * light))
            let bar = CGRect(x: center.x + offset * size * 0.22 - width / 2, y: center.y - height / 2,
                             width: width, height: height)
            NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
        }
    }
}
