import AppKit

@main @MainActor
final class LockKeyboardAgent: NSObject, NSApplicationDelegate {
    private let keyboard = LockScreenKeyboard(service: SystemAccessibilityKeyboard())
    private var check: Task<Void, Never>?
    private let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

    static func main() {
        guard getuid() != 0 else { exit(1) }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = LockKeyboardAgent()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGTERM, SIG_IGN)
        termination.setEventHandler { NSApp.terminate(nil) }
        termination.resume()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(refresh), name: .init(name), object: nil,
                suspensionBehavior: .deliverImmediately
            )
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(refresh), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(suspend), name: name, object: nil)
        }
        refresh()
    }

    @objc private func refresh() {
        check?.cancel()
        check = Task { [weak self] in
            // 屏幕状态可能稍晚于通知更新. 只根据当前控制台会话决定是否打开.
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard let self else { return }
            check = nil
            await keyboard.update(locked: LockScreenKeyboard.isLocked,
                                  awake: CGDisplayIsAsleep(CGMainDisplayID()) == 0)
        }
    }

    @objc private func suspend() {
        check?.cancel()
        keyboard.restore()
    }

    func applicationWillTerminate(_ notification: Notification) {
        suspend()
        termination.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }
}
