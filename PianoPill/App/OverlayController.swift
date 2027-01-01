import AppKit

@MainActor
final class OverlayController {
    private struct Press {
        let zone: PillView.Zone
        let start: CGPoint
        let center: CGPoint
        let session: ActionDispatcher.Session
        var wheel: WheelGesture
    }

    private let preferences: Preferences
    private let diagnostics: Diagnostics
    private let sink: EventSink
    private let pill: PillView
    private let sources: InputSources
    private var voicePressed = false
    private let wheel = WheelView(frame: CGRect(x: 0, y: 0, width: WheelGeometry.diameter,
                                               height: WheelGeometry.diameter))
    private let hint = HintView(frame: CGRect(x: 0, y: 0, width: 420, height: 42))
    private(set) lazy var pillPanel = PillPanel(content: pill)
    private lazy var wheelPanel = PillPanel(content: wheel, preview: true)
    private lazy var hintPanel = PillPanel(content: hint, preview: true)
    private var press: Press?
    private var repeatTask: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private(set) var shown = false

    private lazy var dispatcher: ActionDispatcher = ActionDispatcher(sink: sink) { [weak self] message in
        guard let self else { return }
        diagnostics.checkPermissions()
        if input.speaking { input.cancel() }
        showHint(message)
    }
    private lazy var input: KeyboardInput = KeyboardInput(dispatcher: dispatcher, preferences: preferences)
    private(set) lazy var keyboard = KeyboardPanels(input: input, sources: sources)

    init(preferences: Preferences, diagnostics: Diagnostics, sources: InputSources, sink: EventSink) {
        self.preferences = preferences
        self.diagnostics = diagnostics
        self.sources = sources
        self.sink = sink
        pill = PillView(frame: CGRect(origin: .zero, size: preferences.size.size))
        pill.onDown = { [weak self] zone, point, time in self?.begin(zone, at: point, time: time) }
        pill.onMove = { [weak self] point, time in self?.move(to: point, time: time) }
        pill.onUp = { [weak self] point, time in self?.end(at: point, time: time) }
        pill.onCancel = { [weak self] in self?.cancel() }
        pill.onWake = { [weak self] in self?.wake() }
        input.onClose = { [weak self] in self?.closeKeyboard() }
        input.onSelect = { [weak self] language in
            if let error = self?.sources.select(language) { self?.showHint(error) }
        }
        input.onHint = { [weak self] message in self?.showHint(message) }
        input.onRefresh = { [weak self] in
            guard let self else { return }
            pill.speaking = input.speaking
            keyboard.refresh()
        }
        keyboard.onBegin = { [weak self] in
            self?.finishPress()
            self?.hintPanel.orderOut(nil)
        }
        keyboard.onMove = { [weak self] in self?.avoidKeyboard() }
        sources.onChange = { [weak self] in self?.keyboard.refresh() }
        preferences.onResize = { [weak self] in self?.relayout() }
        preferences.onSplit = { [weak self] in
            guard let self, pill.expanded else { return }
            showKeyboard()
        }
        refreshLanguage()
    }

    func refreshLanguage() {
        pill.toolTip = L10n.text("点键盘输入, 点麦克风说话, 从圆形键滑出编辑轮盘.",
                                 "Tap the keyboard to type, the mic for voice, or swipe from the wheel to edit.")
        pill.setAccessibilityLabel(L10n.text("移动胶囊, 键盘, 语音, 编辑轮盘",
                                             "Move pill, keyboard, voice, edit wheel"))
        pill.needsDisplay = true
        if pill.expanded { showKeyboard() }
        wheel.refreshLanguage()
    }

    func show() {
        shown = true
        relayout()
    }

    func hide() {
        shown = false
        cancel()
        closeKeyboard()
        fadeTask?.cancel()
        pillPanel.orderOut(nil)
    }

    func reset() {
        preferences.center = nil
        show()
    }

    func relayout() {
        let expanded = pill.expanded
        cancel()
        guard shown else { return }
        let screens = DisplayArea.screens
        let center = preferences.center
        let previous = screens.first { $0.frame.contains(center ?? .zero) }
        guard let screen = previous ?? screens.first else { return }
        let frame = screen.pill(size: preferences.size.size, at: previous == nil ? nil : center)
        pillPanel.setFrame(frame, display: true)
        pillPanel.orderFrontRegardless()
        preferences.center = frame.center
        if expanded { showKeyboard() }
        wake()
    }

    func showKeyboard() {
        if !shown { show() }
        guard let screen = DisplayArea.screens.nearest(to: pillPanel.frame.center) else { return }
        keyboard.show(in: screen.visible, split: preferences.split)
        pill.expanded = true
        wake()
    }

    func closeKeyboard() {
        finishPress()
        keyboard.hide()
        pill.expanded = false
        if let center = preferences.center, let screen = DisplayArea.screens.nearest(to: center) {
            pillPanel.setFrameOrigin(screen.pill(size: preferences.size.size, at: center).origin)
        }
        wake()
    }

    private func avoidKeyboard() {
        let frame = pillPanel.frame
        guard let screen = DisplayArea.screens.nearest(to: frame.center),
              let obstacle = keyboard.panels.values.first(where: { $0.frame.intersects(frame) })?.frame else { return }
        let above = obstacle.maxY + frame.height / 2 + 10
        let below = obstacle.minY - frame.height / 2 - 10
        let y = above + frame.height / 2 <= screen.visible.maxY - 6 ? above : below
        let proposed = screen.floatingRect(size: frame.size, center: CGPoint(x: frame.midX, y: y))
        pillPanel.setFrameOrigin(proposed.origin)
    }

