import AppKit
@preconcurrency import ApplicationServices

enum InputFocus: Equatable {
    case inactive, editor, spotlight(EventTarget)

    static func destination(_ owner: EventTarget, observing pid: pid_t, bundleID: String?,
                            permitted: (AccessTarget) -> Bool) -> InputFocus {
        guard owner.pid > 0, owner.pid != getpid() else { return .inactive }
        if bundleID == "com.apple.Spotlight" {
            let target = AccessTarget(id: "com.apple.Spotlight", name: "Spotlight")
            return permitted(target) ? .spotlight(owner) : .inactive
        }
        return owner.pid == pid ? .editor : .inactive
    }
}

@MainActor
final class FocusedInputObserver {
    var onChange: ((InputFocus) -> Void)?
    private let sink: EventSink
    private let makeSource: (pid_t, Bool) -> any InputFocusSource
    private var task: Task<Void, Never>?
    private var target: EventTarget?
    private var editing = false

    convenience init() {
        self.init(sink: SystemEventSink()) { AXInputFocusSource(pid: $0, includeCurrent: $1) }
    }

    init(sink: EventSink, makeSource: @escaping (pid_t, Bool) -> any InputFocusSource) {
        self.sink = sink
        self.makeSource = makeSource
    }

    deinit { task?.cancel() }

    private var authorizedTarget: EventTarget? {
        guard let app = sink.frontmost, app.pid > 0, app.pid != getpid(),
              sink.axTrusted, sink.frontmost == app else { return nil }
        return app
    }

    func start(includeCurrent: Bool = true) {
        let app = authorizedTarget
        guard app != target else { return }
        reset()
        guard let app else { return }
        target = app
        let source = makeSource(app.pid, includeCurrent)
        task = Task { [weak self] in
            guard !Task.isCancelled else { return }
            if self?.authorizedTarget == app {
                await source.install()
                // 搜索按钮变为输入框时可能没有新通知. 通知和复查共用容量为 1 的队列.
                let poll = Task { [signal = source.signal] in
                    signal.yield()
                    try await Task.sleep(for: .milliseconds(100))
                    while !Task.isCancelled {
                        signal.yield()
                        try await Task.sleep(for: .milliseconds(450))
                    }
                }
                for await _ in source.events {
                    guard !Task.isCancelled, self?.authorizedTarget == app else { break }
                    let change = await source.readChange()
                    guard !Task.isCancelled, self?.authorizedTarget == app else { break }
                    if let change {
                        self?.editing = change != .inactive
                        self?.onChange?(change)
                    }
                }
                poll.cancel()
                await source.remove()
            }
            if !Task.isCancelled { self?.reset() }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        target = nil
        editing = false
    }

    private func reset() {
        let wasEditing = editing
        stop()
        if wasEditing { onChange?(.inactive) }
    }
}

protocol InputFocusSource: Sendable {
    var events: AsyncStream<Void> { get }
    var signal: AsyncStream<Void>.Continuation { get }
    func install() async
    func readChange() async -> InputFocus?
    func remove() async
}

struct InputFocusHistory<Field: Equatable> {
    private var field: Field?
    private var focus = InputFocus.inactive
    private var includeCurrent: Bool

    init(includeCurrent: Bool) {
        self.includeCurrent = includeCurrent
    }

