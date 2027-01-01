import AppKit
import Combine
import ServiceManagement

protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

@MainActor
final class LoginItem: ObservableObject {
    private let service: any LoginItemService
    private let defaults: UserDefaults
    @Published private(set) var status: SMAppService.Status
    @Published private(set) var failure: String?

    init(service: any LoginItemService = SMAppService.mainApp, defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        status = service.status
    }

    var registered: Bool { status == .enabled || status == .requiresApproval }

    func registerOnFirstLaunch() {
        guard !defaults.bool(forKey: "loginItemConfigured") else { return }
        // 仅首次安装时启用. 用户在系统设置中关闭或移除后不再自动注册.
        defaults.set(true, forKey: "loginItemConfigured")
        if service.status == .notRegistered { setEnabled(true) }
    }

    func setEnabled(_ enabled: Bool) {
        refresh()
        failure = nil
        defaults.set(true, forKey: "loginItemConfigured")
        guard enabled != registered else { return }
        do {
            if enabled { try service.register() } else { try service.unregister() }
            refresh()
        } catch {
            status = service.status
            failure = error.localizedDescription
        }
    }

    func refresh() {
        let latest = service.status
        guard latest != status else { return }
        status = latest
        failure = nil
    }

    func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func openLockSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension"),
              NSWorkspace.shared.open(url) else {
            failure = L10n.text("无法打开锁屏设置. 请在系统设置中选择锁屏.",
                                "Couldn't open Lock Screen. Choose Lock Screen in System Settings.")
            return
        }
    }
}