    func cancel() {
        finishPress()
        keyboard.cancel()
        hintTask?.cancel()
        hintPanel.orderOut(nil)
        wake()
    }

    func targetExited(_ pid: pid_t) {
        if dispatcher.targets(pid) { cancel() }
    }

    private func wake() {
        fadeTask?.cancel()
        pillPanel.alphaValue = 1
        guard shown, press == nil, !voicePressed, !pill.expanded else { return }
        fadeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            guard let self, shown, press == nil, !voicePressed, !pill.expanded else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                self.pillPanel.animator().alphaValue = 0.42
            }
        }
    }

    private func begin(_ zone: PillView.Zone, at point: CGPoint, time: TimeInterval) {
        guard let screen = DisplayArea.screens.nearest(to: point) else { return }
        keyboard.cancel()
        hintPanel.orderOut(nil)
        if zone == .voice {
            voicePressed = true
            input.begin(.voice, at: point, time: time)
            wake()
            return
        }
        let anchor = pillPanel.convertPoint(toScreen: pill.convert(pill.wheelCenter, to: nil))
        let geometry = WheelGeometry(anchor: anchor, visibleFrame: screen.visible)
        let gesture = WheelGesture(start: point, at: time, geometry: geometry, layout: preferences.layout)
        press = Press(zone: zone, start: point, center: pillPanel.frame.center,
                      session: dispatcher.begin(), wheel: gesture)
        wake()
    }

    private func move(to point: CGPoint, time: TimeInterval) {
        if voicePressed {
            input.move(to: point, time: time, inside: isVoiceButton(point))
            return
        }
        guard var current = press, current.zone != .keyboard else { return }
        let previous = current.wheel.nextRepeatTime
        if current.zone == .wheel {
            current.wheel.move(to: point, at: time)
            press = current
            if current.wheel.mode == .pending { return }
            if current.wheel.mode == .wheel {
                if !wheelPanel.isVisible {
                    wheelPanel.setFrame(current.wheel.geometry.frame, display: false)
                    wheelPanel.orderFrontRegardless()
                }
                wheel.update(current.wheel)
                if previous != current.wheel.nextRepeatTime { scheduleRepeat() }
                return
            }
        }
        let center = CGPoint(x: current.center.x + point.x - current.start.x,
                             y: current.center.y + point.y - current.start.y)
        guard let screen = DisplayArea.screens.nearest(to: point) else { return }
        let frame = screen.floatingRect(size: preferences.size.size, center: center)
        pillPanel.setFrameOrigin(frame.origin)
        if pill.expanded { avoidKeyboard() }
    }

    private func isVoiceButton(_ point: CGPoint) -> Bool {
        let local = pillPanel.convertPoint(fromScreen: point)
        return pill.bounds.contains(local) && pill.zone(at: local) == .voice
    }

    private func end(at point: CGPoint, time: TimeInterval) {
        if voicePressed {
            voicePressed = false
            input.end(inside: isVoiceButton(point))
            wake()
            return
        }
        guard var current = press else { return }
        finishPress()
        defer {
            dispatcher.end(current.session)
            wake()
        }
        if current.zone == .handle || current.wheel.mode == .drag {
            preferences.center = pillPanel.frame.center
        } else if current.zone == .keyboard {
            let local = pillPanel.convertPoint(fromScreen: point)
            if pill.bounds.contains(local), pill.zone(at: local) == .keyboard {
                pill.expanded ? closeKeyboard() : showKeyboard()
            }
        } else if current.wheel.mode == .pending {
            if pill.expanded {
                closeKeyboard()
            } else {
                showHint(L10n.text("按住圆形键快速滑向操作, 松手执行.", "Swipe from the round button, then release."))
            }
        } else if let action = current.wheel.end(at: point, time: time) {
            if action == .keyboard {
                showKeyboard()
            } else {
                dispatcher.perform(action, in: current.session)
            }
        }
    }

    private func finishPress() {
        press = nil
        voicePressed = false
        pill.pressed = nil
        repeatTask?.cancel()
        repeatTask = nil
        wheelPanel.orderOut(nil)
    }

    private func scheduleRepeat() {
        repeatTask?.cancel()
        guard let session = press?.session, let due = press?.wheel.nextRepeatTime else { return }
        let delay = max(0, due - ProcessInfo.processInfo.systemUptime)
        repeatTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, press?.session == session, !Task.isCancelled else { return }
            if let action = press?.wheel.repeatIfDue(at: ProcessInfo.processInfo.systemUptime) {
                dispatcher.perform(action, in: session, repeating: true)
            }
            guard press?.wheel.nextRepeatTime != nil, dispatcher.isCurrent(session) else {
                dispatcher.end(session)
                finishPress()
                wake()
                return
            }
            scheduleRepeat()
        }
    }

    private func showHint(_ message: String) {
        guard shown, let screen = DisplayArea.screens.nearest(to: pillPanel.frame.center) else { return }
        hint.message = message
        let anchor = pillPanel.frame
        let y = anchor.minY - 58 < screen.visible.minY ? anchor.maxY + 32 : anchor.minY - 32
        let width = (message as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium)]).width
        let size = CGSize(width: min(ceil(width) + 32, screen.visible.width - 12), height: 42)
        hintPanel.setFrame(screen.floatingRect(size: size, center: CGPoint(x: anchor.midX, y: y)), display: true)
        hintPanel.orderFrontRegardless()
        hintTask?.cancel()
        hintTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            self?.hintPanel.orderOut(nil)
        }
    }
}
