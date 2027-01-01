import AppKit
@preconcurrency import ApplicationServices

enum AccessKind: String {
    case keyboard, dictation, focus

    var title: String {
        switch self {
        case .keyboard: L10n.text("键盘输入", "Keyboard input")
        case .dictation: L10n.text("系统听写菜单", "Dictation menu")
        case .focus: L10n.text("自动显示键盘", "Auto-show keyboard")
        }
    }
}

struct AccessTarget: Equatable {
    let id: String
    let name: String

    @MainActor static var frontmost: AccessTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
              let id = app.bundleIdentifier, !id.isEmpty else { return nil }
        return AccessTarget(id: id, name: app.localizedName ?? id)
    }
}

@MainActor
enum Permissions {
    nonisolated static var canPost: Bool { CGPreflightPostEventAccess() }

    // 部分 27.3 测试版没有按 App 授权的公开常量. 同时兼容较早的构建 SDK.
    private static let targetKey: String? = {
        guard #available(macOS 27.3, *),
              let bundle = CFBundleGetBundleWithIdentifier("com.apple.HIServices" as CFString),
              let address = CFBundleGetDataPointerForName(bundle, "kAXTrustedCheckOptionTargetBundleIdentifier" as CFString)
        else { return nil }
        return address.load(as: Unmanaged<CFString>.self).takeUnretainedValue() as String
    }()

    static var supportsAppSelection: Bool { targetKey != nil }

    static var controlPane: String {
        if supportsAppSelection {
            return L10n.text("系统与 App 保护覆盖", "System & App Protection Override")
        }
        if #available(macOS 27, *) {
            return L10n.text("设备控制和数据访问", "Device Control and Data Access")
        }
        return L10n.text("辅助功能", "Accessibility")
    }

    static func menuAccess(for target: AccessTarget?) -> Bool {
        guard let targetKey else { return AXIsProcessTrustedWithOptions(nil) }
        guard let target else { return false }
        return AXIsProcessTrustedWithOptions([targetKey: target.id] as CFDictionary)
    }

    static func openPrivacy() -> Bool {
        let pane = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        let urls = supportsAppSelection ? [pane] : [pane + "?Privacy_Accessibility", pane]
        return urls.compactMap(URL.init(string:)).contains { NSWorkspace.shared.open($0) }
    }
}
