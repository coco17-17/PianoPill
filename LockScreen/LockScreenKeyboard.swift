import AppKit

@MainActor
protocol AccessibilityKeyboardService: AnyObject {
    var enabled: Bool? { get }
    var inUse: Bool { get }
    var otherFeaturesActive: Bool { get }
    func setEnabled(_ value: Bool?) -> Bool
    func open() async throws
    func close()
}

@MainActor
final class LockScreenKeyboard {
    private let service: any AccessibilityKeyboardService
    private var original: Bool?
    private var ownsKeyboard = false
    private var opening = false
    private var requested = false

    init(service: any AccessibilityKeyboardService) {
        self.service = service
    }

    static var isLocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              session[kCGSessionOnConsoleKey as String] as? Bool == true else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool == true
    }

    func update(locked: Bool, awake: Bool) async {
        requested = locked && awake
        guard !opening else { return }
        guard requested else {
            restore()
            return
        }
        guard !ownsKeyboard, !service.inUse, !service.otherFeaturesActive else { return }
        original = service.enabled
        guard original != true else { return }
        ownsKeyboard = true
        guard service.setEnabled(true) else {
            NSLog("PianoPillLockKeyboard: Could not enable the system keyboard.")
            restore()
            return
        }
        opening = true
        do {
            try await service.open()
        } catch {
            NSLog("PianoPillLockKeyboard: Could not open the system keyboard (%@).", error.localizedDescription)
            requested = false
        }
        opening = false
        if !requested { restore() }
    }

    func restore() {
        requested = false
        guard ownsKeyboard else { return }
        if service.enabled == true, !service.setEnabled(original) {
            NSLog("PianoPillLockKeyboard: Could not restore the system keyboard preference.")
            return
        }
        if !opening, !service.otherFeaturesActive { service.close() }
        ownsKeyboard = opening
    }
}

@MainActor
final class SystemAccessibilityKeyboard: AccessibilityKeyboardService {
    private let domain = "com.apple.universalaccess" as CFString
    private let key = "virtualKeyboardOnOff" as CFString
    private let url = URL(fileURLWithPath: "/System/Library/Input Methods/Assistive Control.app")
    private var application: NSRunningApplication?

    var enabled: Bool? {
        CFPreferencesCopyAppValue(key, domain) as? Bool
    }

    private var running: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.inputmethod.AssistiveControl")
            .first { !$0.isTerminated && $0.bundleURL?.path == url.path }
    }

    var inUse: Bool { running != nil }

    var otherFeaturesActive: Bool {
        ["switchOnOffKey", "dwellEnabled"].contains {
            CFPreferencesCopyAppValue($0 as CFString, domain) as? Bool == true
        }
    }

    func setEnabled(_ value: Bool?) -> Bool {
        CFPreferencesSetAppValue(key, value as CFBoolean?, domain)
        return CFPreferencesAppSynchronize(domain) && enabled == value
    }

    func open() async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        // Launch Services 有时返回短暂的启动进程, 等实际键盘在工作区注册.
        for _ in 0..<30 {
            if let running, running.isFinishedLaunching {
                application = running
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw CocoaError(.executableNotLoadable)
    }

    func close() {
        defer { application = nil }
        // 锁屏时普通的退出请求可能不会生效. 只结束本次启动的系统键盘实例.
        guard let application, !application.isTerminated, running == application,
              application.processIdentifier > 0 else { return }
        if kill(application.processIdentifier, SIGTERM) != 0 && errno != ESRCH {
            NSLog("PianoPillLockKeyboard: Could not dismiss the system keyboard.")
        }
    }
}
