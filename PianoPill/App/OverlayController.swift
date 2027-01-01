import AppKit
import SwiftUI

@MainActor
final class OverlayController {
    private struct Press {
        static let holdDuration: TimeInterval = 0.45
        let wasOpen: Bool
        let start: CGPoint
        let startTime: TimeInterval
        let frame: CGRect

        func center(at point: CGPoint) -> CGPoint {
            CGPoint(x: frame.midX + point.x - start.x, y: frame.midY + point.y - start.y)
        }
    }

    private let preferences: Preferences
    private let diagnostics: Diagnostics
    private let sink: EventSink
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
    private(set) lazy var shortcutPanel = PillPanel(content: shortcuts)
    private lazy var hintPanel = PillPanel(content: hint, preview: true)
    private var press: Press?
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
        applyTheme()
        handle.onDown = { [weak self] point, time in self?.begin(at: point, time: time) }
        handle.onMove = { [weak self] point, time in self?.move(to: point, time: time) }
        handle.onUp = { [weak self] point, time in self?.end(at: point, time: time) }
        handle.onCancel = { [weak self] in self?.cancel() }
        handle.onTap = { [weak self] in self?.toggleShortcuts() }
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
        handle.toolTip = L10n.text("轻点或轻滑打开快捷菜单, 长按拖动可换边.", "Tap or swipe for shortcuts. Hold and drag to reposition.")
        handle.setAccessibilityElement(true)
        handle.setAccessibilityRole(.button)
        handle.setAccessibilityLabel(L10n.text("侧边条快捷菜单", "Edge shortcuts"))
        shortcuts.setAccessibilityLabel(L10n.text("键盘、剪贴板、编辑快捷键和主题", "Keyboard, clipboard, editing shortcuts and theme"))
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
        let saved = preferences.center
        let previous = saved.flatMap { point in screens.first { $0.frame.contains(point) } }
        guard let screen = previous ?? screens.first else { return }
        let point = previous == nil ? nil : saved
        let edge = preferences.dockedEdge ?? point.map(screen.nearestEdge) ?? .right
        dock(on: edge, y: point?.y ?? screen.visible.midY, in: screen)
        edgePanel.orderFrontRegardless()
        if expanded { showKeyboard() }
    }

    private func dock(on edge: DockEdge, y: CGFloat, in screen: DisplayArea) {
        let frame = screen.edgeHandle(on: edge, y: y, size: preferences.size.size)
        handle.edge = edge
        preferences.dockedEdge = edge
        preferences.center = frame.center
        edgePanel.setFrame(frame, display: true)
        avoidKeyboard()
    }

    func inputFocusChanged(_ focus: InputFocus) {
        let level: NSWindow.Level
        if case .spotlight = focus { level = .statusBar } else { level = .floating }
        if level != keyboard.level {
            keyboard.level = level
            edgePanel.level = level
            shortcutPanel.level = level
            historyPanel?.level = level
            hintPanel.level = level
        }
        guard focus != .inactive else {
            if keyboardVisible { keyboard.cancel() }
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
        guard let screen = DisplayArea.screens.nearest(to: edgePanel.frame.center) else { return }
        if firstKeyboardOpen, sink.frontmost != nil {
            firstKeyboardOpen = false
            if let error = sources.select(.chinese) { showHint(error) }
        }
        keyboard.show(in: screen.visible, split: preferences.split)
    }

    func closeKeyboard() {
        openedAutomatically = false
        dismissShortcuts()
        finishPress()
        keyboard.hide()
        if let center = preferences.center, let screen = DisplayArea.screens.nearest(to: center) {
            edgePanel.setFrame(screen.edgeHandle(on: handle.edge, y: center.y, size: preferences.size.size), display: true)
        }
    }

    private func avoidKeyboard() {
        guard press == nil else { return }
        let frame = edgePanel.frame
        guard let screen = DisplayArea.screens.nearest(to: frame.center),
              let obstacle = keyboard.panels.values.first(where: { $0.frame.intersects(frame) })?.frame else { return }
        let above = obstacle.maxY + frame.height / 2 + 10
        let below = obstacle.minY - frame.height / 2 - 10
        let y = above + frame.height / 2 <= screen.visible.maxY - 6 ? above : below
        let proposed = screen.floatingRect(size: frame.size, center: CGPoint(x: frame.midX, y: y))
        edgePanel.setFrameOrigin(CGPoint(x: frame.minX, y: proposed.minY))
    }

    func cancel() {
        dismissShortcuts()
        finishPress()
        keyboard.cancel()
        hintTask?.cancel()
        hintPanel.orderOut(nil)
    }

    func targetExited(_ pid: pid_t) {
        if dispatcher.targets(pid) { cancel() }
    }

    private func toggleShortcuts() {
        if menuOpen {
            dismissShortcuts()
            return
        }
        guard shown, let screen = DisplayArea.screens.nearest(to: edgePanel.frame.center) else { return }
        keyboard.cancel()
        menuSession = dispatcher.begin()
        shortcuts.keyboardVisible = keyboardVisible
        let frame = screen.shortcuts(size: ShortcutView.size, nextTo: edgePanel.frame,
                                     avoiding: keyboard.panels.values.map(\.frame))
        shortcutPanel.setFrame(frame, display: true)
        shortcutPanel.orderFrontRegardless()
        handle.menuOpen = true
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
        handle.menuOpen = false
    }

    private func showHistory() {
        dismissShortcuts()
        guard let screen = DisplayArea.screens.nearest(to: edgePanel.frame.center) else { return }
        let content = ClipboardHistoryView(history: history) { [weak self] in
            self?.dismissShortcuts()
        }
        let view = ClipboardHost(rootView: content)
        view.setFrameSize(ClipboardHistoryView.size)
        let panel = PillPanel(content: view)
        panel.level = keyboard.level
        let frame = screen.shortcuts(size: view.bounds.size, nextTo: edgePanel.frame,
                                     avoiding: keyboard.panels.values.map(\.frame))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        historyPanel = panel
        handle.menuOpen = true
    }

    private func choose(_ action: PillAction) {
        guard let session = menuSession else { return }
        switch action {
        case .keyboard: keyboardVisible ? closeKeyboard() : showKeyboard()
        case .clipboard: showHistory()
        case .theme:
            preferences.darkMode.toggle()
            applyTheme()
        default:
            dispatcher.perform(action, in: session)
            dismissShortcuts()
        }
    }

    private func applyTheme() {
        NSApp.appearance = NSAppearance(named: preferences.darkMode ? .darkAqua : .aqua)
        handle.needsDisplay = true
        shortcuts.needsDisplay = true
        hint.needsDisplay = true
        keyboard.refresh()
    }

    private func begin(at point: CGPoint, time: TimeInterval) {
        let wasOpen = menuOpen
        dismissShortcuts()
        keyboard.cancel()
        hintPanel.orderOut(nil)
        press = Press(wasOpen: wasOpen, start: point, startTime: time, frame: edgePanel.frame)
        edgePanel.orderFrontRegardless()
        holdTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Press.holdDuration)) } catch { return }
            guard let self, press != nil else { return }
            handle.dragging = true
        }
    }

    private func move(to point: CGPoint, time: TimeInterval) {
        guard let current = press, time >= current.startTime else { return }
        guard handle.dragging || time >= current.startTime + Press.holdDuration else { return }
        handle.dragging = true
        guard let screen = DisplayArea.screens.nearest(to: point) else { return }
        let center = current.center(at: point)
        let size = current.frame.size
        let x = min(screen.visible.maxX - size.width, max(screen.visible.minX, center.x - size.width / 2))
        let y = screen.edgeHandle(on: handle.edge, y: center.y, size: size).minY
        edgePanel.setFrameOrigin(CGPoint(x: x.rounded(), y: y))
    }

    private func end(at point: CGPoint, time: TimeInterval) {
        guard let current = press else { return }
        let dragging = handle.dragging || time >= current.startTime + Press.holdDuration
        guard time >= current.startTime else { finishPress(); return }
        if dragging {
            guard hypot(point.x - current.start.x, point.y - current.start.y) > 3,
                  let screen = DisplayArea.screens.nearest(to: point) else { finishPress(); return }
            finishPress(restore: false)
            dock(on: screen.nearestEdge(to: point), y: current.center(at: point).y, in: screen)
        } else {
            finishPress()
            if !current.wasOpen { toggleShortcuts() }
        }
    }

    private func finishPress(restore: Bool = true) {
        if restore, let press, handle.dragging { edgePanel.setFrame(press.frame, display: true) }
        press = nil
        handle.pressed = false
        handle.dragging = false
        holdTask?.cancel()
        holdTask = nil
    }

    private func showHint(_ message: String) {
        guard shown, let screen = DisplayArea.screens.nearest(to: edgePanel.frame.center) else { return }
        hint.message = message
        let anchor = edgePanel.frame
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