    mutating func receive(_ next: Field?, as destination: InputFocus = .editor) -> InputFocus? {
        let change: InputFocus = next == nil ? .inactive : destination
        defer {
            field = next
            focus = change
            includeCurrent = true
        }
        guard includeCurrent, field != next || focus != change else { return nil }
        return change
    }
}

private actor AXInputFocusSource: InputFocusSource {
    let events: AsyncStream<Void>
    let signal: AsyncStream<Void>.Continuation
    private let pid: pid_t
    private lazy var app = AXUIElementCreateApplication(pid)
    private lazy var system = AXUIElementCreateSystemWide()
    private var observer: AXObserver?
    private var history: InputFocusHistory<AXUIElement>

    init(pid: pid_t, includeCurrent: Bool) {
        self.pid = pid
        history = InputFocusHistory(includeCurrent: includeCurrent)
        (events, signal) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    func install() async {
        guard !Task.isCancelled, AXUIElementSetMessagingTimeout(app, 0.1) == .success else { return }
        var result: AXObserver?
        let status = AXObserverCreate(pid, { _, _, _, context in
            guard let context else { return }
            Unmanaged<AXInputFocusSource>.fromOpaque(context).takeUnretainedValue().signal.yield()
        }, &result)
        guard status == .success, let result, !Task.isCancelled,
              AXObserverAddNotification(result, app, kAXFocusedUIElementChangedNotification as CFString,
                                        Unmanaged.passUnretained(self).toOpaque()) == .success else { return }
        observer = result
        await MainActor.run {
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(result), .commonModes)
        }
    }

    func remove() async {
        signal.finish()
        guard let observer else { return }
        // 先从回调所在的主循环移除事件源, 再释放回调上下文.
        await MainActor.run {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        AXObserverRemoveNotification(observer, app, kAXFocusedUIElementChangedNotification as CFString)
        self.observer = nil
    }

    private func focusedElement(_ root: AXUIElement) -> (AXError, AXUIElement?) {
        var focus: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focus)
        guard status == .success, let focus, CFGetTypeID(focus) == AXUIElementGetTypeID() else { return (status, nil) }
        return (status, (focus as! AXUIElement))
    }

    func readChange() async -> InputFocus? {
        guard !Task.isCancelled else { return nil }
        // Spotlight 不一定是工作区的前台 App. 系统对象上的超时会影响整个进程.
        var (status, field) = focusedElement(system)
        if status == .cannotComplete {
            do { try await Task.sleep(for: .milliseconds(75)) } catch { return nil }
            (status, field) = focusedElement(system)
        }
        if field == nil {
            guard !Task.isCancelled, AXUIElementSetMessagingTimeout(app, 0.1) == .success else { return nil }
            (status, field) = focusedElement(app)
        }
        if status == .noValue { return history.receive(nil) }
        guard let field, !Task.isCancelled else { return nil }
        var owner: pid_t = 0
        guard AXUIElementGetPid(field, &owner) == .success, owner > 0, owner != getpid() else {
            return history.receive(nil)
        }
        let destination = await Self.destination(owner: owner, observing: pid)
        guard destination != .inactive else { return history.receive(nil) }
        guard !Task.isCancelled, AXUIElementSetMessagingTimeout(field, 0.1) == .success else { return nil }
        let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXEnabledAttribute,
                          NSAccessibility.Attribute.containsProtectedContent.rawValue]
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(field, attributes as CFArray, [], &values) == .success,
              let data = values as? [Any], data.count == attributes.count, !Task.isCancelled else { return nil }
        guard let editable = FocusedInputObserver.editable(
            role: data[0] as? String, subrole: data[1] as? String,
            enabled: FocusedInputObserver.enabledState(data[2]), protected: data[3] as? Bool, writable: isWritable(field)
        ) else { return nil }
        if case .spotlight = destination, await Self.destination(owner: owner, observing: pid) != destination {
            return history.receive(nil)
        }
        return history.receive(editable ? field : nil, as: destination)
    }

    @MainActor
    private static func destination(owner: pid_t, observing pid: pid_t) -> InputFocus {
        guard let app = NSRunningApplication(processIdentifier: owner), !app.isTerminated,
              app.processIdentifier == owner else { return .inactive }
        let target = EventTarget(pid: owner, launchDate: app.launchDate)
        return InputFocus.destination(target, observing: pid, bundleID: app.bundleIdentifier) {
            Permissions.menuAccess(for: $0)
        }
    }

    private func isWritable(_ field: AXUIElement) -> Bool? {
        // 只查询能否写入. 不取出控件内容.
        var writable = DarwinBoolean(false)
        switch AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &writable) {
        case .success: return writable.boolValue
        case .attributeUnsupported: return false
        default: return nil
        }
    }
}

extension FocusedInputObserver {
    nonisolated static func enabledState(_ value: Any) -> Bool? {
        if let flag = value as? Bool { return flag }
        // 某些可编辑的 NSTextView 不提供 AXEnabled. 仍须通过下方的可写性检查.
        let raw = value as CFTypeRef
        guard CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var error = AXError.failure
        guard AXValueGetValue(raw as! AXValue, .axError, &error), error == .attributeUnsupported else { return nil }
        return true
    }

    nonisolated static func editable(role: String?, subrole: String?, enabled: Bool?, protected: Bool?,
                                     writable: @autoclosure () -> Bool?) -> Bool? {
        guard enabled == true, protected != true,
              role == kAXTextFieldRole || role == kAXTextAreaRole || role == kAXComboBoxRole else { return false }
        let kind = subrole?.lowercased() ?? ""
        guard !kind.contains("secure"), !kind.contains("password") else { return false }
        return writable()
    }
}
