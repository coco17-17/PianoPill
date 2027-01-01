import ApplicationServices
import Carbon.HIToolbox
import Foundation
import IOKit.hidsystem

enum VoiceModifiers {
    private static let primary: [(CGEventFlags, Int, Int32)] = [
        (.maskControl, kVK_Control, NX_DEVICELCTLKEYMASK),
        (.maskAlternate, kVK_Option, NX_DEVICELALTKEYMASK),
        (.maskShift, kVK_Shift, NX_DEVICELSHIFTKEYMASK),
        (.maskCommand, kVK_Command, NX_DEVICELCMDKEYMASK),
        (.maskSecondaryFn, kVK_Function, 0)
    ]
    private static let all = primary + [
        (.maskControl, kVK_RightControl, NX_DEVICERCTLKEYMASK),
        (.maskAlternate, kVK_RightOption, NX_DEVICERALTKEYMASK),
        (.maskShift, kVK_RightShift, NX_DEVICERSHIFTKEYMASK),
        (.maskCommand, kVK_RightCommand, NX_DEVICERCMDKEYMASK)
    ]

    static func physical(_ flags: CGEventFlags, isDown: (CGKeyCode) -> Bool) -> CGEventFlags {
        var result = flags.intersection(.maskAlphaShift)
        for (flag, code, side) in all where flags.contains(flag) && isDown(CGKeyCode(code)) {
            result.formUnion(flag)
            result.formUnion(CGEventFlags(rawValue: UInt64(side)))
        }
        return result
    }

    static let mask = primary.reduce(CGEventFlags()) { $0.union($1.0) }

    static func sequence(for flags: CGEventFlags, excluding hardware: CGEventFlags) -> [CGKeyCode] {
        let needed = flags.subtracting(hardware)
        return primary.compactMap { flag, key, _ in needed.contains(flag) ? CGKeyCode(key) : nil }
    }
}

enum DictationResult { case pressed, unavailable, unconfirmed, invalidated, accessDenied }

struct DictationMenu {
    private let deadline = ContinuousClock.now.advanced(by: .seconds(1))

    static func isEdit(_ title: String) -> Bool {
        ["edit", "编辑", "編輯", "編集"].contains(normalized(title))
    }

    static func isDictation(_ title: String) -> Bool {
        ["start dictation", "stop dictation", "开始听写", "停止听写", "啟動聽寫", "開始聽寫",
         "停止聽寫", "音声入力を開始", "音声入力を停止"].contains(normalized(title))
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".…")))
            .lowercased()
    }

    func start(pid: pid_t, authorize: @MainActor @Sendable () -> Bool) async -> DictationResult {
        do {
            return try await perform(pid: pid, authorize: authorize)
        } catch {
            return .accessDenied
        }
    }

    private enum MenuError: Error { case denied }

    private func perform(pid: pid_t, authorize: @MainActor @Sendable () -> Bool) async throws -> DictationResult {
        let app = AXUIElementCreateApplication(pid)
        guard let bar = try read(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let edit = try children(bar as! AXUIElement).first(where: {
                  try Self.isEdit(title($0)) && role($0) == kAXMenuBarItemRole
              }), let menu = try children(edit).first(where: { try role($0) == kAXMenuRole }) else { return .unavailable }
        let choices = try children(menu).filter {
            try Self.isDictation(title($0)) && role($0) == kAXMenuItemRole &&
                read($0, kAXEnabledAttribute) as? Bool == true && read($0, kAXHiddenAttribute) as? Bool != true
        }
        guard choices.count == 1, let item = choices.first else { return .unavailable }
        guard !Task.isCancelled, await authorize(), !Task.isCancelled else { return .invalidated }
        guard ContinuousClock.now < deadline else { return .unavailable }
        // AX 超时也可能已生效. 不补发快捷键, 避免重复切换听写状态.
        switch AXUIElementPerformAction(item, kAXPressAction as CFString) {
        case .success: return .pressed
        case .apiDisabled: return .accessDenied
        case .cannotComplete: return .unconfirmed
        default: return .unavailable
        }
    }

    private func title(_ element: AXUIElement) throws -> String {
        try read(element, kAXTitleAttribute) as? String ?? ""
    }

    private func role(_ element: AXUIElement) throws -> String? {
        try read(element, kAXRoleAttribute) as? String
    }

    private func children(_ element: AXUIElement) throws -> [AXUIElement] {
        try read(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private func read(_ element: AXUIElement, _ attribute: String) throws -> CFTypeRef? {
        guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
        let timeout = AXUIElementSetMessagingTimeout(element, 0.15)
        if timeout == .apiDisabled { throw MenuError.denied }
        guard timeout == .success else { return nil }
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        if result == .apiDisabled { throw MenuError.denied }
        return result == .success ? value : nil
    }
}
