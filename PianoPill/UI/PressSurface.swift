import AppKit

@MainActor
class PressSurface: NSView {
    private var mousePressed = false
    fileprivate var fingerPressed = false
    fileprivate var lastDirectTime = -TimeInterval.infinity

    override init(frame: NSRect) {
        super.init(frame: frame)
        addGestureRecognizer(FingerPress())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func pressBegan(at point: CGPoint, time: TimeInterval) {}
    func pressMoved(at point: CGPoint, time: TimeInterval) {}
    func pressEnded(at point: CGPoint, time: TimeInterval) {}
    func pressCancelled() {}

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard !fingerPressed, event.timestamp > lastDirectTime + 0.08, let window else { return }
        mousePressed = true
        pressBegan(at: window.convertPoint(toScreen: event.locationInWindow), time: event.timestamp)
    }

    override func mouseDragged(with event: NSEvent) {
        guard mousePressed, let window else { return }
        pressMoved(at: window.convertPoint(toScreen: event.locationInWindow), time: event.timestamp)
    }

    override func mouseUp(with event: NSEvent) {
        guard mousePressed, let window else { return }
        mousePressed = false
        pressEnded(at: window.convertPoint(toScreen: event.locationInWindow), time: event.timestamp)
    }

    @available(macOS 26, *)
    override func mouseCancelled(with event: NSEvent) { cancelMouse() }

    fileprivate func cancelMouse() {
        guard mousePressed else { return }
        mousePressed = false
        pressCancelled()
    }
}

@MainActor
private final class FingerPress: NSGestureRecognizer, NSGestureRecognizerDelegate {
    private var identity: (any NSObjectProtocol)?
    private var surface: PressSurface? { view as? PressSurface }

    init() {
        super.init(target: nil, action: nil)
        allowedTouchTypes = [.direct]
        delaysPrimaryMouseButtonEvents = true
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                           shouldAttemptToRecognizeWith event: NSEvent) -> Bool {
        event.type == .directTouch || event.type == .gesture
    }

    override func touchesBegan(with event: NSEvent) {
        super.touchesBegan(with: event)
        guard let surface, let window = surface.window else { state = .failed; return }
        let touches = event.touches(matching: .began, in: surface).filter { $0.type == .direct }
        guard identity == nil, touches.count == 1, let touch = touches.first else {
            cancel(at: event.timestamp)
            return
        }
        identity = touch.identity
        surface.cancelMouse()
        surface.fingerPressed = true
        surface.lastDirectTime = event.timestamp
        state = .began
        surface.pressBegan(at: window.convertPoint(toScreen: surface.convert(touch.location(in: surface), to: nil)), time: event.timestamp)
    }

    override func touchesMoved(with event: NSEvent) {
        super.touchesMoved(with: event)
        forward(event, phase: .moved)
    }

    override func touchesEnded(with event: NSEvent) {
        super.touchesEnded(with: event)
        forward(event, phase: .ended)
    }

    override func touchesCancelled(with event: NSEvent) {
        super.touchesCancelled(with: event)
        cancel(at: event.timestamp)
    }

    private func forward(_ event: NSEvent, phase: NSTouch.Phase) {
        guard let surface, let window = surface.window, let identity,
              let touch = event.touches(matching: phase, in: surface).first(where: { identity.isEqual($0.identity) })
        else { cancel(at: event.timestamp); return }
        surface.lastDirectTime = event.timestamp
        let point = window.convertPoint(toScreen: surface.convert(touch.location(in: surface), to: nil))
        if phase == .ended {
            surface.fingerPressed = false
            self.identity = nil
            state = .ended
            surface.pressEnded(at: point, time: event.timestamp)
        } else {
            state = .changed
            surface.pressMoved(at: point, time: event.timestamp)
        }
    }

    private func cancel(at time: TimeInterval) {
        surface?.lastDirectTime = time
        identity = nil
        if surface?.fingerPressed == true {
            surface?.fingerPressed = false
            surface?.pressCancelled()
        }
        state = state == .possible ? .failed : .cancelled
    }

    override func reset() {
        if surface?.fingerPressed == true {
            surface?.fingerPressed = false
            surface?.pressCancelled()
        }
        identity = nil
        super.reset()
    }
}
