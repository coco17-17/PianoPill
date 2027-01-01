import AppKit
import Carbon.HIToolbox

@MainActor
final class ActionDispatcher {
    struct Session: Equatable {
        let id = UUID()
        fileprivate let target: EventTarget?
    }

    private let sink: EventSink
    private let onFailure: (String) -> Void
    private lazy var source: CGEventSource? = {
        let source = CGEventSource(stateID: .privateState)
        source?.localEventsSuppressionInterval = 0
        return source
    }()
    private var active: Session?
    private var hasRepeated = false
    private var releases: [CGEvent] = []
    private var pendingDictation: Session?
    private var voiceTask: Task<Void, Never>?

    init(sink: EventSink, onFailure: @escaping (String) -> Void) {
        self.sink = sink
        self.onFailure = onFailure
    }

    func begin() -> Session {
        cancelAll()
        let session = Session(target: sink.frontmost)
        active = session
        return session
    }

    func isCurrent(_ session: Session) -> Bool {
        guard active == session else { return false }
        guard let target = session.target, target == sink.frontmost else {
            cancelAll()
            return false
        }
        return true
    }

    func targets(_ pid: pid_t) -> Bool {
        active?.target?.pid == pid || pendingDictation?.target?.pid == pid
    }

    func end(_ session: Session) {
        if active == session { cancelAll() }
    }

    func cancelAll() {
        active = nil
        hasRepeated = false
        pendingDictation = nil
        voiceTask?.cancel()
        voiceTask = nil
        releaseKeys()
    }

    func perform(_ action: PillAction, in session: Session, repeating: Bool = false) {
        guard let shortcut = action.shortcut else { return }
        sendKey(keyCode: CGKeyCode(shortcut.code), flags: shortcut.flags, in: session, repeating: repeating)
    }

