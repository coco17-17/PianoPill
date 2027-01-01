import Foundation

@MainActor
private final class RecordingKeyboard: AccessibilityKeyboardService {
    var enabled: Bool? = false
    var inUse = false
    var otherFeaturesActive = false
    var denyWrites = false
    var onOpen: (() throws -> Void)?
    var writes: [Bool?] = []
    var opens = 0
    var closes = 0

    func setEnabled(_ value: Bool?) -> Bool {
        guard !denyWrites else { return false }
        writes.append(value)
        enabled = value
        return true
    }

    func open() async throws {
        opens += 1
        try onOpen?()
        inUse = true
    }

    func close() {
        if inUse { closes += 1 }
        inUse = false
    }
}

@main @MainActor
enum LockKeyboardTests {
    static func main() async {
        let service = RecordingKeyboard()
        let keyboard = LockScreenKeyboard(service: service)
        await keyboard.update(locked: false, awake: true)
        await keyboard.update(locked: true, awake: false)
        precondition(service.writes.isEmpty)
        for previous: Bool? in [false, nil] {
            service.enabled = previous
            await keyboard.update(locked: true, awake: true)
            await keyboard.update(locked: true, awake: true)
            precondition(service.enabled == true && service.inUse)
            await keyboard.update(locked: true, awake: false)
            precondition(service.enabled == previous && !service.inUse)
        }
        precondition(service.writes == [true, false, true, nil])
        precondition(service.opens == 2 && service.closes == 2)

        for (enabled, busy, other) in [(true, false, false), (false, true, false), (false, false, true)] {
            let existing = RecordingKeyboard()
            existing.enabled = enabled
            existing.inUse = busy
            existing.otherFeaturesActive = other
            let guardKeyboard = LockScreenKeyboard(service: existing)
            await guardKeyboard.update(locked: true, awake: true)
            guardKeyboard.restore()
            precondition(existing.writes.isEmpty && existing.opens == 0 && existing.closes == 0)
        }

        service.onOpen = { [weak keyboard] in keyboard?.restore() }
        await keyboard.update(locked: true, awake: true)
        precondition(!service.inUse && service.enabled == nil && service.closes == 3)
        service.onOpen = { throw CocoaError(.executableNotLoadable) }
        await keyboard.update(locked: true, awake: true)
        precondition(!service.inUse && service.enabled == nil)
        service.denyWrites = true
        await keyboard.update(locked: true, awake: true)
        precondition(service.opens == 4)

        service.denyWrites = false
        service.onOpen = nil
        await keyboard.update(locked: true, awake: true)
        service.otherFeaturesActive = true
        await keyboard.update(locked: false, awake: true)
        precondition(service.enabled == nil && service.inUse && service.closes == 3)
        print("Lock keyboard lifecycle tests passed.")
    }
}
