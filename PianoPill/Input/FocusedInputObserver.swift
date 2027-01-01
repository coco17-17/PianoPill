import AppKit
@preconcurrency import ApplicationServices

@MainActor
final class FocusedInputObserver {
    var onChange: ((Bool) -> Void)?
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
            if self?.authorizedTarget == app, await source.install() {
                for await _ in source.events {
                    guard !Task.isCancelled, self?.authorizedTarget == app else { break }
                    let change = await source.readChange()
                    guard !Task.isCancelled, self?.authorizedTarget == app else { break }
                    if let change {
                        self?.editing = change
                        self?.onChange?(change)
                    }
                }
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
        if wasEditing { onChange?(false) }
    }
}

protocol InputFocusSource: Sendable {
    var events: AsyncStream<Void> { get }
    func install() async -> Bool
    func readChange() async -> Bool?
    func remove() async
}

struct InputFocusHistory<Field: Equatable> {
    private var field: Field?
    private var includeCurrent: Bool

    init(includeCurrent: Bool) {
        self.includeCurrent = includeCurrent
    }

    mutating func receive(_ next: Field?) -> Bool? {
        defer {
            field = next
            includeCurrent = true
        }
        guard includeCurrent, field != next else { return nil }
        return next != nil
    }
}

private actor AXInputFocusSource: InputFocusSource {
    let events: AsyncStream<Void>
    private let signal: AsyncStream<Void>.Continuation
    private let pid: pid_t
    private lazy var app = AXUIElementCreateApplication(pid)
    private var observer: AXObserver?
    private var history: InputFocusHistory<AXUIElement>

    init(pid: pid_t, includeCurrent: Bool) {
        self.pid = pid
        history = InputFocusHistory(includeCurrent: includeCurrent)
        (events, signal) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    func install() async -> Bool {
        guard AXUIElementSetMessagingTimeout(app, 0.1) == .success else { return false }
        var result: AXObserver?
        let status = AXObserverCreate(pid, { _, _, _, context in
            guard let context else { return }
            Unmanaged<AXInputFocusSource>.fromOpaque(context).takeUnretainedValue().signal.yield()
        }, &result)
        guard status == .success, let result, !Task.isCancelled,
              AXObserverAddNotification(result, app, kAXFocusedUIElementChangedNotification as CFString,
                                        Unmanaged.passUnretained(self).toOpaque()) == .success else { return false }
        observer = result
        await MainActor.run {
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(result), .commonModes)
        }
        signal.yield()
        return true
    }

    func remove() async {
        guard let observer else { return }
        // 先从回调所在的主循环移除事件源, 再释放回调上下文.
        await MainActor.run {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        signal.finish()
        AXObserverRemoveNotification(observer, app, kAXFocusedUIElementChangedNotification as CFString)
        self.observer = nil
    }

    func readChange() -> Bool? {
        var focus: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focus)
        if status == .noValue { return history.receive(nil) }
        guard status == .success, let focus, CFGetTypeID(focus) == AXUIElementGetTypeID(),
              !Task.isCancelled else { return nil }
        let field = focus as! AXUIElement
        guard AXUIElementSetMessagingTimeout(field, 0.1) == .success else { return nil }
        let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXEnabledAttribute,
                          NSAccessibility.Attribute.containsProtectedContent.rawValue]
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(field, attributes as CFArray, [], &values) == .success,
              let data = values as? [Any], data.count == attributes.count, !Task.isCancelled else { return nil }
        guard let editable = FocusedInputObserver.editable(
            role: data[0] as? String, subrole: data[1] as? String,
            enabled: FocusedInputObserver.enabledState(data[2]), protected: data[3] as? Bool, writable: isWritable(field)
        ) else { return nil }
        return history.receive(editable ? field : nil)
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
