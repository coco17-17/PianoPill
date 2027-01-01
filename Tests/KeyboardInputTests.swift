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
        XCTAssertFalse(settings.darkMode)
        XCTAssertEqual(settings.size, .medium)
        XCTAssertFalse(settings.split)
        XCTAssertEqual(settings.voiceMode, .dictation)
        XCTAssertNil(settings.center)
        settings.center = CGPoint(x: -625.5, y: 353.5)
        settings.size = .large
        settings.darkMode = true
        settings.split = true
        settings.voiceMode = .shortcut
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_ANSI_M), flags: [.maskCommand, .maskShift])
        let next = Preferences(defaults: store)
        XCTAssertEqual(next.center, settings.center)
        XCTAssertEqual(next.size, .large)
        XCTAssertTrue(next.darkMode)
        XCTAssertTrue(next.split)
        XCTAssertEqual(next.voiceMode, .shortcut)
        XCTAssertEqual(next.voiceBinding, settings.voiceBinding)
        store.set(["bad"], forKey: "pillCenter")
        store.set(70000, forKey: "voiceKey")
        XCTAssertNil(next.center)
        XCTAssertEqual(Preferences(defaults: store).voiceBinding, VoiceBinding())
    }

    func testVoiceButtonLightsAfterConfirmationAndSecondTapOnlyStops() async throws {
        let sink = RecordingSink()
        var active = true
        sink.isListening = { active }
        let input = KeyboardInput(dispatcher: sink.makeDispatcher(), preferences: Preferences(defaults: try defaults()))
        let started = expectation(description: "语音按钮已点亮")
        let stopped = expectation(description: "语音按钮已熄灭")
        input.onRefresh = { [weak input] in
            if input?.speaking == true { started.fulfill() }
        }
        input.begin(.voice, at: .zero, time: 0)
        XCTAssertFalse(input.speaking)
        input.end(inside: true)
        XCTAssertFalse(input.speaking)
        XCTAssertTrue(input.pendingVoice)
        await fulfillment(of: [started], timeout: 2)
        input.onRefresh = nil
        XCTAssertTrue(input.speaking)
        XCTAssertFalse(input.pendingVoice)
        input.begin(.voice, at: .zero, time: 1)
        input.move(to: .zero, time: 1.05, inside: false)
        input.end(inside: true)
        XCTAssertTrue(input.speaking)
        XCTAssertEqual(sink.stopRequests, [false])
        input.begin(.voice, at: .zero, time: 2)
        sink.dictationResult = .stopped
        active = false
        input.onRefresh = { [weak input] in
            if input?.speaking == false && input?.pendingVoice == false { stopped.fulfill() }
        }
        input.end(inside: true)
        XCTAssertFalse(input.speaking)
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertEqual(sink.stopRequests, [false, true])
        XCTAssertFalse(input.pendingVoice)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testHandleAndShortcutsStayOnScreenAcrossDisplays() {
        let landscape = CGRect(x: -1600, y: 90, width: 1600, height: 900)
        let portrait = CGRect(x: 0, y: 20, width: 1000, height: 1550)
        let displays = [landscape, portrait].map { DisplayArea(frame: $0, visible: $0) }
        XCTAssertEqual(displays.nearest(to: CGPoint(x: -10, y: 1450))?.frame, portrait)
        for area in displays {
            for size in HandleSize.allCases {
                let view = EdgeHandle(frame: CGRect(origin: .zero, size: size.size))
                XCTAssertTrue(view.contains(view.bounds.center))
                XCTAssertTrue(view.contains(.zero))
                XCTAssertFalse(view.contains(CGPoint(x: -1, y: 1)))
                for edge: DockEdge in [.left, .right] {
                    for y in [area.visible.minY - 20, area.visible.midY, area.visible.maxY + 20] {
                        let frame = area.edgeHandle(on: edge, y: y, size: size.size)
                        let menu = area.shortcuts(size: ShortcutView.size, nextTo: frame, avoiding: [])
                        XCTAssertEqual(area.nearestEdge(to: frame.center), edge)
                        XCTAssertTrue(area.visible.contains(frame))
                        XCTAssertEqual(edge == .left ? frame.minX : frame.maxX,
                                       edge == .left ? area.visible.minX : area.visible.maxX)
                        XCTAssertTrue(area.visible.insetBy(dx: 6, dy: 6).contains(menu))
                        XCTAssertFalse(menu.intersects(frame))
                    }
                }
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

    private func tapHandle(_ controller: OverlayController) throws {
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        let point = controller.edgePanel.frame.center
        handle.pressBegan(at: point, time: 0)
        handle.pressEnded(at: point, time: 0.1)
        handle.pressEnded(at: point, time: 0.2)
    }

    private func choose(_ action: PillAction, in controller: OverlayController) throws {
        let panel = controller.shortcutPanel
        let menu = try XCTUnwrap(panel.contentView as? ShortcutView)
        XCTAssertTrue(panel.isVisible)
        let point = panel.convertPoint(toScreen: menu.frame(for: action).center)
        menu.pressBegan(at: point, time: 1)
        menu.pressEnded(at: point, time: 1.1)
        menu.pressEnded(at: point, time: 1.2)
    }

    func testDefaultIsOneHandleAndTapTogglesTheShortcutMenuWithoutTyping() throws {
        let sink = RecordingSink()
        sink.canPost = false
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        XCTAssertTrue(controller.edgePanel.isVisible)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        try tapHandle(controller)
        XCTAssertTrue(controller.shortcutPanel.isVisible)
        XCTAssertFalse(controller.shortcutPanel.canBecomeKey)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        let menu = try XCTUnwrap(controller.shortcutPanel.contentView as? ShortcutView)
        let rects = PillAction.allCases.map { menu.frame(for: $0) }
        XCTAssertEqual(rects.count, 11)
        for (index, rect) in rects.enumerated() {
            XCTAssertTrue(menu.bounds.contains(rect))
            XCTAssertTrue(rect.width >= 44 && rect.height >= 44)
            XCTAssertFalse(rects.dropFirst(index + 1).contains(where: rect.intersects))
        }
        try tapHandle(controller)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        try tapHandle(controller)
        try choose(.keyboard, in: controller)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertEqual(controller.keyboard.panels.count, 1)
        try tapHandle(controller)
        try choose(.keyboard, in: controller)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(sink.dictationTargets.isEmpty)
    }

    func testOpeningHistoryDoesNotStartRecordingOrSendKeys() throws {
        let sink = RecordingSink()
        sink.canPost = false
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        try tapHandle(controller)
        try choose(.clipboard, in: controller)
        let panel = try XCTUnwrap(controller.historyPanel)
        XCTAssertTrue(panel.isVisible)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.history.isEnabled)
        XCTAssertTrue(controller.history.entries.isEmpty)
        try tapHandle(controller)
        XCTAssertNil(controller.historyPanel)
        XCTAssertFalse(panel.isVisible)
        try tapHandle(controller)
        try choose(.clipboard, in: controller)
        controller.cancel()
        XCTAssertNil(controller.historyPanel)
        XCTAssertFalse(controller.history.isEnabled)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testAccessGuidesOnlyFollowBlockedActionsAndNeverReplayKeys() throws {
        let sink = RecordingSink()
        sink.canPost = false
        sink.axTrusted = false
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        var requested = [AccessKind]()
        controller.onAccessRequired = { requested.append($0) }
        try tapHandle(controller)
        try choose(.keyboard, in: controller)
        XCTAssertTrue(requested.isEmpty)
        let panel = try XCTUnwrap(controller.keyboard.panels[.whole])
        let view = try XCTUnwrap(panel.contentView as? KeyboardView)
        func tap(_ key: KeyboardKey) throws {
            let layout = KeyboardLayout(part: .whole, bounds: view.bounds)
            let rect = try XCTUnwrap(layout.cells.first { $0.key == key }?.rect)
            let point = panel.convertPoint(toScreen: rect.center)
            view.pressBegan(at: point, time: 2)
            view.pressEnded(at: point, time: 2.1)
            view.pressEnded(at: point, time: 2.2)
        }
        try tap(.key(CGKeyCode(kVK_ANSI_A)))
        try tap(.voice)
        try tapHandle(controller)
        try choose(.copy, in: controller)
        XCTAssertEqual(requested, [.keyboard, .dictation, .keyboard])
        sink.canPost = true
        sink.axTrusted = true
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(sink.dictationTargets.isEmpty)
        try tap(.key(CGKeyCode(kVK_ANSI_B)))
        XCTAssertEqual(sink.codes, [kVK_ANSI_B, kVK_ANSI_B])
    }

    func testMenuThemeToggleLeavesTheKeyboardAndInputTargetAlone() throws {
        let sink = RecordingSink()
        let (controller, prefs, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        XCTAssertFalse(prefs.darkMode)
        XCTAssertFalse(Ink.isDark)
        controller.showKeyboard()
        let panel = try XCTUnwrap(controller.keyboard.panels[.whole])
        try tapHandle(controller)
        for dark in [true, false] {
            try choose(.theme, in: controller)
            XCTAssertEqual(prefs.darkMode, dark)
            XCTAssertEqual(Ink.isDark, dark)
            XCTAssertTrue(controller.shortcutPanel.isVisible)
            XCTAssertTrue(panel === controller.keyboard.panels[.whole])
            XCTAssertTrue(panel.isVisible)
            XCTAssertTrue(sink.events.isEmpty)
            XCTAssertTrue(sink.dictationTargets.isEmpty)
        }
    }

    func testTapAndLightSwipesOpenTheMenuWithoutMovingTheHandle() throws {
        let sink = RecordingSink()
        let (controller, prefs, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        for edge: DockEdge in [.left, .right] {
            prefs.dockedEdge = edge
            controller.relayout()
            let frame = controller.edgePanel.frame
            let start = frame.center
            for offset in [0.0, 4, 12, 58] {
                let end = CGPoint(x: start.x + (edge == .left ? offset : -offset), y: start.y + 3)
                handle.pressBegan(at: start, time: 0)
                handle.pressMoved(at: end, time: 0.1)
                XCTAssertFalse(handle.dragging)
                handle.pressEnded(at: end, time: 0.22)
                handle.pressEnded(at: end, time: 0.23)
                XCTAssertTrue(controller.shortcutPanel.isVisible)
                XCTAssertTrue(handle.menuOpen)
                XCTAssertFalse(controller.shortcutPanel.frame.intersects(frame))
                XCTAssertEqual(controller.edgePanel.frame, frame)
                XCTAssertEqual(prefs.dockedEdge, edge)
                try tapHandle(controller)
                XCTAssertFalse(controller.shortcutPanel.isVisible)
            }
        }
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testLongPressMovesBetweenEdgesAndSavesHeightOnRelease() throws {
        let sink = RecordingSink()
        let (controller, prefs, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        let area = try XCTUnwrap(DisplayArea.screens.nearest(to: controller.edgePanel.frame.center))
        XCTAssertEqual(prefs.dockedEdge, .right)
        for edge: DockEdge in [.left, .right] {
            let start = controller.edgePanel.frame.center
            let sign: CGFloat = edge == .left ? -1 : 1
            let destination = CGPoint(x: area.visible.midX + sign * 70, y: start.y + sign * 56)
            handle.pressBegan(at: start, time: 0)
            handle.pressMoved(at: CGPoint(x: start.x, y: start.y + 9), time: 0.18)
            handle.pressMoved(at: destination, time: 0.5)
            XCTAssertTrue(handle.dragging)
            XCTAssertEqual(controller.edgePanel.frame.midX, destination.x, accuracy: 1)
            XCTAssertEqual(controller.edgePanel.frame.midY, destination.y, accuracy: 1)
            XCTAssertEqual(prefs.center, start)
            handle.pressEnded(at: destination, time: 0.65)
            let expected = area.edgeHandle(on: edge, y: destination.y, size: prefs.size.size)
            XCTAssertEqual(prefs.dockedEdge, edge)
            XCTAssertEqual(controller.edgePanel.frame, expected)
            XCTAssertEqual(prefs.center, expected.center)
            XCTAssertFalse(controller.shortcutPanel.isVisible)
            XCTAssertFalse(handle.dragging)
            controller.hide()
            XCTAssertFalse(controller.edgePanel.isVisible)
            controller.show()
            XCTAssertEqual(controller.edgePanel.frame, expected)
        }
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testCancelledDragAndStationaryHoldDoNotMoveOrShowShortcuts() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        let origin = controller.edgePanel.frame.center
        handle.pressBegan(at: origin, time: 0)
        handle.pressEnded(at: origin, time: 0.6)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        for duration in [0.1, 0.65] {
            let point = CGPoint(x: origin.x - 160, y: origin.y - 95)
            handle.pressBegan(at: origin, time: 1)
            handle.pressMoved(at: point, time: 1 + duration)
            handle.pressCancelled()
            handle.pressEnded(at: point, time: 1.9)
            XCTAssertEqual(controller.edgePanel.frame.center, origin)
            XCTAssertEqual(settings.center, origin)
            XCTAssertFalse(controller.shortcutPanel.isVisible)
            XCTAssertFalse(handle.dragging)
        }
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testResizingRestoringAndAccessibilityPressAlwaysUseTheSameHandle() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        let area = try XCTUnwrap(DisplayArea.screens.nearest(to: controller.edgePanel.frame.center))
        settings.dockedEdge = .left
        for size in HandleSize.allCases {
            settings.size = size
            XCTAssertEqual(controller.edgePanel.frame.size, size.size)
            XCTAssertEqual(controller.edgePanel.frame.minX, area.visible.minX)
        }
        controller.reset()
        XCTAssertEqual(settings.dockedEdge, .right)
        XCTAssertEqual(controller.edgePanel.frame.maxX, area.visible.maxX)
        XCTAssertTrue(handle.accessibilityPerformPress())
        XCTAssertTrue(controller.shortcutPanel.isVisible)
        XCTAssertTrue(handle.accessibilityPerformPress())
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testHandleOnlyAvoidsKeyboardAfterDragEnds() throws {
        let (controller, prefs, _) = try makeOverlay(sink: RecordingSink())
        defer { controller.hide() }
        prefs.split = true
        controller.showKeyboard()
        let panel = try XCTUnwrap(controller.keyboard.panels[.left])
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        let start = controller.edgePanel.frame.center
        let end = panel.frame.center
        handle.pressBegan(at: start, time: 0)
        handle.pressMoved(at: end, time: 0.55)
        XCTAssertTrue(controller.edgePanel.frame.intersects(panel.frame))
        handle.pressEnded(at: end, time: 0.6)
        XCTAssertEqual(prefs.dockedEdge, .left)
        XCTAssertFalse(controller.edgePanel.frame.intersects(panel.frame))
        controller.closeKeyboard()
        XCTAssertEqual(controller.edgePanel.frame.center, prefs.center)
        XCTAssertEqual(controller.edgePanel.frame.midY, end.y, accuracy: 1)
    }

    func testShortcutTapCancelsOnSlideOutAndFocusLoss() throws {
        let sink = RecordingSink()
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        try tapHandle(controller)
        let panel = controller.shortcutPanel
        let menu = try XCTUnwrap(panel.contentView as? ShortcutView)
        let point = panel.convertPoint(toScreen: menu.frame(for: .paste).center)
        menu.pressBegan(at: point, time: 1)
        menu.pressMoved(at: panel.frame.origin, time: 1.1)
        menu.pressEnded(at: point, time: 1.2)
        XCTAssertTrue(sink.events.isEmpty)
        try choose(.copy, in: controller)
        XCTAssertEqual(sink.codes, [kVK_ANSI_C, kVK_ANSI_C])
        XCTAssertFalse(panel.isVisible)
        try tapHandle(controller)
        sink.pid = 201
        try choose(.paste, in: controller)
        XCTAssertEqual(sink.events.count, 2)
        XCTAssertFalse(panel.isVisible)
        try tapHandle(controller)
        controller.cancel()
        XCTAssertFalse(panel.isVisible)
    }

    func testVoiceOnlyOnKeyboardReleasesOnInterruption() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        settings.voiceMode = .hold
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_RightOption), flags: [])
        try tapHandle(controller)
        XCTAssertTrue(sink.events.isEmpty)
        try choose(.keyboard, in: controller)
        let panel = try XCTUnwrap(controller.keyboard.panels[.whole])
        let keyboard = try XCTUnwrap(panel.contentView as? KeyboardView)
        let layout = KeyboardLayout(part: .whole, bounds: keyboard.bounds)
        let cell = try XCTUnwrap(layout.cells.first { $0.key == .voice })
        let button = panel.convertPoint(toScreen: cell.rect.center)
        keyboard.pressBegan(at: button, time: 0.1)
        XCTAssertEqual(sink.codes, [kVK_RightOption])
        sink.pid = 101
        controller.cancel()
        keyboard.pressEnded(at: button, time: 0.3)
        XCTAssertEqual(sink.codes, [kVK_RightOption, kVK_RightOption])
        settings.voiceMode = .shortcut
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_ANSI_D), flags: .maskSecondaryFn)
        keyboard.pressBegan(at: button, time: 1)
        keyboard.pressEnded(at: button, time: 1.1)
        keyboard.pressEnded(at: button, time: 1.2)
        XCTAssertEqual(sink.codes.dropFirst(2), [kVK_Function, kVK_ANSI_D, kVK_ANSI_D, kVK_Function])
    }

    func testShortcutButtonsDeliverTheEditSequenceOnce() throws {
        let sink = RecordingSink()
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        for action: PillAction in [.selectAll, .copy, .lineEnd, .paste, .undo] {
            try tapHandle(controller)
            try choose(action, in: controller)
            XCTAssertFalse(controller.shortcutPanel.isVisible)
        }
        let sequence = [kVK_ANSI_A, kVK_ANSI_C, kVK_RightArrow, kVK_ANSI_V, kVK_ANSI_Z]
        XCTAssertEqual(sink.codes, sequence.flatMap { [$0, $0] })
        XCTAssertTrue(sink.events.allSatisfy { $0.flags == .maskCommand })
        XCTAssertEqual(sink.events.map(\.type), sequence.flatMap { _ in [CGEventType.keyDown, .keyUp] })
    }

    func testSpotlightRaisesOnlyWhileFocusedAndKeepsTheManualKeyboardOpen() throws {
        let sink = RecordingSink()
        let (controller, prefs, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let search = InputFocus.spotlight(EventTarget(pid: 215, launchDate: nil))
        controller.inputFocusChanged(search)
        XCTAssertEqual(controller.keyboard.panels[.whole]?.level, .statusBar)
        XCTAssertEqual(controller.edgePanel.level, .statusBar)
        XCTAssertFalse(controller.edgePanel.canBecomeKey)
        prefs.split = true
        XCTAssertEqual(controller.keyboard.panels[.left]?.level, .statusBar)
        controller.inputFocusChanged(.inactive)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertEqual(controller.edgePanel.level, .floating)
        controller.showKeyboard()
        controller.inputFocusChanged(search)
        controller.inputFocusChanged(.editor)
        XCTAssertEqual(controller.keyboard.panels[.right]?.level, .floating)
        controller.inputFocusChanged(.inactive)
        XCTAssertEqual(controller.keyboard.panels.count, 2)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testAutomaticKeyboardRespectsFreestandingManualKeyboardAndResizing() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        XCTAssertTrue(settings.autoKeyboard)
        controller.inputFocusChanged(.editor)
        XCTAssertEqual(Set(controller.keyboard.panels.keys), [.whole])
        settings.split = true
        controller.inputFocusChanged(.inactive)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        controller.showKeyboard()
        controller.inputFocusChanged(.editor)
        controller.inputFocusChanged(.inactive)
        XCTAssertEqual(Set(controller.keyboard.panels.keys), [.left, .right])
        controller.closeKeyboard()
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testFocusCannotInterruptPanelOrDragAndRequiresPermissionAndVisibility() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        settings.autoKeyboard = false
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        settings.autoKeyboard = true
        sink.axTrusted = false
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        sink.axTrusted = true
        try tapHandle(controller)
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.shortcutPanel.isVisible)
        try choose(.clipboard, in: controller)
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.historyPanel?.isVisible == true)
        controller.cancel()
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        handle.pressBegan(at: controller.edgePanel.frame.center, time: 0)
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        handle.pressCancelled()
        controller.hide()
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.edgePanel.isVisible)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testAutomaticKeyboardAvoidsTheDockedHandleAndRespectsManualDismissal() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let area = try XCTUnwrap(DisplayArea.screens.nearest(to: controller.edgePanel.frame.center))
        settings.center = CGPoint(x: area.visible.minX + 4, y: area.visible.minY + 4)
        settings.dockedEdge = .left
        settings.split = true
        controller.relayout()
        let initialFrame = controller.edgePanel.frame
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.edgePanel.isVisible)
        let panel = try XCTUnwrap(controller.keyboard.panels[.left])
        XCTAssertFalse(controller.edgePanel.frame.intersects(panel.frame))
        controller.closeKeyboard()
        XCTAssertEqual(controller.edgePanel.frame, initialFrame)
        controller.inputFocusChanged(.inactive)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testFirstKeyboardOpenSelectsChineseAndSubsequentOpensKeepTheActiveLanguage() throws {
        let sink = RecordingSink()
        let (controller, _, provider) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        provider.current = provider.available.last
        provider.onChange?()
        XCTAssertTrue(provider.requests.isEmpty)
        controller.showKeyboard()
        XCTAssertEqual(provider.requests, ["zh"])
        provider.current = provider.available.last
        provider.onChange?()
        controller.closeKeyboard()
        controller.showKeyboard()
        XCTAssertEqual(provider.current?.language, .english)
        XCTAssertEqual(provider.requests, ["zh"])
        XCTAssertTrue(sink.codes.isEmpty)
    }

    func testHandleToKeyboardToSystemInputWithNoExternalEvents() throws {
        let sink = RecordingSink()
        let (controller, _, provider) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        XCTAssertFalse(controller.edgePanel.canBecomeKey)
        XCTAssertFalse(controller.edgePanel.canBecomeMain)
        try tapHandle(controller)
        try choose(.keyboard, in: controller)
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
        try tap(.language)
        XCTAssertEqual(provider.current?.language, .english)
        let piano = [kVK_ANSI_P, kVK_ANSI_I, kVK_ANSI_A, kVK_ANSI_N, kVK_ANSI_O]
        for code in piano { try tap(.key(CGKeyCode(code))) }
        try tap(.language)
        XCTAssertEqual(provider.current?.language, .chinese)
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
        XCTAssertTrue(controller.edgePanel.isVisible)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        controller.showKeyboard()
        XCTAssertEqual(Set(controller.keyboard.panels.keys), [.left, .right])
        controller.hide()
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.edgePanel.isVisible)
    }
}
