import AppKit
import SwiftUI

@MainActor
final class OverlayController {
    private struct Press {
        enum Intent { case tap, drag, cancel }
        static let holdDuration: TimeInterval = 0.5

        let wasOpen: Bool
        let start: CGPoint
        let startTime: TimeInterval
        let center: CGPoint
        let session: ActionDispatcher.Session

        func intent(at point: CGPoint, time: TimeInterval) -> Intent {
            guard time >= startTime else { return .cancel }
            if time >= startTime + Self.holdDuration { return .drag }
            return hypot(point.x - start.x, point.y - start.y) < 8 ? .tap : .cancel
        }
    }

    private let preferences: Preferences
    private let diagnostics: Diagnostics
    private let sink: EventSink
    private let ball: BallView
    private let handle = EdgeHandle(frame: .zero)
    private(set) lazy var edgePanel: PillPanel = {
        let panel = PillPanel(content: handle)
        panel.hasShadow = false
        return panel
    }()
    private let sources: InputSources
    private let shortcuts = ShortcutView(frame: CGRect(origin: .zero, size: ShortcutView.size))
    let history = ClipboardHistory()
    private(set) var historyPanel: PillPanel?
    private var menuSession: ActionDispatcher.Session?
    private var menuOpen: Bool { menuSession != nil || historyPanel != nil }
    private var holdTask: Task<Void, Never>?
    private var firstKeyboardOpen = true
    private var openedAutomatically = false
    private var keyboardVisible: Bool { !keyboard.panels.isEmpty }
    private let hint = HintView(frame: CGRect(x: 0, y: 0, width: 420, height: 42))
    private(set) lazy var pillPanel = PillPanel(content: ball)
    private(set) lazy var shortcutPanel = PillPanel(content: shortcuts)
    private lazy var hintPanel = PillPanel(content: hint, preview: true)
    private var press: Press?
    private var fadeTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private(set) var shown = false
    var onAccessRequired: ((AccessKind) -> Void)?

    private lazy var dispatcher: ActionDispatcher = ActionDispatcher(sink: sink) { [weak self] failure in
        guard let self else { return }
        if input.speaking { input.cancel() }
        if case .access(let kind) = failure, let onAccessRequired {
            diagnostics.captureTarget()
            onAccessRequired(kind)
        } else {
            showHint(failure.message)
        }
    }
    private lazy var input: KeyboardInput = KeyboardInput(dispatcher: dispatcher, preferences: preferences)
    private(set) lazy var keyboard = KeyboardPanels(input: input, sources: sources)

    init(preferences: Preferences, diagnostics: Diagnostics, sources: InputSources, sink: EventSink) {
        self.preferences = preferences
        self.diagnostics = diagnostics
        self.sources = sources
        self.sink = sink
        ball = BallView(frame: CGRect(origin: .zero, size: preferences.size.size))
        handle.onReveal = { [weak self] distance in self?.reveal(distance: distance) }
        ball.onDown = { [weak self] point, time in self?.begin(at: point, time: time) }
        ball.onMove = { [weak self] point, time in self?.move(to: point, time: time) }
        ball.onUp = { [weak self] point, time in self?.end(at: point, time: time) }
        ball.onCancel = { [weak self] in self?.cancel() }
        ball.onWake = { [weak self] in self?.wake() }
        ball.onTap = { [weak self] in self?.toggleShortcuts() }
        shortcuts.onSelect = { [weak self] action in self?.choose(action) }
        shortcuts.onCancel = { [weak self] in self?.dismissShortcuts() }
        input.onClose = { [weak self] in self?.closeKeyboard() }
        input.onSelect = { [weak self] in
            if let error = self?.sources.toggleLanguage() { self?.showHint(error) }
        }
        input.onHint = { [weak self] message in self?.showHint(message) }
        input.onRefresh = { [weak self] in
            guard let self else { return }
            keyboard.refresh()
        }
        keyboard.onBegin = { [weak self] in
            self?.dismissShortcuts()
            self?.finishPress()
            self?.hintPanel.orderOut(nil)
        }
        keyboard.onMove = { [weak self] in self?.avoidKeyboard() }
        sources.onChange = { [weak self] in self?.keyboard.refresh() }
        preferences.onResize = { [weak self] in self?.relayout() }
        preferences.onSplit = { [weak self] in
            guard let self, keyboardVisible else { return }
            showKeyboard()
        }
        refreshLanguage()
    }

