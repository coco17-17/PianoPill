import Combine

@MainActor
final class Diagnostics: ObservableObject {
    @Published private(set) var canPost = false
    @Published private(set) var axTrusted = false
    @Published private(set) var target: AccessTarget?

    func captureTarget() {
        target = AccessTarget.frontmost
        checkPermissions()
    }

    func checkPermissions() {
        let post = Permissions.canPost
        let menu = Permissions.menuAccess(for: target)
        if canPost != post { canPost = post }
        if axTrusted != menu { axTrusted = menu }
    }

    func granted(_ kind: AccessKind) -> Bool {
        kind == .keyboard ? canPost : axTrusted
    }

    func needsTarget(_ kind: AccessKind) -> Bool {
        kind != .keyboard && Permissions.supportsAppSelection && target == nil
    }
}
