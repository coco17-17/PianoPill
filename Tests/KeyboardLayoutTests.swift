import AppKit
import Carbon.HIToolbox
import XCTest
@testable import PianoPill

final class KeyboardLayoutTests: XCTestCase {
    private let screens = [
        CGRect(x: 0, y: 72, width: 1600, height: 938),
        CGRect(x: -1280, y: -48, width: 1280, height: 700),
        CGRect(x: 640, y: 32, width: 1024, height: 720),
        CGRect(x: 0, y: 0, width: 768, height: 1160),
        CGRect(x: 0, y: 0, width: 640, height: 1080),
        CGRect(x: -400, y: 100, width: 390, height: 844)
    ]

    func testKeyboardFramesStayWithinSafeAreaInPortraitAndLandscape() throws {
        for screen in screens {
            let safe = screen.insetBy(dx: 8, dy: 8)
            let joined = KeyboardLayout.frames(in: screen, split: false)
            let split = KeyboardLayout.frames(in: screen, split: true)
            let whole = try XCTUnwrap(joined[.whole])
            let left = try XCTUnwrap(split[.left])
            let right = try XCTUnwrap(split[.right])
            XCTAssertEqual(joined.count, 1)
            XCTAssertEqual(split.count, 2)
            XCTAssertEqual(whole.midX, safe.midX)
            XCTAssertEqual(left.minX, safe.minX)
            XCTAssertEqual(right.maxX, safe.maxX)
            XCTAssertLessThan(left.maxX, right.minX)
            XCTAssertEqual(left.size, right.size)
            for frame in [whole, left, right] {
                XCTAssertTrue(safe.contains(frame))
                XCTAssertEqual(frame.minY, safe.minY)
                XCTAssertLessThanOrEqual(frame.height, screen.height / 2)
            }
        }
    }

    func testEveryDrawnKeyIsReachableWithoutOverlapOrHitsInTheGaps() {
        for screen in screens {
            for split in [false, true] {
                for (part, frame) in KeyboardLayout.frames(in: screen, split: split) {
                    let bounds = CGRect(origin: CGPoint(x: -4, y: 12), size: frame.size)
                    let layout = KeyboardLayout(part: part, bounds: bounds)
                    XCTAssertNil(layout.key(at: bounds.origin))
                    for (i, cell) in layout.cells.enumerated() {
                        XCTAssertTrue(bounds.contains(cell.rect))
                        XCTAssertFalse(cell.rect.isEmpty)
                        XCTAssertEqual(layout.key(at: cell.rect.center), cell.key)
                        XCTAssertNil(layout.key(at: CGPoint(x: cell.rect.minX - 1, y: cell.rect.midY)))
                        XCTAssertFalse(layout.cells.dropFirst(i + 1).contains { $0.rect.intersects(cell.rect) })
                    }
                }
            }
        }
    }

    func testSplitPreservesKeySetAndPutsOneSpaceAndHandleOnEachSide() {
        let joined = layout(.whole).cells.map(\.key)
        let left = layout(.left).cells.map(\.key)
        let right = layout(.right).cells.map(\.key)
        XCTAssertEqual(Set(joined), Set(left + right))
        for keys in [joined, left, right] {
            XCTAssertEqual(keys.filter { $0 == .space }.count, 1)
            XCTAssertEqual(keys.filter { $0 == .handle }.count, 1)
            XCTAssertTrue(keys.contains(.shift))
        }
        for key in [KeyboardKey.language, .control, .option, .command, .backspace, .voice, .split, .close] {
            XCTAssertEqual(joined.filter { $0 == key }.count, 1)
            XCTAssertEqual((left + right).filter { $0 == key }.count, 1)
        }
    }

    func testLanguageAndVoiceShareTheHeaderAboveMacModifiers() throws {
        let arrows = [kVK_LeftArrow, kVK_DownArrow, kVK_UpArrow, kVK_RightArrow].map { KeyboardKey.key(CGKeyCode($0)) }
        for screen in screens {
            for split in [false, true] {
                for (part, frame) in KeyboardLayout.frames(in: screen, split: split) {
                    let cells = KeyboardLayout(part: part, bounds: frame).cells
                    let space = try XCTUnwrap(cells.first { $0.key == .space })
                    let bottom = cells.filter { $0.rect.midY == space.rect.midY }
                        .sorted { $0.rect.minX < $1.rect.minX }.map(\.key)
                    let modifiers: [KeyboardKey] = part == .right ? [] : [.control, .option, .command]
                    XCTAssertEqual(bottom, modifiers + [.space] + (part == .left ? [] : arrows))
                    if part == .right {
                        XCTAssertFalse(cells.contains { $0.key == .language || $0.key == .voice })
                        continue
                    }
                    let language = try XCTUnwrap(cells.first { $0.key == .language }?.rect)
                    let voice = try XCTUnwrap(cells.first { $0.key == .voice }?.rect)
                    let handle = try XCTUnwrap(cells.first { $0.key == .handle }?.rect)
                    XCTAssertEqual(language.midY, handle.midY)
                    XCTAssertEqual(language.midY, voice.midY)
                    XCTAssertGreaterThanOrEqual(language.width, 36)
                    XCTAssertGreaterThanOrEqual(handle.width, 64)
                    XCTAssertGreaterThan(voice.minX, language.maxX)
                    XCTAssertLessThanOrEqual(voice.minX - language.maxX, 6)
                }
            }
        }
    }

