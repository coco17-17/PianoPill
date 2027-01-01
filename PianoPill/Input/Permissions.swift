import ApplicationServices

@MainActor
enum Permissions {
    nonisolated static var canPost: Bool { CGPreflightPostEventAccess() }
    static var axTrusted: Bool { AXIsProcessTrustedWithOptions(nil) }

    @discardableResult
    static func requestPostAccess() -> Bool {
        CGRequestPostEventAccess()
    }
}
