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

    func testBallAndShortcutsStayOnScreenAcrossDisplays() {
        let landscape = CGRect(x: -1600, y: 90, width: 1600, height: 900)
        let portrait = CGRect(x: 0, y: 20, width: 1000, height: 1550)
        let displays = [landscape, portrait].map { DisplayArea(frame: $0, visible: $0) }
        XCTAssertEqual(displays.nearest(to: CGPoint(x: -10, y: 1450))?.frame, portrait)
        XCTAssertEqual(PillSize.allCases.map(\.size), [
            CGSize(width: 44, height: 44), CGSize(width: 54, height: 54), CGSize(width: 66, height: 66)
        ])
        for area in displays {
            for size in PillSize.allCases {
                let ball = BallView(frame: CGRect(origin: .zero, size: size.size))
                XCTAssertTrue(ball.contains(ball.bounds.center))
                XCTAssertFalse(ball.contains(.zero))
                for x in [area.visible.minX, area.visible.midX, area.visible.maxX] {
                    for y in [area.visible.minY, area.visible.midY, area.visible.maxY] {
                        let frame = area.pill(size: size.size, at: CGPoint(x: x, y: y))
                        let menu = area.shortcuts(size: ShortcutView.size, nextTo: frame, avoiding: [])
                        let safe = area.visible.insetBy(dx: 6, dy: 6)
                        XCTAssertTrue(safe.contains(frame))
                        XCTAssertTrue(safe.contains(menu))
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

    private func tapBall(_ controller: OverlayController) throws {
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let point = controller.pillPanel.frame.center
        ball.pressBegan(at: point, time: 0)
        ball.pressEnded(at: point, time: 0.1)
        ball.pressEnded(at: point, time: 0.2)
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

    func testDefaultIsOneBallAndTapTogglesTheShortcutMenuWithoutTyping() throws {
        let sink = RecordingSink()
        sink.canPost = false
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        XCTAssertTrue(controller.pillPanel.isVisible)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        try tapBall(controller)
        XCTAssertTrue(controller.shortcutPanel.isVisible)
        XCTAssertFalse(controller.shortcutPanel.canBecomeKey)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        let menu = try XCTUnwrap(controller.shortcutPanel.contentView as? ShortcutView)
        let rects = PillAction.allCases.map { menu.frame(for: $0) }
        XCTAssertEqual(rects.count, 10)
        for (index, rect) in rects.enumerated() {
            XCTAssertTrue(menu.bounds.contains(rect))
            XCTAssertTrue(rect.width >= 44 && rect.height >= 44)
            XCTAssertFalse(rects.dropFirst(index + 1).contains(where: rect.intersects))
        }
        try tapBall(controller)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        try tapBall(controller)
        try choose(.keyboard, in: controller)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertEqual(controller.keyboard.panels.count, 1)
        try tapBall(controller)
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
        try tapBall(controller)
        try choose(.clipboard, in: controller)
        let panel = try XCTUnwrap(controller.historyPanel)
        XCTAssertTrue(panel.isVisible)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.history.isEnabled)
        XCTAssertTrue(controller.history.entries.isEmpty)
        try tapBall(controller)
        XCTAssertNil(controller.historyPanel)
        XCTAssertFalse(panel.isVisible)
        try tapBall(controller)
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
        try tapBall(controller)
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
        try tapBall(controller)
        try choose(.copy, in: controller)
        XCTAssertEqual(requested, [.keyboard, .dictation, .keyboard])
        sink.canPost = true
        sink.axTrusted = true
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(sink.dictationTargets.isEmpty)
        try tap(.key(CGKeyCode(kVK_ANSI_B)))
        XCTAssertEqual(sink.codes, [kVK_ANSI_B, kVK_ANSI_B])
    }

    func testBallLongPressDragSavesPositionAndCancellationRollsBack() throws {
        let sink = RecordingSink()
        let (controller, prefs, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let origin = controller.pillPanel.frame.center
        let destination = CGPoint(x: origin.x - 120, y: origin.y + 36)
        ball.pressBegan(at: origin, time: 0)
        ball.pressEnded(at: origin, time: 0.6)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        ball.pressBegan(at: origin, time: 1)
        ball.pressMoved(at: destination, time: 1.5)
        XCTAssertTrue(ball.dragging)
        ball.pressEnded(at: destination, time: 1.7)
        XCTAssertFalse(ball.dragging)
        XCTAssertEqual(prefs.center, destination)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        controller.hide()
        controller.show()
        XCTAssertEqual(controller.pillPanel.frame.center, destination)
        ball.pressBegan(at: destination, time: 2)
        ball.pressMoved(at: origin, time: 2.6)
        ball.pressCancelled()
        XCTAssertEqual(controller.pillPanel.frame.center, destination)
        XCTAssertEqual(prefs.center, destination)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testBothScreenEdgesHideOnReleaseAndOnlyAnInwardSwipeCanReveal() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let handle = try XCTUnwrap(controller.edgePanel.contentView as? EdgeHandle)
        let screen = try XCTUnwrap(DisplayArea.screens.nearest(to: controller.pillPanel.frame.center))
        XCTAssertTrue(settings.edgeHiding)
        for edge: DockEdge in [.right, .left] {
            let center = controller.pillPanel.frame.center
            let destination = CGPoint(x: edge == .left ? screen.visible.minX + 2 : screen.visible.maxX - 2, y: center.y)
            ball.pressBegan(at: center, time: 0)
            ball.pressMoved(at: destination, time: 0.52)
            XCTAssertTrue(controller.pillPanel.isVisible)
            ball.pressEnded(at: destination, time: 0.65)
            XCTAssertEqual(settings.dockedEdge, edge)
            XCTAssertTrue(controller.edgePanel.isVisible)
            XCTAssertFalse(controller.pillPanel.isVisible)
            XCTAssertFalse(controller.shortcutPanel.isVisible)
            XCTAssertFalse(controller.edgePanel.canBecomeKey)
            XCTAssertTrue(screen.visible.contains(controller.edgePanel.frame))
            XCTAssertGreaterThanOrEqual(handle.bounds.height, 64)
            controller.hide()
            XCTAssertFalse(controller.edgePanel.isVisible)
            controller.show()
            XCTAssertFalse(controller.pillPanel.isVisible)
            let start = controller.edgePanel.frame.center
            for (dx, dy) in [(0.0, 0.0), (-60.0, 0.0), (21.0, 0.0), (30.0, 60.0)] {
                handle.pressBegan(at: start, time: 1)
                handle.pressEnded(at: CGPoint(x: start.x + dx * edge.inward, y: start.y + dy), time: 1.1)
                XCTAssertTrue(controller.edgePanel.isVisible)
            }
            let inward = CGPoint(x: start.x + 45 * edge.inward, y: start.y)
            handle.pressBegan(at: start, time: 2)
            handle.pressMoved(at: inward, time: 2.1)
            handle.pressCancelled()
            handle.pressEnded(at: inward, time: 2.2)
            XCTAssertTrue(controller.edgePanel.isVisible)
            handle.pressBegan(at: start, time: 3)
            handle.pressEnded(at: inward, time: 3.1)
            XCTAssertNil(settings.dockedEdge)
            XCTAssertNil(screen.dockingEdge(for: controller.pillPanel.frame))
            XCTAssertFalse(controller.edgePanel.isVisible)
            XCTAssertTrue(controller.pillPanel.isVisible)
            try tapBall(controller)
            XCTAssertTrue(controller.shortcutPanel.isVisible)
            try tapBall(controller)
        }
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testEdgePreferenceAndResetRecoverTheBallWhileDocked() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        settings.dockedEdge = .left
        controller.relayout()
        XCTAssertTrue(controller.edgePanel.isVisible)
        settings.edgeHiding = false
        XCTAssertNil(settings.dockedEdge)
        XCTAssertTrue(controller.pillPanel.isVisible)
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let point = controller.pillPanel.frame.center
        ball.pressBegan(at: point, time: 0)
        ball.pressEnded(at: point, time: 1)
        XCTAssertTrue(controller.pillPanel.isVisible)
        settings.edgeHiding = true
        settings.dockedEdge = .right
        controller.relayout()
        controller.reset()
        XCTAssertNil(settings.dockedEdge)
        XCTAssertFalse(controller.edgePanel.isVisible)
        XCTAssertTrue(controller.pillPanel.isVisible)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testEdgeGeometryHandlesNegativeDisplaysAndBothCorners() {
        let rect = CGRect(x: -1100, y: -200, width: 900, height: 600)
        let area = DisplayArea(frame: rect, visible: rect.insetBy(dx: 12, dy: 25))
        for edge: DockEdge in [.left, .right] {
            for y in [rect.minY, rect.midY, rect.maxY] {
                let handle = area.edgeHandle(on: edge, y: y)
                XCTAssertTrue(area.visible.contains(handle))
                XCTAssertEqual(edge == .left ? handle.minX : handle.maxX,
                               edge == .left ? area.visible.minX : area.visible.maxX)
            }
        }
        XCTAssertNil(area.dockingEdge(for: area.pill(size: PillSize.medium.size, at: nil)))
    }

    func testDirectDragFollowsBeforeTheHoldDelayAndNeverOpensTheMenu() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let origin = controller.pillPanel.frame.center
        let threshold = CGPoint(x: origin.x - 8, y: origin.y)
        let far = CGPoint(x: origin.x - 100, y: origin.y + 80)
        for point in [threshold, far] {
            ball.pressBegan(at: origin, time: 0)
            ball.pressMoved(at: point, time: 0.08)
            XCTAssertTrue(ball.dragging)
            XCTAssertEqual(controller.pillPanel.frame.center, point)
            ball.pressMoved(at: origin, time: 0.12)
            ball.pressEnded(at: origin, time: 0.15)
            XCTAssertFalse(controller.shortcutPanel.isVisible)
            XCTAssertEqual(settings.center, origin)
        }
        ball.pressBegan(at: origin, time: 1)
        ball.pressMoved(at: threshold, time: 1.1)
        ball.pressMoved(at: far, time: 1.6)
        ball.pressEnded(at: far, time: 1.7)
        XCTAssertFalse(ball.dragging)
        XCTAssertEqual(controller.pillPanel.frame.center, far)
        XCTAssertEqual(settings.center, far)
        ball.pressBegan(at: far, time: 2)
        ball.pressEnded(at: origin, time: 2.2)
        XCTAssertEqual(settings.center, origin)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testBallAvoidsTheKeyboardOnlyAfterTheFingerLifts() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        controller.showKeyboard()
        let frame = try XCTUnwrap(controller.keyboard.panels[.whole]?.frame)
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let origin = controller.pillPanel.frame.center
        ball.pressBegan(at: origin, time: 0)
        ball.pressMoved(at: frame.center, time: 0.1)
        XCTAssertEqual(controller.pillPanel.frame.midX, frame.midX, accuracy: 1)
        XCTAssertEqual(controller.pillPanel.frame.midY, frame.midY, accuracy: 1)
        ball.pressEnded(at: frame.center, time: 0.15)
        XCTAssertFalse(controller.pillPanel.frame.intersects(frame))
        controller.closeKeyboard()
        XCTAssertEqual(controller.pillPanel.frame.center, settings.center)
        XCTAssertEqual(controller.pillPanel.frame.midY, frame.midY, accuracy: 1)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testBallTapThresholdAndCancellation() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        let origin = controller.pillPanel.frame.center
        let slight = CGPoint(x: origin.x - 7, y: origin.y)
        ball.pressBegan(at: origin, time: 0)
        ball.pressMoved(at: slight, time: 0.4)
        ball.pressEnded(at: slight, time: 0.499)
        XCTAssertTrue(controller.shortcutPanel.isVisible)
        try tapBall(controller)
        ball.pressBegan(at: origin, time: 1)
        ball.pressEnded(at: origin, time: 1.5)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertEqual(settings.center, origin)
        ball.pressBegan(at: origin, time: 2)
        ball.pressCancelled()
        ball.pressEnded(at: origin, time: 2.2)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        let destination = CGPoint(x: origin.x - 8, y: origin.y)
        ball.pressBegan(at: origin, time: 3)
        ball.pressMoved(at: destination, time: 3.5)
        ball.pressEnded(at: destination, time: 3.6)
        XCTAssertEqual(settings.center, destination)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testShortcutTapCancelsOnSlideOutAndFocusLoss() throws {
        let sink = RecordingSink()
        let (controller, _, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        try tapBall(controller)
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
        try tapBall(controller)
        sink.pid = 201
        try choose(.paste, in: controller)
        XCTAssertEqual(sink.events.count, 2)
        XCTAssertFalse(panel.isVisible)
        try tapBall(controller)
        controller.cancel()
        XCTAssertFalse(panel.isVisible)
    }

    func testVoiceOnlyOnKeyboardReleasesOnInterruption() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        settings.voiceMode = .hold
        settings.voiceBinding = VoiceBinding(keyCode: CGKeyCode(kVK_RightOption), flags: [])
        try tapBall(controller)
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
            try tapBall(controller)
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
        try tapBall(controller)
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.shortcutPanel.isVisible)
        try choose(.clipboard, in: controller)
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.historyPanel?.isVisible == true)
        controller.cancel()
        let ball = try XCTUnwrap(controller.pillPanel.contentView as? BallView)
        ball.pressBegan(at: controller.pillPanel.frame.center, time: 0)
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        ball.pressCancelled()
        controller.hide()
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.pillPanel.isVisible)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testAutomaticKeyboardAvoidsTheDockedHandleAndRespectsManualDismissal() throws {
        let sink = RecordingSink()
        let (controller, settings, _) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        let area = try XCTUnwrap(DisplayArea.screens.nearest(to: controller.pillPanel.frame.center))
        settings.center = CGPoint(x: area.visible.minX + 4, y: area.visible.minY + 4)
        settings.dockedEdge = .left
        settings.split = true
        controller.relayout()
        let initialFrame = controller.edgePanel.frame
        controller.inputFocusChanged(.editor)
        XCTAssertTrue(controller.edgePanel.isVisible)
        XCTAssertFalse(controller.pillPanel.isVisible)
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

    func testBallToKeyboardToSystemInputWithNoExternalEvents() throws {
        let sink = RecordingSink()
        let (controller, _, provider) = try makeOverlay(sink: sink)
        defer { controller.hide() }
        XCTAssertFalse(controller.pillPanel.canBecomeKey)
        XCTAssertFalse(controller.pillPanel.canBecomeMain)
        try tapBall(controller)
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
        XCTAssertTrue(controller.pillPanel.isVisible)
        XCTAssertFalse(controller.shortcutPanel.isVisible)
        controller.showKeyboard()
        XCTAssertEqual(Set(controller.keyboard.panels.keys), [.left, .right])
        controller.hide()
        XCTAssertTrue(controller.keyboard.panels.isEmpty)
        XCTAssertFalse(controller.pillPanel.isVisible)
    }
}
