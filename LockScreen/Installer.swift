import AppKit

@main @MainActor
final class LockKeyboardInstaller: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = LockKeyboardInstaller()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate()
        let remove = Self.installedFiles.contains(true)
        let prompt = NSAlert()
        prompt.messageText = remove
            ? L10n.text("卸载锁屏键盘助手?", "Uninstall the lock screen helper?")
            : L10n.text("安装锁屏键盘助手?", "Install the lock screen helper?")
        prompt.informativeText = remove
            ? L10n.text("将停止助手并移除当前用户的助手和登录项. 桌面版 PianoPill 和系统键盘设置会保留.",
                        "This stops the helper and removes it and its login item for this user. PianoPill and your keyboard settings will stay in place.")
            : L10n.text("锁屏时打开 macOS 无障碍键盘, 解锁后恢复原设置. 助手只为当前用户安装, 登录后自动启动.",
                        "Show the macOS Accessibility Keyboard while locked and restore your settings on unlock. The helper starts at login for this user only.")
        let action = prompt.addButton(withTitle: remove ? L10n.text("卸载", "Uninstall") : L10n.text("安装", "Install"))
        let cancel = prompt.addButton(withTitle: L10n.text("取消", "Cancel"))
        cancel.keyEquivalent = "\u{1b}"
        if remove {
            action.hasDestructiveAction = true
            action.keyEquivalent = ""
        }
        guard prompt.runModal() == .alertFirstButtonReturn else {
            NSApp.terminate(nil)
            return
        }

        Task {
            let result = NSAlert()
            do {
                try await Self.apply(remove: remove)
                result.messageText = remove
                    ? L10n.text("锁屏键盘助手已卸载", "Lock screen helper uninstalled")
                    : L10n.text("锁屏键盘助手已安装", "Lock screen helper installed")
                result.informativeText = remove
                    ? L10n.text("桌面版 PianoPill 可以继续使用.", "You can continue using PianoPill on the desktop.")
                    : L10n.text("按 Control+Command+Q 可以测试锁屏键盘. 保留此安装工具, 需要卸载时再次双击打开.",
                                "Press Control+Command+Q to test. Keep this app and open it again to uninstall the helper.")
            } catch {
                result.alertStyle = .warning
                result.messageText = remove ? L10n.text("卸载失败", "Uninstall failed") : L10n.text("安装失败", "Installation failed")
                result.informativeText = error.localizedDescription
            }
            result.addButton(withTitle: L10n.text("好", "OK"))
            result.runModal()
            NSApp.terminate(nil)
        }
    }

    private nonisolated static var installedFiles: [Bool] {
        let files = FileManager.default
        let library = files.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return [
            "LaunchAgents/io.pianopill.LockKeyboard.plist",
            "Application Support/PianoPill/PianoPillLockKeyboard"
        ].map { files.fileExists(atPath: library.appendingPathComponent($0).path) }
    }

    private nonisolated static func apply(remove: Bool) async throws {
        guard let script = Bundle.main.url(forResource: "manage", withExtension: "sh") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let agent = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/PianoPillLockKeyboard")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = [script.path, remove ? "uninstall" : "install", agent.path]
        let output = Pipe()
        task.standardError = output
        task.standardOutput = FileHandle.nullDevice
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let expected = !remove
        guard task.terminationStatus == 0, installedFiles.allSatisfy({ $0 == expected }) else {
            let message = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "io.pianopill.LockKeyboardInstaller", code: Int(task.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: message.isEmpty
                            ? L10n.text("请重新解压安装包后重试.", "Extract a fresh copy of the ZIP and try again.")
                            : message])
        }
    }
}
