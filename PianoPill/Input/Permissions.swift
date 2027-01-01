@preconcurrency import ApplicationServices

@MainActor
enum Permissions {
    nonisolated static var canPost: Bool { CGPreflightPostEventAccess() }
    static var axTrusted: Bool { AXIsProcessTrustedWithOptions(nil) }

    static var controlPane: String {
        if #available(macOS 27.3, *) {
            return L10n.text("系统与 App 保护覆盖", "System & App Protection Override")
        }
        return L10n.text("辅助功能", "Accessibility")
    }

    static func requestMenuAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    @discardableResult
    static func requestPostAccess() -> Bool {
        CGRequestPostEventAccess()
    }
}