    func refreshLanguage() {
        ball.toolTip = L10n.text("轻点显示快捷键, 长按后拖动悬浮球.", "Tap for shortcuts. Hold and drag to move.")
        ball.setAccessibilityElement(true)
        ball.setAccessibilityRole(.button)
        ball.setAccessibilityLabel(L10n.text("悬浮球快捷键", "Floating shortcuts"))
        handle.setAccessibilityElement(true)
        handle.setAccessibilityRole(.button)
        handle.setAccessibilityLabel(L10n.text("向内滑动显示悬浮球", "Swipe inward to reveal the ball"))
        shortcuts.setAccessibilityLabel(L10n.text("键盘、剪贴板和编辑快捷键", "Keyboard, clipboard and editing shortcuts"))
        shortcuts.needsDisplay = true
        if keyboardVisible { showKeyboard() }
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
        edgePanel.orderOut(nil)
    }

    func reset() {
        preferences.dockedEdge = nil
        preferences.center = nil
        show()
    }

    func relayout() {
        let expanded = keyboardVisible
        cancel()
        guard shown else { return }
        let screens = DisplayArea.screens
        let center = preferences.center
        let previous = screens.first { $0.frame.contains(center ?? .zero) }
        guard let screen = previous ?? screens.first else { return }
        var point = previous == nil ? nil : center
        if let edge = preferences.dockedEdge {
            point = CGPoint(x: edge == .left ? screen.visible.minX : screen.visible.maxX, y: point?.y ?? screen.visible.midY)
        }
        let frame = screen.pill(size: preferences.size.size, at: point)
        pillPanel.setFrame(frame, display: true)
        preferences.center = frame.center
        presentBall(in: screen)
        if expanded { showKeyboard() }
        wake()
    }

    private func presentBall(in screen: DisplayArea) {
        if let edge = preferences.dockedEdge {
            pillPanel.orderOut(nil)
            handle.edge = edge
            edgePanel.setFrame(screen.edgeHandle(on: edge, y: pillPanel.frame.midY), display: true)
            edgePanel.orderFrontRegardless()
        } else {
            edgePanel.orderOut(nil)
            pillPanel.orderFrontRegardless()
        }
        avoidKeyboard()
    }

    private func reveal(distance: CGFloat) {
        guard shown, let edge = preferences.dockedEdge,
              let screen = DisplayArea.screens.nearest(to: edgePanel.frame.center) else { return }
        let x = edge == .left ? screen.visible.minX : screen.visible.maxX
        let inset = min(screen.visible.width / 2, max(pillPanel.frame.width / 2 + 40, distance))
        let point = CGPoint(x: x + edge.inward * inset, y: edgePanel.frame.midY)
        let frame = screen.pill(size: preferences.size.size, at: point)
        preferences.dockedEdge = nil
        preferences.center = frame.center
        pillPanel.setFrame(frame, display: true)
        presentBall(in: screen)
        wake()
    }

    func inputFocusChanged(_ editing: Bool) {
        guard editing else {
            if openedAutomatically { closeKeyboard() }
            return
        }
        guard shown, preferences.autoKeyboard, !menuOpen, press == nil, sink.frontmost != nil,
              sink.axTrusted else { return }
        if keyboardVisible {
            keyboard.cancel()
            return
        }
        showKeyboard()
        openedAutomatically = keyboardVisible
    }

    func showKeyboard() {
        dismissShortcuts()
        if !shown { show() }
        guard let screen = DisplayArea.screens.nearest(to: pillPanel.frame.center) else { return }
        if firstKeyboardOpen, sink.frontmost != nil {
            firstKeyboardOpen = false
            if let error = sources.select(.chinese) { showHint(error) }
        }
        keyboard.show(in: screen.visible, split: preferences.split)
        wake()
    }

    func closeKeyboard() {
        openedAutomatically = false
        dismissShortcuts()
        finishPress()
        keyboard.hide()
        if let center = preferences.center, let screen = DisplayArea.screens.nearest(to: center) {
            pillPanel.setFrameOrigin(screen.pill(size: preferences.size.size, at: center).origin)
            if let edge = preferences.dockedEdge {
                edgePanel.setFrame(screen.edgeHandle(on: edge, y: center.y), display: true)
            }
        }
        wake()
    }

    private func avoidKeyboard() {
        let panel = preferences.dockedEdge == nil ? pillPanel : edgePanel
        let frame = panel.frame
        guard let screen = DisplayArea.screens.nearest(to: frame.center),
              let obstacle = keyboard.panels.values.first(where: { $0.frame.intersects(frame) })?.frame else { return }
        let above = obstacle.maxY + frame.height / 2 + 10
        let below = obstacle.minY - frame.height / 2 - 10
        let y = above + frame.height / 2 <= screen.visible.maxY - 6 ? above : below
        let proposed = screen.floatingRect(size: frame.size, center: CGPoint(x: frame.midX, y: y))
        panel.setFrameOrigin(CGPoint(x: frame.minX, y: proposed.minY))
    }

