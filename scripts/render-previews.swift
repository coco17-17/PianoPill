import ServiceManagement
import SwiftUI

// Render the production views without touching the system clipboard, login items or input source.
@MainActor
private final class SampleClipboard: ClipboardSource {
    var access: ClipboardAccess { .allowed }
    var changeCount = 0
    var types: Set<NSPasteboard.PasteboardType> { [.string] }
    var changed: (@MainActor @Sendable () -> Void)?
    var text = "" {
        didSet {
            changeCount += 1
            changed?()
        }
    }

    func readText() -> String? { text }
    func write(_ text: String) -> Int? { nil }
    func observe(after count: Int, changed: @escaping @MainActor @Sendable () -> Void) -> Task<Void, Never> {
        self.changed = changed
        return Task {}
    }
}

private struct SampleLogin: LoginItemService {
    let status = SMAppService.Status.enabled
    func register() {}
    func unregister() {}
}

@MainActor
private final class SampleInput: KeyboardSourceProvider {
    let source = L10n.isChinese
        ? KeyboardSource(id: "com.apple.inputmethod.SCIM.ITABC", name: "简体拼音", languages: ["zh-Hans"])
        : KeyboardSource(id: "com.apple.keylayout.ABC", name: "ABC", languages: ["en"])
    var current: KeyboardSource? { source }
    var available: [KeyboardSource] { [source] }
    var onChange: (() -> Void)?
    func select(id: String) -> Int32 { 0 }
}

@main
@MainActor
struct Previews {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard let icon = NSImage(contentsOfFile: "PianoPill/Resources/PianoPill.icns") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        app.applicationIconImage = icon
        app.appearance = NSAppearance(named: .aqua)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let input = SampleInput()
        let settings = SettingsView(preferences: Preferences(defaults: defaults), diagnostics: Diagnostics(),
                                    sources: InputSources(provider: input, defaults: defaults),
                                    loginItem: LoginItem(service: SampleLogin(), defaults: defaults),
                                    onReset: {}, onLanguage: {}, onAccess: { _ in })
        try capture(settings.environment(\.controlActiveState, .key).background(Color(nsColor: .windowBackgroundColor)),
                    name: "settings")

        let board = SampleClipboard()
        let history = ClipboardHistory(source: board)
        board.text = L10n.text("会议室 B, 下午两点", "Meeting room B, 2 PM")
        history.start()
        board.text = "PianoPill"
        board.text = L10n.text("周五前确认演示时间", "Confirm the demo time by Friday")
        board.text = L10n.text("明天见, 记得带上平板.", "See you tomorrow. Bring your tablet.")
        try capture(ClipboardHistoryView(history: history) {}, name: "clipboard")

        let menu = ShortcutView(frame: CGRect(origin: .zero, size: ShortcutView.size))
        let size = HandleSize.medium.size
        let panel = NSView(frame: CGRect(x: 0, y: 0, width: menu.bounds.width + 10 + size.width,
                                         height: menu.bounds.height))
        let handle = EdgeHandle(frame: CGRect(x: panel.bounds.width - size.width,
                                               y: panel.bounds.midY - size.height / 2,
                                               width: size.width, height: size.height))
        handle.menuOpen = true
        panel.addSubview(menu)
        panel.addSubview(handle)
        try capture(panel, name: "shortcuts")

        let screen = CGRect(x: 0, y: 0, width: 1152, height: 800)
        for split in [false, true] {
            app.appearance = NSAppearance(named: split ? .darkAqua : .aqua)
            let frames = KeyboardLayout.frames(in: screen, split: split)
            let bounds = frames.values.reduce(CGRect.null) { $0.union($1) }
            let keyboard = NSView(frame: CGRect(origin: .zero, size: bounds.size))
            for (part, rect) in frames {
                let view = KeyboardView(part: part, frame: rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY))
                view.update(sourceName: input.source.name, chinese: L10n.isChinese,
                            shift: false, command: false, speaking: false)
                keyboard.addSubview(view)
            }
            try capture(keyboard, name: split ? "split" : "keyboard")
        }
    }

    static func capture(_ content: some View, name: String) throws {
        let controller = NSHostingController(rootView: content)
        let window = NSWindow(contentViewController: controller)
        window.appearance = NSApp.appearance
        window.isReleasedWhenClosed = false
        let host = controller.view
        host.setFrameSize(host.fittingSize)
        host.layoutSubtreeIfNeeded()
        try withExtendedLifetime(window) { try capture(host, name: name) }
    }

    static func capture(_ view: NSView, name: String) throws {
        let size = view.bounds.size
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                      pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = size
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        view.displayIgnoringOpacity(view.bounds, in: context)
        NSGraphicsContext.restoreGraphicsState()
        let language = L10n.isChinese ? "zh" : "en"
        let output = URL(fileURLWithPath: "docs/images/\(name)-\(language).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: output)
    }
}
