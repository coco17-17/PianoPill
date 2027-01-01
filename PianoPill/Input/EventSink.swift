import AppKit

struct EventTarget: Equatable {
    let pid: pid_t
    let launchDate: Date?
}

enum VoiceLimit { case permissionRevoked, timeout, cancelled }

@MainActor
protocol EventSink: AnyObject {
    var frontmost: EventTarget? { get }
    var canPost: Bool { get }
    var axTrusted: Bool { get }
    var hardwareFlags: CGEventFlags { get }
    func isKeyDown(_ code: CGKeyCode) -> Bool
    func post(_ event: CGEvent)
    func waitForVoiceLimit() async -> VoiceLimit
    func dictationActive(pid: pid_t) async -> Bool?
    func startDictation(pid: pid_t, stopping: Bool, authorize: @escaping @MainActor @Sendable () -> Bool) async -> DictationResult
}

@MainActor
final class SystemEventSink: EventSink {
    var spotlightTarget: EventTarget?

    var frontmost: EventTarget? {
        if let spotlightTarget {
            guard let app = NSRunningApplication(processIdentifier: spotlightTarget.pid), !app.isTerminated,
                  app.bundleIdentifier == "com.apple.Spotlight", app.launchDate == spotlightTarget.launchDate else { return nil }
            return spotlightTarget
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              !app.isTerminated, app.processIdentifier > 0,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return EventTarget(pid: app.processIdentifier, launchDate: app.launchDate)
    }

    var canPost: Bool { Permissions.canPost }
    var axTrusted: Bool {
        let target = spotlightTarget == nil ? AccessTarget.frontmost : AccessTarget(id: "com.apple.Spotlight", name: "Spotlight")
        return Permissions.menuAccess(for: target)
    }
    var hardwareFlags: CGEventFlags {
        CGEventSource.flagsState(.hidSystemState).subtracting(.maskNonCoalesced)
    }

    func isKeyDown(_ code: CGKeyCode) -> Bool {
        CGEventSource.keyState(.hidSystemState, key: code)
    }

    func post(_ event: CGEvent) {
        // 从系统键盘事件入口投递虚拟键码, 保留当前输入法的组词与候选处理.
        event.post(tap: .cghidEventTap)
    }

    nonisolated func waitForVoiceLimit() async -> VoiceLimit {
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        while ContinuousClock.now < deadline {
            do {
                try await Task.sleep(for: .milliseconds(250))
            } catch {
                return .cancelled
            }
            if !Permissions.canPost { return .permissionRevoked }
        }
        return .timeout
    }

    func dictationActive(pid: pid_t) async -> Bool? {
        guard !Task.isCancelled, let target = frontmost, target.pid == pid, axTrusted else { return nil }
        let active = await DictationMenu().active(pid: pid)
        guard !Task.isCancelled, frontmost == target, axTrusted else { return nil }
        return active
    }

    nonisolated func startDictation(pid: pid_t, stopping: Bool, authorize: @escaping @MainActor @Sendable () -> Bool) async -> DictationResult {
        await DictationMenu().start(pid: pid, stopping: stopping, authorize: authorize)
    }
}