    func cancel() {
        handle.pressCancelled()
        if let current = press, ball.dragging,
           let display = DisplayArea.screens.nearest(to: current.center) {
            pillPanel.setFrameOrigin(display.pill(size: preferences.size.size, at: current.center).origin)
        }
        dismissShortcuts()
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
        guard shown, preferences.dockedEdge == nil, press == nil, !menuOpen, !keyboardVisible else { return }
        fadeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            guard let self, shown, press == nil, !menuOpen, !keyboardVisible else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                self.pillPanel.animator().alphaValue = 0.76
            }
        }
    }

    private func toggleShortcuts() {
        if menuOpen {
            dismissShortcuts()
            wake()
            return
        }
        guard shown, preferences.dockedEdge == nil,
              let screen = DisplayArea.screens.nearest(to: pillPanel.frame.center) else { return }
        keyboard.cancel()
        menuSession = dispatcher.begin()
        shortcuts.keyboardVisible = keyboardVisible
        let frame = screen.shortcuts(size: ShortcutView.size, nextTo: pillPanel.frame,
                                     avoiding: keyboard.panels.values.map(\.frame))
        shortcutPanel.setFrame(frame, display: true)
        shortcutPanel.orderFrontRegardless()
        ball.menuOpen = true
        wake()
    }

    private func dismissShortcuts() {
        if let session = menuSession {
            menuSession = nil
            dispatcher.end(session)
            shortcuts.resetPress()
            shortcutPanel.orderOut(nil)
        }
        historyPanel?.orderOut(nil)
        historyPanel = nil
        ball.menuOpen = false
    }

    private func showHistory() {
        dismissShortcuts()
        guard let screen = DisplayArea.screens.nearest(to: pillPanel.frame.center) else { return }
        let content = ClipboardHistoryView(history: history) { [weak self] in
            self?.dismissShortcuts()
            self?.wake()
        }
        let view = ClipboardHost(rootView: content)
        view.setFrameSize(ClipboardHistoryView.size)
        let panel = PillPanel(content: view)
        let frame = screen.shortcuts(size: view.bounds.size, nextTo: pillPanel.frame,
                                     avoiding: keyboard.panels.values.map(\.frame))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        historyPanel = panel
        ball.menuOpen = true
    }

    private func choose(_ action: PillAction) {
        guard let session = menuSession else { return }
        switch action {
        case .keyboard: keyboardVisible ? closeKeyboard() : showKeyboard()
        case .clipboard: showHistory()
        default:
            dispatcher.perform(action, in: session)
            dismissShortcuts()
        }
        wake()
    }

    private func begin(at point: CGPoint, time: TimeInterval) {
        let wasOpen = menuOpen
        dismissShortcuts()
        keyboard.cancel()
        hintPanel.orderOut(nil)
        let session = dispatcher.begin()
        press = Press(wasOpen: wasOpen, start: point, startTime: time, center: pillPanel.frame.center, session: session)
        holdTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Press.holdDuration)) } catch { return }
            guard let self, press?.session == session else { return }
            ball.dragging = true
        }
        wake()
    }

    private func move(to point: CGPoint, time: TimeInterval) {
        guard let current = press else { return }
        switch current.intent(at: point, time: time) {
        case .tap: return
        case .cancel:
            finishPress()
            wake()
        case .drag:
            if !ball.dragging { ball.dragging = true }
            moveBall(current, to: point)
        }
    }

    private func moveBall(_ current: Press, to point: CGPoint) {
        let center = CGPoint(x: current.center.x + point.x - current.start.x,
                             y: current.center.y + point.y - current.start.y)
        guard let screen = DisplayArea.screens.nearest(to: point) else { return }
        let frame = screen.floatingRect(size: preferences.size.size, center: center)
        pillPanel.setFrameOrigin(frame.origin)
        if keyboardVisible { avoidKeyboard() }
    }

    private func end(at point: CGPoint, time: TimeInterval) {
        guard let current = press else { return }
        finishPress()
        defer { wake() }
        switch current.intent(at: point, time: time) {
        case .drag:
            moveBall(current, to: point)
            preferences.center = pillPanel.frame.center
            if preferences.edgeHiding,
               let screen = DisplayArea.screens.nearest(to: pillPanel.frame.center),
               let edge = screen.dockingEdge(for: pillPanel.frame) {
                preferences.dockedEdge = edge
                presentBall(in: screen)
            }
        case .tap:
            if !current.wasOpen, ball.contains(ball.convert(pillPanel.convertPoint(fromScreen: point), from: nil)) {
                toggleShortcuts()
            }
        case .cancel: break
        }
    }

    private func finishPress() {
        if let press { dispatcher.end(press.session) }
        press = nil
        ball.pressed = false
        ball.dragging = false
        holdTask?.cancel()
        holdTask = nil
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

private final class ClipboardHost: NSHostingView<ClipboardHistoryView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
