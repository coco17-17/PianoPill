import AppKit
import Carbon.HIToolbox
import XCTest
@testable import PianoPill

@MainActor
final class KeyboardInputTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        let name = "PianoPillTests." + UUID().uuidString
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    func testOneShotModifiersAndLostFocus() throws {
        let sink = RecordingSink()
        let input = KeyboardInput(dispatcher: sink.makeDispatcher(), preferences: Preferences(defaults: try defaults()))
        func tap(_ key: KeyboardKey) {
            input.begin(key, at: .zero, time: 0)
            input.end(inside: true)
            input.end(inside: true)
        }
        tap(.shift)
        tap(.command)
        tap(.key(CGKeyCode(kVK_ANSI_Z)))
        tap(.key(CGKeyCode(kVK_ANSI_N)))
        XCTAssertEqual(sink.events.map(\.flags), [[.maskShift, .maskCommand], [.maskShift, .maskCommand], [], []])
        tap(.shift)
        input.begin(.key(CGKeyCode(kVK_ANSI_A)), at: .zero, time: 0)
        sink.pid = 222
        input.end(inside: true)
        XCTAssertEqual(sink.events.count, 4)
        XCTAssertTrue(input.modifiers.isEmpty)
        input.begin(.key(CGKeyCode(kVK_ANSI_B)), at: .zero, time: 0)
        input.move(to: CGPoint(x: 0, y: 40), time: 0.1, inside: false)
        input.end(inside: true)
        XCTAssertEqual(sink.events.count, 4)
    }

    func testSpaceThresholdsAndNoExtraSpaceAfterMovement() throws {
        let sink = RecordingSink()
        let input = KeyboardInput(dispatcher: sink.makeDispatcher(), preferences: Preferences(defaults: try defaults()))
        input.begin(.space, at: .zero, time: 0)
        input.move(to: CGPoint(x: 15, y: 25), time: 0.339, inside: true)
        XCTAssertTrue(sink.events.isEmpty)
        input.move(to: CGPoint(x: 13, y: 23), time: 0.340, inside: true)
        XCTAssertTrue(sink.events.isEmpty)
        input.move(to: CGPoint(x: 28, y: 24), time: 0.40, inside: false)
        input.move(to: CGPoint(x: 14, y: 0), time: 0.45, inside: false)
        input.end(inside: true)
        XCTAssertEqual(sink.codes, [kVK_RightArrow, kVK_RightArrow, kVK_UpArrow, kVK_LeftArrow, kVK_DownArrow]
            .flatMap { [$0, $0] })
        input.begin(.space, at: .zero, time: 1)
        input.end(inside: true)
        XCTAssertEqual(sink.codes.suffix(2), [kVK_Space, kVK_Space])
    }

    func testDeleteDwellTimeoutAndModifiedDeleteOnlyOnce() throws {
        let sink = RecordingSink()
        let input = KeyboardInput(dispatcher: sink.makeDispatcher(), preferences: Preferences(defaults: try defaults()))
        input.begin(.backspace, at: .zero, time: 0)
        XCTAssertFalse(input.repeatDelete(at: 0.379))
        XCTAssertTrue(input.repeatDelete(at: 0.380))
        XCTAssertTrue(input.repeatDelete(at: 0.475))
        input.end(inside: true)
        XCTAssertFalse(input.repeatDelete(at: 1))
        input.begin(.backspace, at: .zero, time: 2)
        XCTAssertFalse(input.repeatDelete(at: 14))
        input.end(inside: true)
        XCTAssertEqual(sink.codes, Array(repeating: kVK_Delete, count: 4))
        input.begin(.command, at: .zero, time: 16)
        input.end(inside: true)
        input.begin(.backspace, at: .zero, time: 17)
        XCTAssertFalse(input.repeatDelete(at: 18))
        input.end(inside: true)
        XCTAssertEqual(sink.events.suffix(2).map(\.flags), [.maskCommand, .maskCommand])
        XCTAssertEqual(sink.events.count, 6)
    }

    func testVoiceHoldReleaseOnInterruptionAndInvalidShortcut() throws {
        let sink = RecordingSink()
        let prefs = Preferences(defaults: try defaults())
        let input = KeyboardInput(dispatcher: sink.makeDispatcher(), preferences: prefs)
        var failures = [String]()
        input.onHint = { failures.append($0) }
        prefs.voiceMode = .hold
        prefs.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_RightOption), flags: [])
        input.begin(.voice, at: .zero, time: 0)
        XCTAssertTrue(input.speaking)
        XCTAssertEqual(sink.events.count, 1)
        input.cancel()
        input.end(inside: true)
        XCTAssertFalse(input.speaking)
        XCTAssertEqual(sink.codes, [kVK_RightOption, kVK_RightOption])
        prefs.voiceMode = .shortcut
        prefs.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_ANSI_B), flags: [])
        input.begin(.voice, at: .zero, time: 1)
        input.end(inside: true)
        XCTAssertEqual(failures.count, 1)
        XCTAssertEqual(sink.events.count, 2)
    }

    func testSettingsRestoredByStableKeysAndInvalidValuesIgnored() throws {
        let store = try defaults()
        let settings = Preferences(defaults: store)
        XCTAssertEqual(settings.size, .medium)
        XCTAssertFalse(settings.split)
        XCTAssertEqual(settings.voiceMode, .dictation)
        XCTAssertNil(settings.center)
        settings.center = CGPoint(x: -625.5, y: 353.5)
        settings.size = .large
        settings.split = true
        settings.voiceMode = .shortcut
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_ANSI_M), flags: [.maskCommand, .maskShift])
        let next = Preferences(defaults: store)
        XCTAssertEqual(next.center, settings.center)
        XCTAssertEqual(next.size, .large)
        XCTAssertTrue(next.split)
        XCTAssertEqual(next.voiceMode, .shortcut)
        XCTAssertEqual(next.voiceBinding, settings.voiceBinding)
        XCTAssertEqual(next.layout.saved, WheelLayout().saved)
        store.set(["bad"], forKey: "pillCenter")
        store.set(70000, forKey: "voiceKey")
        XCTAssertNil(next.center)
        XCTAssertEqual(Preferences(defaults: store).voiceBinding, VoiceBinding())
    }

    func testPillPlacementAndHitRegionsAcrossDisplays() {
        let landscape = CGRect(x: -1600, y: 90, width: 1600, height: 900)
        let portrait = CGRect(x: 0, y: 20, width: 1000, height: 1550)
        let displays = [landscape, portrait].map { DisplayArea(frame: $0, visible: $0) }
        XCTAssertEqual(displays.nearest(to: CGPoint(x: -10, y: 1450))?.frame, portrait)
        XCTAssertEqual(PillSize.allCases.map(\.size), [
            CGSize(width: 176, height: 54), CGSize(width: 194, height: 62), CGSize(width: 216, height: 68)
        ])
        for area in displays {
            for size in PillSize.allCases {
                let frame = area.pill(size: size.size, at: CGPoint(x: -2000, y: 2100))
                XCTAssertTrue(area.visible.insetBy(dx: 6, dy: 6).contains(frame))
                let pill = PillView(frame: CGRect(origin: .zero, size: size.size))
                let zones = Set((0..<Int(frame.width)).map { pill.zone(at: CGPoint(x: $0, y: 15)) })
                XCTAssertEqual(zones, [.handle, .keyboard, .voice, .wheel])
            }
        }
    }

    private func makeOverlay(sink: RecordingSink) throws -> (OverlayController, Preferences, SimulatedKeyboards) {
        let store = try defaults()
        let settings = Preferences(defaults: store)
        let zh = KeyboardSource(id: "zh", name: "拼音", languages: ["zh-Hans"])
        let en = KeyboardSource(id: "en", name: "ABC", languages: ["en"])
        let provider = SimulatedKeyboards([zh, en], current: zh)
        let sources = InputSources(provider: provider, defaults: store)
        let controller = OverlayController(preferences: settings, diagnostics: Diagnostics(), sources: sources, sink: sink)
        controller.show()
        return (controller, settings, provider)
    }

    func testPillAndKeyboardVoiceButtonsShareTheSameSession() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        settings.voiceMode = .hold
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_RightOption), flags: [])
        controller.showKeyboard()
        let pill = try XCTUnwrap(controller.pillPanel.contentView as? PillView)
        let mic = CGPoint(x: (pill.voiceStart + pill.bounds.width - pill.bounds.height) / 2, y: pill.bounds.midY)
        let point = controller.pillPanel.convertPoint(toScreen: mic)
        pill.pressBegan(at: point, time: 0)
        XCTAssertTrue(pill.speaking)
        XCTAssertEqual(sink.codes, [kVK_RightOption])
        let panel = try XCTUnwrap(controller.keyboard.panels[.whole])
        let keyboard = try XCTUnwrap(panel.contentView as? KeyboardView)
        let layout = KeyboardLayout(part: .whole, bounds: keyboard.bounds)
        let cell = try XCTUnwrap(layout.cells.first { $0.key == .voice })
        let button = panel.convertPoint(toScreen: cell.rect.center)
        keyboard.pressBegan(at: button, time: 0.1)
        pill.pressEnded(at: point, time: 0.2)
        XCTAssertTrue(pill.speaking)
        XCTAssertEqual(sink.codes, Array(repeating: kVK_RightOption, count: 3))
        sink.pid = 101
        controller.cancel()
        keyboard.pressEnded(at: button, time: 0.3)
        XCTAssertFalse(pill.speaking)
        XCTAssertEqual(sink.codes, Array(repeating: kVK_RightOption, count: 4))
        settings.voiceMode = .shortcut
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_ANSI_D), flags: .maskSecondaryFn)
        keyboard.pressBegan(at: button, time: 1)
        keyboard.pressEnded(at: button, time: 1.1)
        keyboard.pressEnded(at: button, time: 1.2)
        XCTAssertEqual(sink.codes.dropFirst(4), [kVK_Function, kVK_ANSI_D, kVK_ANSI_D, kVK_Function])
    }

    func testWheelDeliversTheEditSequenceOnceAndCancelsOnFocusChange() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let pill = try XCTUnwrap(controller.pillPanel.contentView as? PillView)
        let origin = controller.pillPanel.convertPoint(toScreen: pill.wheelCenter)
        let screen = try XCTUnwrap(DisplayArea.screens.nearest(to: origin))
        let wheel = WheelGeometry(anchor: origin, visibleFrame: screen.visible)
        func swipe(_ action: PillAction, loseFocus: Bool = false) throws {
            let slot = try XCTUnwrap(settings.layout.visibleSlots.first { settings.layout[$0] == action })
            let target = wheel.buttonCenter(slot)
            pill.pressBegan(at: origin, time: 0)
            pill.pressMoved(at: target, time: 0.1)
            if loseFocus { sink.pid = 123 }
            pill.pressEnded(at: target, time: 0.2)
            pill.pressEnded(at: target, time: 0.3)
        }
        for action: PillAction in [.selectAll, .copy, .lineEnd, .paste, .undo] { try swipe(action) }
        try swipe(.paste, loseFocus: true)
        let sequence = [kVK_ANSI_A, kVK_ANSI_C, kVK_RightArrow, kVK_ANSI_V, kVK_ANSI_Z]
        XCTAssertEqual(sink.codes, sequence.flatMap { [$0, $0] })
        XCTAssertTrue(sink.events.allSatisfy { $0.flags == .maskCommand })
        XCTAssertEqual(sink.events.map(\.type), sequence.flatMap { _ in [CGEventType.keyDown, .keyUp] })
    }

    func testPillToKeyboardToSystemInputWithNoExternalEvents() throws {
        let sink = RecordingSink()
        let (controller, _, provider) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let pill = try XCTUnwrap(controller.pillPanel.contentView as? PillView)
        XCTAssertFalse(controller.pillPanel.canBecomeKey)
        XCTAssertFalse(controller.pillPanel.canBecomeMain)
        let button = CGPoint(x: (pill.handleEnd + pill.voiceStart) / 2, y: pill.bounds.midY)
        let global = controller.pillPanel.convertPoint(toScreen: button)
        pill.pressBegan(at: global, time: 0)
        pill.pressEnded(at: global, time: 0.1)
        let panel = try XCTUnwrap(controller.keyboard.panels[.whole])
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        let view = try XCTUnwrap(panel.contentView as? KeyboardView)
        let keys = KeyboardLayout(part: .whole, bounds: view.bounds)
        func tap(_ key: KeyboardKey) throws {
            let cell = try XCTUnwrap(keys.cells.first(where: { $0.key == key }))
            let point = panel.convertPoint(toScreen: cell.rect.center)
            view.pressBegan(at: point, time: 1)
            view.pressEnded(at: point, time: 1.1)
            view.pressEnded(at: point, time: 1.2)
        }
        try tap(.english)
        let piano = [kVK_ANSI_P, kVK_ANSI_I, kVK_ANSI_A, kVK_ANSI_N, kVK_ANSI_O]
        for code in piano { try tap(.key(CGKeyCode(code))) }
        try tap(.chinese)
        let nihao = [kVK_ANSI_N, kVK_ANSI_I, kVK_ANSI_H, kVK_ANSI_A, kVK_ANSI_O]
        for code in nihao { try tap(.key(CGKeyCode(code))) }
        try tap(.space)
        XCTAssertEqual(provider.requests, ["en", "zh"])
        XCTAssertEqual(sink.codes, (piano + nihao + [kVK_Space]).flatMap { [$0, $0] })
        XCTAssertTrue(sink.failures.isEmpty)
        try tap(.split)
        XCTAssertEqual(Set(controller.keyboard.panels.keys), [.left, .right])
        XCTAssertTrue(controller.keyboard.panels.values.allSatisfy { !$0.canBecomeKey })
        controller.closeKeyboard()
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertTrue(controller.pillPanel.isVisible)
        XCTAssertFalse(pill.expanded)
        controller.showKeyboard()
        XCTAssertEqual(Set(controller.keyboard.panels.keys), [.left, .right])
        controller.hide()
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.pillPanel.isVisible)
    }
}
