import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let diagnostics = Diagnostics()
    private lazy var preferences = Preferences()
    private lazy var sources = InputSources()
    private var overlay: OverlayController?
    private var statusItem: NSStatusItem?
    private var settings: NSWindow?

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
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let icon = NSImage(systemSymbolName: "capsule.lefthalf.filled", accessibilityDescription: "PianoPill")
        item.button?.image = icon
        if icon == nil { item.button?.title = "PianoPill" }
        item.button?.toolTip = "PianoPill"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        observeSession()
        diagnostics.checkPermissions()
        let controller = OverlayController(preferences: preferences, diagnostics: diagnostics,
                                           sources: sources, sink: SystemEventSink())
        overlay = controller
        controller.show()
        if CommandLine.arguments.contains("--show-keyboard") { controller.showKeyboard() }
        if CommandLine.arguments.contains("--input-status") {
            let layout = controller.keyboard.panels.values.filter(\.isVisible).count
            let chinese = sources.options(for: .chinese).count
            let english = sources.options(for: .english).count
            let report = "pill=\(controller.pillPanel.isVisible) panels=\(layout) zh=\(chinese) en=\(english) events=\(diagnostics.canPost) ax=\(diagnostics.axTrusted)\n"
            FileHandle.standardOutput.write(Data(report.utf8))
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let overlay else { return }
        menu.removeAllItems()
        func add(_ title: String, _ symbol: String, _ action: Selector, key: String = "") {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.target = self
        }
        add(overlay.shown ? L10n.text("隐藏胶囊", "Hide Pill") : L10n.text("显示胶囊", "Show Pill"),
            overlay.shown ? "eye.slash" : "eye", #selector(toggle))
        add(overlay.keyboard.panels.isEmpty ? L10n.text("显示键盘", "Show Keyboard") : L10n.text("收起键盘", "Hide Keyboard"),
            "keyboard", #selector(toggleKeyboard))
        add(L10n.text("复位位置", "Reset Position"), "scope", #selector(reset))
        menu.addItem(.separator())
        add(L10n.text("设置与权限...", "Settings & Access..."), "gearshape", #selector(showSettings), key: ",")
        menu.addItem(.separator())
        add(L10n.text("退出 PianoPill", "Quit PianoPill"), "power", #selector(quit), key: "q")
    }

    @objc private func toggle() {
        guard let overlay else { return }
        overlay.shown ? overlay.hide() : overlay.show()
    }

    @objc private func reset() { overlay?.reset() }
    @objc private func toggleKeyboard() {
        guard let overlay else { return }
        overlay.keyboard.panels.isEmpty ? overlay.showKeyboard() : overlay.closeKeyboard()
    }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func showSettings() {
        overlay?.cancel()
        overlay?.closeKeyboard()
        diagnostics.checkPermissions()
        if settings == nil {
            let view = SettingsView(preferences: preferences, diagnostics: diagnostics, sources: sources,
                                    onReset: { [weak self] in self?.reset() },
                                    onLanguage: { [weak self] in self?.languageChanged() })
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
        settings?.title = L10n.text("PianoPill 设置", "PianoPill Settings")
        overlay?.cancel()
        overlay?.refreshLanguage()
    }

    private func observeSession() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.willSleepNotification] {
            workspace.addObserver(self, selector: #selector(interrupted), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(displayChanged), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(terminated(_:)),
                              name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(interrupted), name: .init("com.apple.screenIsLocked"), object: nil
        )
    }

    @objc private func terminated(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            overlay?.targetExited(app.processIdentifier)
        }
    }

    @objc private func interrupted() { overlay?.cancel() }
    @objc private func displayChanged() { overlay?.relayout() }

    func applicationDidBecomeActive(_ notification: Notification) {
        if overlay != nil {
            diagnostics.checkPermissions()
            sources.refresh()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        overlay?.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        overlay?.hide()
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }
}