    @MainActor
    private func makeInput(_ sink: RecordingSink) throws -> KeyboardInput {
        let suite = "PianoPillTests." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return KeyboardInput(dispatcher: sink.makeDispatcher(), preferences: Preferences(defaults: store))
    }

    @MainActor
    func testLanguageSwitchRequiresOneCompletedTapInTheOriginalApp() throws {
        let sink = RecordingSink()
        let input = try makeInput(sink)
        var switches = 0
        input.onSelect = { switches += 1 }
        input.begin(.control, at: .zero, time: 0)
        input.end(inside: true)
        input.begin(.language, at: .zero, time: 1)
        XCTAssertEqual(switches, 0)
        input.end(inside: true)
        input.end(inside: true)
        XCTAssertEqual(switches, 1)
        XCTAssertTrue(input.modifiers.isEmpty)
        input.begin(.language, at: .zero, time: 2)
        input.move(to: .zero, time: 2.1, inside: false)
        input.end(inside: true)
        input.begin(.language, at: .zero, time: 3)
        sink.pid = 101
        input.end(inside: true)
        XCTAssertEqual(switches, 1)
        XCTAssertTrue(sink.events.isEmpty)
    }

    @MainActor
    func testControlAndOptionToggleStackAndClearWithEachGesture() throws {
        let sink = RecordingSink()
        let input = try makeInput(sink)
        func tap(_ key: KeyboardKey) {
            input.begin(key, at: .zero, time: 0)
            input.end(inside: true)
        }

        tap(.option)
        tap(.control)
        tap(.shift)
        tap(.command)
        let all: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
        XCTAssertEqual(input.modifiers, all)
        XCTAssertTrue(sink.events.isEmpty)
        tap(.key(CGKeyCode(kVK_ANSI_A)))
        tap(.space)
        XCTAssertEqual(sink.events.map(\.flags), [all, all, [], []])

        tap(.control)
        tap(.option)
        tap(.control)
        input.begin(.backspace, at: .zero, time: 1)
        XCTAssertFalse(input.repeatDelete(at: 2))
        input.end(inside: true)
        XCTAssertEqual(sink.events.suffix(2).map(\.flags), [.maskAlternate, .maskAlternate])
        XCTAssertTrue(input.modifiers.isEmpty)

        tap(.option)
        tap(.control)
        input.begin(.key(CGKeyCode(kVK_ANSI_C)), at: .zero, time: 3)
        input.cancel()
        input.end(inside: true)
        XCTAssertTrue(input.modifiers.isEmpty)
        tap(.control)
        input.begin(.option, at: .zero, time: 4)
        input.end(inside: false)
        XCTAssertTrue(input.modifiers.isEmpty)
        XCTAssertEqual(sink.events.count, 6)
    }

    func testAllPhysicalLettersNumbersAndEditingKeysUseMacVirtualCodes() {
        let cells = layout(.whole).cells
        let letters = cells.filter { $0.normal.first?.isLetter == true }
        let digits = cells.filter { $0.normal.first?.isNumber == true }
        XCTAssertEqual(letters.map(\.normal).joined(), "qwertyuiopasdfghjklzxcvbnm")
        XCTAssertEqual(letters.map { $0.legend(shift: true, chinese: false) }.joined(), "QWERTYUIOPASDFGHJKLZXCVBNM")
        XCTAssertEqual(digits.map(\.normal).joined(), "1234567890")
        XCTAssertEqual(digits.map { $0.legend(shift: true, chinese: false) }.joined(), "!@#$%^&*()")
        let codes = [
            kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_E, kVK_ANSI_R, kVK_ANSI_T, kVK_ANSI_Y, kVK_ANSI_U,
            kVK_ANSI_I, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_A, kVK_ANSI_S, kVK_ANSI_D, kVK_ANSI_F,
            kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_Z, kVK_ANSI_X,
            kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_B, kVK_ANSI_N, kVK_ANSI_M,
            kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
            kVK_ANSI_8, kVK_ANSI_9, kVK_ANSI_0
        ]
        XCTAssertEqual((letters + digits).map(\.key), codes.map { .key(CGKeyCode($0)) })
        for code in [kVK_Escape, kVK_Tab, kVK_Return, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
                     kVK_ANSI_Minus, kVK_ANSI_Equal, kVK_ANSI_LeftBracket, kVK_ANSI_RightBracket,
                     kVK_ANSI_Backslash, kVK_ANSI_Grave, kVK_ANSI_Semicolon, kVK_ANSI_Quote,
                     kVK_ANSI_Comma, kVK_ANSI_Period, kVK_ANSI_Slash] {
            XCTAssertEqual(cells.filter { $0.key == .key(CGKeyCode(code)) }.count, 1)
        }
    }