    @discardableResult
    func sendKey(keyCode: CGKeyCode, flags: CGEventFlags = [], in session: Session, repeating: Bool = false) -> Bool {
        guard active == session, releases.isEmpty, !hasRepeated || repeating else { return false }
        if repeating {
            let arrow = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow].contains(Int(keyCode))
            guard arrow || (Int(keyCode) == kVK_Delete && flags.isEmpty) else { return false }
        }
        guard press(keyCode, flags: flags, in: session) else { return false }
        releaseKeys()
        if repeating {
            hasRepeated = true
        } else {
            end(session)
        }
        return true
    }

    @discardableResult
    func voiceShortcut(keyCode: CGKeyCode, flags: CGEventFlags, hold: Bool, in session: Session) -> Bool {
        guard active == session, releases.isEmpty, !hasRepeated else { return false }
        guard press(keyCode, flags: flags, in: session, pressModifiers: true) else { return false }
        guard hold else {
            end(session)
            return true
        }
        voiceTask = Task { [weak self, sink] in
            guard !Task.isCancelled else { return }
            let limit = await sink.waitForVoiceLimit()
            guard !Task.isCancelled, let self, active == session else { return }
            switch limit {
            case .timeout:
                fail(L10n.text("语音按键已按住 60 秒, 已自动松开.", "Voice shortcut released after 60 seconds."))
            case .permissionRevoked:
                fail(Self.eventAccessHint)
            case .cancelled:
                break
            }
        }
        return true
    }

    @discardableResult
    func startDictation(in session: Session) -> Bool {
        guard active == session, releases.isEmpty, !hasRepeated else { return false }
        guard let target = session.target, target == sink.frontmost else { return fail(Self.targetHint) }
        guard sink.axTrusted else { return fail(Self.accessibilityHint) }
        active = nil
        pendingDictation = session
        voiceTask = Task { [weak self, sink] in
            guard !Task.isCancelled else { return }
            let result = await sink.startDictation(pid: target.pid) { [weak self] in
                self?.pendingDictation == session && sink.axTrusted && sink.frontmost == target
            }
            guard !Task.isCancelled, let self, pendingDictation == session else { return }
            pendingDictation = nil
            voiceTask = nil
            switch result {
            case .pressed:
                break
            case .invalidated:
                onFailure(sink.axTrusted ? Self.targetHint : Self.accessibilityHint)
            case .unavailable:
                onFailure(L10n.text("请点入文本框, 检查系统听写或改用已设置的快捷键.",
                                    "Focus a text field. Check Dictation settings or use your configured shortcut."))
            case .unconfirmed:
                onFailure(L10n.text("听写请求未确认, 请先检查当前应用的听写状态.",
                                    "No confirmation. Check the Dictation status in the active app."))
            }
        }
        return true
    }

    private var physicalFlags: CGEventFlags {
        VoiceModifiers.physical(sink.hardwareFlags, isDown: sink.isKeyDown)
    }

    private func press(_ keyCode: CGKeyCode, flags: CGEventFlags, in session: Session, pressModifiers: Bool = false) -> Bool {
        guard sink.canPost else { return fail(Self.eventAccessHint) }
        guard let target = session.target, target == sink.frontmost else { return fail(Self.targetHint) }
        guard let source else { return fail(Self.creationHint) }
        let physical = physicalFlags
        guard physical.intersection(VoiceModifiers.mask).isSubset(of: flags),
              !sink.isKeyDown(keyCode) else { return fail(Self.physicalHint) }
        var synthetic: CGEventFlags = pressModifiers ? [] : flags
        let modifiers = pressModifiers ? VoiceModifiers.sequence(for: flags, excluding: physical) : []
        let keys = modifiers + [keyCode]
        for code in keys {
            guard active == session else { return false }
            guard !sink.isKeyDown(code), physicalFlags == physical else { return fail(Self.physicalHint) }
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else {
                return fail(Self.creationHint)
            }
            let modifier = down.flags.subtracting(up.flags)
            up.flags = synthetic
            if down.type == .flagsChanged {
                // 保留系统生成的左右修饰键标记, 不为实体按键创建释放事件.
                synthetic.formUnion(modifier)
            }
            down.flags = synthetic.union(physical)
            guard sink.frontmost == target else { return fail(Self.targetHint) }
            guard sink.canPost else { return fail(Self.eventAccessHint) }
            releases.append(up)
            sink.post(down)
        }
        return active == session
    }

    private func releaseKeys() {
        let owned = releases.reversed()
        releases.removeAll()
        for event in owned {
            event.flags.formUnion(physicalFlags)
            event.timestamp = DispatchTime.now().uptimeNanoseconds
            sink.post(event)
        }
    }

    private static var eventAccessHint: String {
        L10n.text("请从 PianoPill 菜单打开设置与权限, 授权发送事件后重试.",
                  "Open Settings & Access in the PianoPill menu and allow event posting.")
    }

    private static var accessibilityHint: String {
        L10n.text("请在辅助功能中允许 PianoPill 控制听写菜单, 或改用语音快捷键.",
                  "Allow PianoPill in Accessibility to use the Dictation menu, or choose a voice shortcut.")
    }

    private static var targetHint: String {
        L10n.text("前台目标无效或已切换, 请回到目标应用后重试.",
                  "The active app changed or closed. Return to the app and try again.")
    }

    private static var creationHint: String {
        L10n.text("无法创建按键事件, 请重试.", "Couldn't create a key event. Try again.")
    }

    private static var physicalHint: String {
        L10n.text("请先松开实体键盘上对应的按键.", "Release the matching physical key first.")
    }

    @discardableResult
    private func fail(_ message: String) -> Bool {
        cancelAll()
        onFailure(message)
        return false
    }
}

private extension PillAction {
    var shortcut: (code: Int, flags: CGEventFlags)? {
        switch self {
        case .selectAll: (kVK_ANSI_A, .maskCommand)
        case .copy: (kVK_ANSI_C, .maskCommand)
        case .paste: (kVK_ANSI_V, .maskCommand)
        case .undo: (kVK_ANSI_Z, .maskCommand)
        case .redo: (kVK_ANSI_Z, [.maskShift, .maskCommand])
        case .enter: (kVK_Return, [])
        case .backspace: (kVK_Delete, [])
        case .lineEnd: (kVK_RightArrow, .maskCommand)
        case .keyboard: nil
        }
    }
}
