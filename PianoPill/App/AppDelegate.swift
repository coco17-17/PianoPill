import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let diagnostics = Diagnostics()
    private let focus = FocusedInputObserver()
    private let inputSink = SystemEventSink()
    private lazy var loginItem = LoginItem()
    private var suspended = false
    private lazy var preferences = Preferences()
    private lazy var sources = InputSources()
    private var overlay: OverlayController?
    private var statusItem: NSStatusItem?
    private var settings: NSWindow?
    private var accessWindow: NSWindow?
    private var restartInProgress = false

    static func main() {
        guard getuid() != 0 else { return }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        #endif
        if CommandLine.arguments.contains("--access-status") {
            diagnostics.captureTarget()
            let status = "events=\(diagnostics.canPost) ax=\(diagnostics.axTrusted) perApp=\(Permissions.supportsAppSelection) login=\(loginItem.status == .enabled) approval=\(loginItem.status == .requiresApproval)\n"
            FileHandle.standardOutput.write(Data(status.utf8))
            NSApp.terminate(nil)
            return
        }
        let directory = Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL.path
        let installed = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        if installed.contains(where: { $0.standardizedFileURL.path == directory }) {
            loginItem.registerOnFirstLaunch()
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.menuBarIcon()
        item.button?.toolTip = "PianoPill"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        observeSession()
        diagnostics.captureTarget()
        let controller = OverlayController(preferences: preferences, diagnostics: diagnostics,
                                           sources: sources, sink: inputSink)
        controller.onAccessRequired = { [weak self] kind in self?.showAccess(kind) }
        overlay = controller
        focus.onChange = { [weak self] in self?.applyFocus($0) }
        preferences.onAutoKeyboard = { [weak self] in self?.updateFocus(includeCurrent: false) }
        controller.show()
        updateFocus(includeCurrent: false)
        if CommandLine.arguments.contains("--input-status") {
            let layout = controller.keyboard.panels.values.filter(\.isVisible).count
            let chinese = sources.options(for: .chinese).count
            let english = sources.options(for: .english).count
            let report = "handle=\(controller.edgePanel.isVisible) shortcuts=\(controller.shortcutPanel.isVisible) panels=\(layout) zh=\(chinese) en=\(english) events=\(diagnostics.canPost) ax=\(diagnostics.axTrusted)\n"
            FileHandle.standardOutput.write(Data(report.utf8))
        }
        if CommandLine.arguments.contains("--show-access") {
            showAccess(diagnostics.canPost && !diagnostics.axTrusted ? .focus : .keyboard)
        }
    }

    private static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            for y in [2, 6, 10] {
                for x in [0, 4, 8, 12] {
                    if y == 2 && x == 8 { continue }
                    let width = y == 2 && x == 4 ? 7 : 3
                    let key = NSRect(x: x, y: y, width: width, height: 3)
                    NSBezierPath(roundedRect: key, xRadius: 0.8, yRadius: 0.8).fill()
                }
            }
            NSBezierPath(roundedRect: NSRect(x: 17, y: 2, width: 2, height: 11), xRadius: 1, yRadius: 1).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "PianoPill"
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let overlay else { return }
        menu.removeAllItems()
        func add(_ title: String, _ symbol: String, _ action: Selector, key: String = "") {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.target = self
        }
        add(overlay.shown ? L10n.text("隐藏侧边条", "Hide Edge Handle") : L10n.text("显示侧边条", "Show Edge Handle"),
            overlay.shown ? "eye.slash" : "eye", #selector(toggle))
        add(overlay.keyboard.panels.isEmpty ? L10n.text("显示键盘", "Show Keyboard") : L10n.text("收起键盘", "Hide Keyboard"),
            "keyboard", #selector(toggleKeyboard))
        add(L10n.text("复位位置", "Reset Position"), "scope", #selector(reset))
        if overlay.history.isEnabled {
            add(L10n.text("停用并清空剪贴板历史", "Stop & Clear Clipboard History"), "list.clipboard", #selector(stopHistory))
        }
        menu.addItem(.separator())
        if !Permissions.canPost {
            add(L10n.text("键盘授权向导...", "Keyboard Access Guide..."), "lock.shield", #selector(keyboardAccess))
        }
        if preferences.autoKeyboard, !Permissions.menuAccess(for: .frontmost) {
            add(L10n.text("自动弹出授权向导...", "Auto-show Access Guide..."), "text.cursor", #selector(focusAccess))
        }
        add(L10n.text("设置与权限...", "Settings & Access..."), "gearshape", #selector(showSettings), key: ",")
        menu.addItem(.separator())
        add(L10n.text("退出 PianoPill", "Quit PianoPill"), "power", #selector(quit), key: "q")
    }

    @objc private func toggle() {
        guard let overlay else { return }
        overlay.shown ? overlay.hide() : overlay.show()
        updateFocus(includeCurrent: false)
    }

    @objc private func stopHistory() { overlay?.history.stop() }
    @objc private func reset() {
        overlay?.reset()
        updateFocus(includeCurrent: false)
    }
    @objc private func toggleKeyboard() {
        guard let overlay else { return }
        overlay.keyboard.panels.isEmpty ? overlay.showKeyboard() : overlay.closeKeyboard()
        updateFocus(includeCurrent: false)
    }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func keyboardAccess() {
        diagnostics.captureTarget()
        showAccess(.keyboard)
    }

    @objc private func focusAccess() {
        diagnostics.captureTarget()
        showAccess(.focus)
    }

    private func showAccess(_ kind: AccessKind) {
        overlay?.cancel()
        overlay?.closeKeyboard()
        diagnostics.checkPermissions()
        accessWindow?.close()
        let view = AccessGuide(diagnostics: diagnostics, kind: kind,
                               onClose: { [weak self] in self?.accessWindow?.close() },
                               onNext: { [weak self] next in self?.showAccess(next) },
                               onRestart: { [weak self] in await self?.restartApplication() ?? false })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable]
        window.title = L10n.text("PianoPill 权限向导", "PianoPill Access Guide")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        accessWindow = window
        updateFocus()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func restartApplication() async -> Bool {
        guard !restartInProgress else { return false }
        restartInProgress = true
        defer { restartInProgress = false }

        let url = Bundle.main.bundleURL
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = false
        do {
            let app = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            try await Self.waitForLaunch(app)
            guard app.isFinishedLaunching, !app.isTerminated,
                  app.processIdentifier > 0, app.processIdentifier != getpid(),
                  app.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path,
                  app.bundleIdentifier == Bundle.main.bundleIdentifier else { return false }
            NSApp.terminate(nil)
            return true
        } catch {
            return false
        }
    }

    private nonisolated static func waitForLaunch(_ app: NSRunningApplication) async throws {
        // Launch Services 可能先返回进程, 新实例随后才完成 AppKit 初始化.
        for _ in 0..<80 {
            if app.isFinishedLaunching || app.isTerminated { return }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === accessWindow {
            accessWindow = nil
            updateFocus(includeCurrent: false)
        }
    }

    @objc private func showSettings() {
        overlay?.cancel()
        overlay?.closeKeyboard()
        diagnostics.captureTarget()
        if settings == nil {
            let view = SettingsView(preferences: preferences, diagnostics: diagnostics, sources: sources, loginItem: loginItem,
                                    onReset: { [weak self] in self?.reset() },
                                    onLanguage: { [weak self] in self?.languageChanged() },
                                    onAccess: { [weak self] kind in self?.showAccess(kind) })
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.title = L10n.text("PianoPill 设置", "PianoPill Settings")
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }

    private func languageChanged() {
        accessWindow?.close()
        settings?.title = L10n.text("PianoPill 设置", "PianoPill Settings")
        overlay?.cancel()
        overlay?.refreshLanguage()
    }

    private func observeSession() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            workspace.addObserver(self, selector: #selector(frontmostChanged), name: name, object: nil)
        }
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.willSleepNotification] {
            workspace.addObserver(self, selector: #selector(interrupted), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(resume), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(terminated(_:)),
                              name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(interrupted), name: .init("com.apple.screenIsLocked"), object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(resume), name: .init("com.apple.screenIsUnlocked"), object: nil
        )
    }

    @objc private func terminated(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            overlay?.targetExited(app.processIdentifier)
        }
    }

    private func applyFocus(_ focus: InputFocus) {
        if case .spotlight(let target) = focus {
            inputSink.spotlightTarget = target
        } else {
            inputSink.spotlightTarget = nil
        }
        overlay?.inputFocusChanged(focus)
    }

    private func updateFocus(includeCurrent: Bool = true) {
        guard !suspended, preferences.autoKeyboard, overlay?.shown == true, accessWindow == nil else {
            focus.stop()
            applyFocus(.inactive)
            return
        }
        focus.start(includeCurrent: includeCurrent)
    }

    @objc private func frontmostChanged() {
        overlay?.cancel()
        updateFocus()
    }

    @objc private func interrupted() {
        suspended = true
        overlay?.cancel()
        updateFocus()
    }

    @objc private func resume() {
        suspended = false
        overlay?.relayout()
        updateFocus(includeCurrent: false)
    }

    @objc private func displayChanged() { overlay?.relayout() }

    func applicationDidBecomeActive(_ notification: Notification) {
        if overlay != nil {
            loginItem.refresh()
            diagnostics.checkPermissions()
            sources.refresh()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        overlay?.show()
        updateFocus(includeCurrent: false)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        focus.stop()
        overlay?.hide()
        overlay?.history.stop()
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }
}
