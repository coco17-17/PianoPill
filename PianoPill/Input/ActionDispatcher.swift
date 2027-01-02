import AppKit
import Carbon.HIToolbox

@MainActor
final class ActionDispatcher {
    enum DictationState { case idle, starting, listening, stopping }

    enum Failure {
        case hint(String)
        case access(AccessKind)

        var message: String {
            switch self {
            case .hint(let text): text
            case .access(.keyboard):
                L10n.text("请在设置与权限中授权发送按键.", "Open Settings & Access to allow keyboard input.")
            case .access(.focus):
                L10n.text("请检查自动显示键盘的权限.", "Check access for automatic keyboard display.")
            case .access(.dictation):
                L10n.text("请检查听写菜单授权, 或改用语音快捷键.",
                          "Check Dictation menu access or choose a voice shortcut.")
            }
        }
    }

    struct Session: Equatable {
        let id = UUID()
        fileprivate let target: EventTarget?
        fileprivate let stopOnly: Bool
    }

    private let sink: EventSink
    private let onFailure: (Failure) -> Void
    private lazy var source: CGEventSource? = {
        let source = CGEventSource(stateID: .privateState)
        source?.localEventsSuppressionInterval = 0
        return source
    }()
    private var active: Session?
    private var hasRepeated = false
    private var releases: [(event: CGEvent, refreshModifiers: Bool)] = []
    private var pendingDictation: Session?
    private var voiceTask: Task<Void, Never>?
    private(set) var dictationState: DictationState = .idle {
        didSet { if oldValue != dictationState { onDictationChange?() } }
    }
    var onDictationChange: (() -> Void)?

    init(sink: EventSink, onFailure: @escaping (Failure) -> Void) {
        self.sink = sink
        self.onFailure = onFailure
    }

    deinit { voiceTask?.cancel() }

    func begin(preservingDictation: Bool = false) -> Session {
        let target = sink.frontmost
        let stopOnly = preservingDictation && pendingDictation != nil && pendingDictation?.target == target
        if !stopOnly { cancelAll() }
        let session = Session(target: target, stopOnly: stopOnly)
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
        guard active == session else { return }
        if pendingDictation != nil {
            active = nil
        } else {
            cancelAll()
        }
    }

    func cancelAll() {
        active = nil
        hasRepeated = false
        pendingDictation = nil
        voiceTask?.cancel()
        voiceTask = nil
        releaseKeys()
        dictationState = .idle
    }

    func perform(_ action: PillAction, in session: Session) {
        guard let shortcut = action.shortcut else { return }
        sendKey(keyCode: CGKeyCode(shortcut.code), flags: shortcut.flags, in: session)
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
                fail(.hint(L10n.text("语音按键已按住 60 秒, 已自动松开.", "Voice shortcut released after 60 seconds.")))
            case .permissionRevoked:
                fail(.access(.keyboard))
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
        guard sink.axTrusted else { return fail(.access(.dictation)) }
        active = nil
        guard dictationState != .stopping else { return false }
        let stopping = session.stopOnly
        voiceTask?.cancel()
        pendingDictation = session
        dictationState = stopping ? .stopping : .starting
        voiceTask = Task { [weak self, sink] in
            guard !Task.isCancelled else { return }
            let result = await sink.startDictation(pid: target.pid, stopping: stopping) { [weak self] in
                self?.pendingDictation == session && sink.axTrusted && sink.frontmost == target
            }
            guard !Task.isCancelled, self?.pendingDictation == session else { return }
            switch result {
            case .pressed, .stopped:
                var confirming = true
                let deadline = ContinuousClock.now.advanced(by: .seconds(2))
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(confirming ? 140 : 500)) } catch { return }
                    guard self?.pendingDictation == session else { return }
                    guard sink.frontmost == target, sink.axTrusted else { self?.cancelAll(); return }
                    let listening = await sink.dictationActive(pid: target.pid)
                    guard !Task.isCancelled, self?.pendingDictation == session else { return }
                    guard sink.frontmost == target, sink.axTrusted else { self?.cancelAll(); return }
                    // 只回读菜单, 不重发动作. 菜单标题可能晚于 AXPress 更新.
                    if confirming, listening != (result == .pressed), ContinuousClock.now < deadline { continue }
                    guard listening == true else {
                        self?.finishDictation()
                        return
                    }
                    confirming = false
                    self?.dictationState = .listening
                }
            case .invalidated:
                self?.fail(sink.frontmost != target || sink.axTrusted ? Self.targetHint : .access(.dictation))
            case .accessDenied:
                self?.fail(sink.frontmost == target ? .access(.dictation) : Self.targetHint)
            case .unavailable:
                self?.fail(.hint(L10n.text("请点入文本框, 检查系统听写或改用已设置的快捷键.",
                                    "Focus a text field. Check Dictation settings or use your configured shortcut.")))
            case .unconfirmed:
                self?.fail(.hint(L10n.text("听写请求未确认, 请先检查当前应用的听写状态.",
                                    "No confirmation. Check the Dictation status in the active app.")))
            }
        }
        return true
    }

    private func finishDictation() {
        pendingDictation = nil
        voiceTask = nil
        dictationState = .idle
    }

    private var physicalFlags: CGEventFlags {
        VoiceModifiers.physical(sink.hardwareFlags, isDown: sink.isKeyDown)
    }

    private func press(_ keyCode: CGKeyCode, flags: CGEventFlags, in session: Session, pressModifiers: Bool = false) -> Bool {
        guard sink.canPost else { return fail(.access(.keyboard)) }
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
            // 普通键抬起时恢复按下前的状态. HID 此时可能已经回显本次合成的修饰键.
            up.flags = pressModifiers ? synthetic : physical
            if down.type == .flagsChanged {
                // 保留系统生成的左右修饰键标记, 不为实体按键创建释放事件.
                synthetic.formUnion(modifier)
            }
            down.flags = synthetic.union(physical)
            guard sink.frontmost == target else { return fail(Self.targetHint) }
            guard sink.canPost else { return fail(.access(.keyboard)) }
            releases.append((up, refreshModifiers: pressModifiers))
            sink.post(down)
        }
        return active == session
    }

    private func releaseKeys() {
        let owned = releases.reversed()
        releases.removeAll()
        for (event, refreshModifiers) in owned {
            if refreshModifiers { event.flags.formUnion(physicalFlags) }
            event.timestamp = DispatchTime.now().uptimeNanoseconds
            sink.post(event)
        }
    }

    private static var targetHint: Failure {
        .hint(L10n.text("前台目标无效或已切换, 请回到目标应用后重试.",
                  "The active app changed or closed. Return to the app and try again."))
    }

    private static var creationHint: Failure {
        .hint(L10n.text("无法创建按键事件, 请重试.", "Couldn't create a key event. Try again."))
    }

    private static var physicalHint: Failure {
        .hint(L10n.text("请先松开实体键盘上对应的按键.", "Release the matching physical key first."))
    }

    @discardableResult
    private func fail(_ failure: Failure) -> Bool {
        cancelAll()
        onFailure(failure)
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
        case .keyboard, .clipboard, .theme: nil
        }
    }
}
