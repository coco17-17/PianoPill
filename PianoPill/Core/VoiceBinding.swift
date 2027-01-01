import Carbon.HIToolbox
import CoreGraphics
import Foundation

enum VoiceMode: String, CaseIterable {
    case dictation, shortcut, hold

    var title: String {
        switch self {
        case .dictation: L10n.text("系统听写", "System Dictation")
        case .shortcut: L10n.text("点按快捷键", "Tap Shortcut")
        case .hold: L10n.text("按住说话", "Push to Talk")
        }
    }
}

struct VoiceBinding: Equatable {
    struct Key: Identifiable {
        let id: CGKeyCode
        let name: String
        init(_ code: Int, _ name: String) {
            id = CGKeyCode(code)
            self.name = name
        }

        var title: String {
            switch Int(id) {
            case kVK_RightOption: L10n.text("右侧 Option", name)
            case kVK_RightCommand: L10n.text("右侧 Command", name)
            case kVK_RightControl: L10n.text("右侧 Control", name)
            case kVK_Space: L10n.text("空格", name)
            default: name
            }
        }
    }

    static let modifiers: [(name: String, flag: CGEventFlags)] = [
        ("Fn", .maskSecondaryFn), ("Control", .maskControl), ("Option", .maskAlternate),
        ("Shift", .maskShift), ("Command", .maskCommand)
    ]
    static let singleKeys = [Key(kVK_RightOption, "Right Option"), Key(kVK_RightCommand, "Right Command"),
                              Key(kVK_RightControl, "Right Control"), Key(kVK_Function, "Fn")]
    static let keys: [Key] = {
        let codes = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F,
                     kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L,
                     kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R,
                     kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X,
                     kVK_ANSI_Y, kVK_ANSI_Z]
        let letters = zip(codes, "ABCDEFGHIJKLMNOPQRSTUVWXYZ").map { Key($0, String($1)) }
        let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8,
                         kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15,
                         kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
            .enumerated().map { Key($0.element, "F\($0.offset + 1)") }
        return singleKeys + [Key(kVK_Space, "Space")] + letters + functions
    }()

    var keyCode = CGKeyCode(kVK_ANSI_D)
    var flags: CGEventFlags = .maskSecondaryFn
    var isStandalone: Bool { Self.singleKeys.contains { $0.id == keyCode } }
    var isValid: Bool {
        guard let key = Self.keys.first(where: { $0.id == keyCode }) else { return false }
        if isStandalone { return flags.isEmpty }
        return !flags.isEmpty || (key.name.hasPrefix("F") && key.name.count > 1)
    }

    static func restore(from defaults: UserDefaults) -> VoiceBinding {
        guard let code = defaults.object(forKey: "voiceKey") as? Int,
              let key = CGKeyCode(exactly: code), keys.contains(where: { $0.id == key }) else { return VoiceBinding() }
        let raw = (defaults.object(forKey: "voiceModifiers") as? NSNumber)?.uint64Value ?? 0
        let allowed = modifiers.reduce(CGEventFlags()) { $0.union($1.flag) }
        return VoiceBinding(keyCode: key, flags: CGEventFlags(rawValue: raw).intersection(allowed))
    }
}