    func testChinesePunctuationChangesLegendsWithoutChangingPhysicalKeys() throws {
        let keyboard = layout(.whole)
        for (code, normal, shifted) in [(kVK_ANSI_Comma, "，", "《"), (kVK_ANSI_Period, "。", "》"),
                                         (kVK_ANSI_Semicolon, "；", "："), (kVK_ANSI_Slash, "/", "？")] {
            let key = KeyboardKey.key(CGKeyCode(code))
            let cell = try XCTUnwrap(keyboard.cells.first { $0.key == key })
            XCTAssertEqual(cell.legend(shift: false, chinese: true), normal)
            XCTAssertEqual(cell.legend(shift: true, chinese: true), shifted)
            XCTAssertEqual(keyboard.key(at: cell.rect.center), key)
        }
    }

    @MainActor
    func testChangingSourceAndResizingDoesNotDesynchronizeViewHitTesting() {
        let view = KeyboardView(part: .whole, frame: .zero)
        for screen in screens {
            guard let frame = KeyboardLayout.frames(in: screen, split: false)[.whole] else {
                XCTFail("Missing keyboard frame")
                return
            }
            view.setFrameSize(frame.size)
            for chinese in [true, false, nil] {
                view.update(sourceName: "Input source", chinese: chinese, shift: true, command: false, speaking: false)
                let layout = KeyboardLayout(part: .whole, bounds: view.bounds)
                for cell in layout.cells {
                    XCTAssertEqual(view.key(at: cell.rect.center), cell.key)
                }
            }
        }
    }

    @MainActor
    func testScreenCoordinatesAndCancellationOnAnUnorderedPanel() throws {
        _ = NSApplication.shared
        let view = KeyboardView(part: .whole, frame: CGRect(x: 0, y: 0, width: 960, height: 320))
        let panel = PillPanel(content: view)
        defer { panel.close() }
        panel.setFrameOrigin(CGPoint(x: 45, y: 56))
        XCTAssertFalse(panel.isVisible)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(view.acceptsFirstMouse(for: nil))
        let expected = KeyboardKey.key(CGKeyCode(kVK_ANSI_E))
        let cell = try XCTUnwrap(layout(.whole).cells.first { $0.key == expected })
        let point = panel.convertPoint(toScreen: view.convert(cell.rect.center, to: nil))
        let outside = panel.convertPoint(toScreen: view.convert(.zero, to: nil))
        XCTAssertEqual(view.key(atScreenPoint: point), expected)
        XCTAssertNil(view.key(atScreenPoint: outside))
        var began: [KeyboardKey] = []
        var ended: [KeyboardKey] = []
        var cancelled = 0
        view.onDown = { key, _, _ in began.append(key) }
        view.onUp = { key, _, _ in ended.append(key) }
        view.onCancel = { cancelled += 1 }
        view.pressBegan(at: point, time: 0)
        view.pressEnded(at: point, time: 0.1)
        view.pressEnded(at: point, time: 0.2)
        view.pressBegan(at: point, time: 0.3)
        view.pressMoved(at: outside, time: 0.4)
        view.pressCancelled()
        view.pressCancelled()
        view.pressEnded(at: point, time: 0.5)
        view.pressBegan(at: outside, time: 0.6)
        view.pressEnded(at: point, time: 0.7)
        XCTAssertEqual(began, [expected, expected])
        XCTAssertEqual(ended, [expected])
        XCTAssertEqual(cancelled, 1)
    }

    private func layout(_ part: KeyboardPart) -> KeyboardLayout {
        KeyboardLayout(part: part, bounds: CGRect(x: 0, y: 0, width: part == .whole ? 960 : 450, height: 320))
    }
}
