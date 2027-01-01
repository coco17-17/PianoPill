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

enum DictationResult { case pressed, stopped, unavailable, unconfirmed, invalidated, accessDenied }

struct DictationMenu {
    private enum MenuError: Error { case denied, unavailable }
    private let deadline = ContinuousClock.now.advanced(by: .seconds(1))

    static func isEdit(_ title: String) -> Bool {
        ["edit", "编辑", "編輯", "編集"].contains(normalized(title))
    }

    static func isDictation(_ title: String) -> Bool {
        active(for: title) != nil
    }

    static func active(for title: String) -> Bool? {
        switch normalized(title) {
        case "start dictation", "开始听写", "啟動聽寫", "開始聽寫", "音声入力を開始": false
        case "stop dictation", "停止听写", "停止聽寫", "音声入力を停止": true
        default: nil
        }
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".…")))
            .lowercased()
    }

    func active(pid: pid_t) async -> Bool? {
        guard let choice = try? command(pid: pid), !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
        return choice.active
    }

    func start(pid: pid_t, stopping: Bool, authorize: @MainActor @Sendable () -> Bool) async -> DictationResult {
        do {
            guard let choice = try command(pid: pid) else { return .unavailable }
            guard !Task.isCancelled, await authorize(), !Task.isCancelled else { return .invalidated }
            // 等待授权检查时听写可能已结束, 取消时绝不点击开始项.
            guard let active = try state(of: choice.item), !Task.isCancelled,
                  ContinuousClock.now < deadline else { return .unavailable }
            if stopping && !active { return .stopped }
            guard active == choice.active else { return .unconfirmed }
            // AX 超时也可能已生效. 不补发快捷键, 避免重复切换听写状态.
            switch AXUIElementPerformAction(choice.item, kAXPressAction as CFString) {
            case .success: return active ? .stopped : .pressed
            case .apiDisabled: return .accessDenied
            case .cannotComplete: return .unconfirmed
            default: return .unavailable
            }
        } catch MenuError.denied {
            return .accessDenied
        } catch {
            return .unavailable
        }
    }

    private func command(pid: pid_t) throws -> (item: AXUIElement, active: Bool)? {
        let app = AXUIElementCreateApplication(pid)
        guard let bar = try read(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        let edits = try children(bar as! AXUIElement).filter {
            try Self.isEdit(title($0)) && role($0) == kAXMenuBarItemRole && !hidden($0)
        }
        guard edits.count == 1, let edit = edits.first,
              let menu = try children(edit).first(where: { try role($0) == kAXMenuRole }) else { return nil }
        // 折叠菜单可能不提供可见子项. 此时仍逐项检查隐藏和启用状态.
        let visible = try read(menu, kAXVisibleChildrenAttribute) as? [AXUIElement] ?? []
        let items = visible.isEmpty ? try children(menu) : visible
        var choice: (item: AXUIElement, active: Bool)?
        for item in items {
            guard let active = try state(of: item) else { continue }
            guard choice == nil else { return nil }
            choice = (item, active)
        }
        return choice
    }

    private func state(of item: AXUIElement) throws -> Bool? {
        guard let active = try Self.active(for: title(item)), try role(item) == kAXMenuItemRole,
              try !hidden(item), try read(item, kAXEnabledAttribute) as? Bool == true else { return nil }
        return active
    }

    private func hidden(_ element: AXUIElement) throws -> Bool {
        try read(element, kAXHiddenAttribute) as? Bool == true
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
        guard !Task.isCancelled, ContinuousClock.now < deadline else { throw MenuError.unavailable }
        let timeout = AXUIElementSetMessagingTimeout(element, 0.15)
        if timeout == .apiDisabled { throw MenuError.denied }
        guard timeout == .success else { throw MenuError.unavailable }
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, attribute as CFString, &value) {
        case .success: return value
        case .noValue, .attributeUnsupported: return nil
        case .apiDisabled: throw MenuError.denied
        default: throw MenuError.unavailable
        }
    }
}
