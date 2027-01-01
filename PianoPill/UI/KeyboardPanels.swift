import AppKit

@MainActor
final class KeyboardPanels {
    private struct Drag {
        let start: CGPoint
        let frames: [KeyboardPart: CGRect]
        let bounds: CGRect
    }

    private let input: KeyboardInput
    private let sources: InputSources
    private(set) var panels: [KeyboardPart: PillPanel] = [:]
    var level: NSWindow.Level = .floating {
        didSet {
            if level != oldValue { for panel in panels.values { panel.level = level } }
        }
    }
    private weak var active: KeyboardView?
    private var drag: Drag?
    private var safeArea = CGRect.zero
    var onBegin: (() -> Void)?
    var onMove: (() -> Void)?

    init(input: KeyboardInput, sources: InputSources) {
        self.input = input
        self.sources = sources
    }

    func show(in visibleFrame: CGRect, split: Bool) {
        hide()
        sources.refresh()
        safeArea = visibleFrame.insetBy(dx: 8, dy: 8)
        for (part, frame) in KeyboardLayout.frames(in: visibleFrame, split: split) {
            let view = KeyboardView(part: part, frame: CGRect(origin: .zero, size: frame.size))
            let panel = PillPanel(content: view)
            panel.level = level
            panel.setFrame(frame, display: false)
            panels[part] = panel
            view.onDown = { [weak self, weak view] key, point, time in
                guard let self, let view else { return }
                onBegin?()
                if active != nil { cancel() }
                active = view
                if key == .handle {
                    let frames = panels.mapValues(\.frame)
                    let bounds = frames.values.reduce(CGRect.null) { $0.union($1) }
                    drag = Drag(start: point, frames: frames, bounds: bounds)
                } else {
                    input.begin(key, at: point, time: time)
                }
            }
            view.onDragged = { [weak self, weak view] key, point, time in
                guard let self, let view, active === view else { return }
                if let drag {
                    move(drag, to: point)
                } else {
                    input.move(to: point, time: time, inside: view.key(atScreenPoint: point) == key)
                }
            }
            view.onUp = { [weak self, weak view] key, point, time in
                guard let self, let view, active === view else { return }
                active = nil
                drag = nil
                guard key != .handle else { return }
                let inside = view.key(atScreenPoint: point) == key
                if key == .space { input.move(to: point, time: time, inside: inside) }
                input.end(inside: inside)
            }
            view.onCancel = { [weak self, weak view] in
                guard let self, active === view else { return }
                cancel()
            }
        }
        refresh()
        for panel in panels.values { panel.orderFrontRegardless() }
        onMove?()
    }

    func refresh() {
        let language = sources.current?.language
        for panel in panels.values {
            guard let view = panel.contentView as? KeyboardView else { continue }
            view.update(sourceName: sources.current?.name ?? L10n.text("系统输入法", "System Input"),
                        chinese: language.map { $0 == .chinese },
                        shift: input.modifiers.contains(.maskShift),
                        command: input.modifiers.contains(.maskCommand), speaking: input.speaking,
                        control: input.modifiers.contains(.maskControl),
                        option: input.modifiers.contains(.maskAlternate), pending: input.pendingVoice)
        }
    }

    func cancel() {
        active?.cancelPress()
        active = nil
        drag = nil
        input.cancel()
    }

    func hide() {
        cancel()
        for panel in panels.values { panel.orderOut(nil) }
        panels.removeAll()
    }

    private func move(_ drag: Drag, to point: CGPoint) {
        let dx = min(safeArea.maxX - drag.bounds.maxX, max(safeArea.minX - drag.bounds.minX, point.x - drag.start.x))
        let dy = min(safeArea.maxY - drag.bounds.maxY, max(safeArea.minY - drag.bounds.minY, point.y - drag.start.y))
        for (part, frame) in drag.frames {
            panels[part]?.setFrameOrigin(frame.offsetBy(dx: dx, dy: dy).origin)
        }
        onMove?()
    }
}
