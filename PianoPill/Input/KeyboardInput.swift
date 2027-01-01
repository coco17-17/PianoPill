import Carbon.HIToolbox
import CoreGraphics
import Foundation

@MainActor
final class KeyboardInput {
    private struct Press {
        let session: ActionDispatcher.Session
        let key: KeyboardKey
        let startTime: TimeInterval
        var anchor: CGPoint
        var repeated = false
    }

    private let dispatcher: ActionDispatcher
    private let preferences: Preferences
    private var press: Press?
    private var repeatTask: Task<Void, Never>?
    private(set) var modifiers: CGEventFlags = []
    private var holdingVoice = false
    var speaking: Bool { holdingVoice || dispatcher.dictationState == .listening }
    var pendingVoice: Bool { dispatcher.dictationState == .starting || dispatcher.dictationState == .stopping }
    var onRefresh: (() -> Void)?
    var onClose: (() -> Void)?
    var onSelect: (() -> Void)?
    var onHint: ((String) -> Void)?

    init(dispatcher: ActionDispatcher, preferences: Preferences) {
        self.dispatcher = dispatcher
        self.preferences = preferences
        dispatcher.onDictationChange = { [weak self] in self?.onRefresh?() }
    }

    func begin(_ key: KeyboardKey, at point: CGPoint, time: TimeInterval) {
        if press != nil { cancel() }
        let session = dispatcher.begin(preservingDictation: key == .voice && preferences.voiceMode == .dictation)
        press = Press(session: session, key: key, startTime: time, anchor: point)
        if key == .backspace, modifiers.isEmpty {
            repeatTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: .milliseconds(380))
                    while !Task.isCancelled, self?.press?.session == session {
                        guard self?.repeatDelete(at: ProcessInfo.processInfo.systemUptime) == true else { return }
                        try await Task.sleep(for: .milliseconds(95))
                    }
                } catch { return }
            }
        } else if key == .voice, preferences.voiceMode == .hold {
            holdingVoice = triggerShortcut(hold: true, session: session)
            onRefresh?()
        }
    }

    @discardableResult
    func repeatDelete(at time: TimeInterval) -> Bool {
        guard let press, press.key == .backspace, modifiers.isEmpty,
              time >= press.startTime + 0.380 else { return false }
        guard time < press.startTime + 12,
              dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), in: press.session, repeating: true)
        else { cancel(); return false }
        self.press?.repeated = true
        return true
    }

    func move(to point: CGPoint, time: TimeInterval, inside: Bool) {
        guard var current = press else { return }
        if current.key != .space {
            if !inside { end(inside: false) }
            return
        }
        guard time >= current.startTime + 0.340 else { return }
        let dx = Int((point.x - current.anchor.x) / 14)
        let dy = Int((point.y - current.anchor.y) / 24)
        guard dx != 0 || dy != 0 else { return }
        current.anchor.x += CGFloat(dx * 14)
        current.anchor.y += CGFloat(dy * 24)
        current.repeated = true
        press = current
        let moves = [(dx, kVK_RightArrow, kVK_LeftArrow), (dy, kVK_UpArrow, kVK_DownArrow)]
        for (steps, positive, negative) in moves {
            for _ in 0..<abs(steps) {
                let key = CGKeyCode(steps > 0 ? positive : negative)
                guard dispatcher.sendKey(keyCode: key, flags: modifiers, in: current.session, repeating: true)
                else { cancel(); return }
            }
        }
    }

    func end(inside: Bool) {
        guard let current = press else { return }
        press = nil
        repeatTask?.cancel()
        repeatTask = nil
        holdingVoice = false
        defer {
            dispatcher.end(current.session)
            onRefresh?()
        }
        guard inside, !current.repeated else { modifiers = []; return }
        let flags = modifiers
        modifiers = []
        switch current.key {
        case .shift: modifiers = flags.symmetricDifference(.maskShift)
        case .control: modifiers = flags.symmetricDifference(.maskControl)
        case .option: modifiers = flags.symmetricDifference(.maskAlternate)
        case .command: modifiers = flags.symmetricDifference(.maskCommand)
        case .key(let code): dispatcher.sendKey(keyCode: code, flags: flags, in: current.session)
        case .space: dispatcher.sendKey(keyCode: CGKeyCode(kVK_Space), flags: flags, in: current.session)
        case .backspace: dispatcher.sendKey(keyCode: CGKeyCode(kVK_Delete), flags: flags, in: current.session)
        case .language:
            guard dispatcher.isCurrent(current.session) else {
                onHint?(L10n.text("请先点入需要输入的文本框.", "Focus a text field first."))
                return
            }
            onSelect?()
        case .voice:
            switch preferences.voiceMode {
            case .dictation: dispatcher.startDictation(in: current.session)
            case .shortcut: _ = triggerShortcut(hold: false, session: current.session)
            case .hold: break
            }
        case .split: preferences.split.toggle()
        case .close: onClose?()
        case .handle: break
        }
    }

    func cancel() {
        repeatTask?.cancel()
        repeatTask = nil
        press = nil
        dispatcher.cancelAll()
        modifiers = []
        holdingVoice = false
        onRefresh?()
    }

    private func triggerShortcut(hold: Bool, session: ActionDispatcher.Session) -> Bool {
        let binding = preferences.voiceBinding
        guard binding.isValid else {
            onHint?(L10n.text("请先在设置的语音页配置快捷键.", "Choose a valid shortcut in Voice settings."))
            return false
        }
        return dispatcher.voiceShortcut(keyCode: binding.keyCode, flags: binding.flags, hold: hold, in: session)
    }
}
