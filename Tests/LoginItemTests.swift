import ServiceManagement
import XCTest
@testable import PianoPill

private final class SimulatedLoginService: LoginItemService {
    var status = SMAppService.Status.notRegistered
    var registrations = 0
    var removals = 0
    var failing = false

    func register() throws {
        registrations += 1
        if failing { throw CocoaError(.fileWriteNoPermission) }
        status = .enabled
    }

    func unregister() throws {
        removals += 1
        if failing { throw CocoaError(.fileWriteNoPermission) }
        status = .notRegistered
    }
}

@MainActor
final class LoginItemTests: XCTestCase {
    private func makeStore() throws -> UserDefaults {
        let name = "PianoPillLoginTests." + UUID().uuidString
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    func testRegistersOnceAndRespectsOptOutAcrossLaunches() throws {
        let service = SimulatedLoginService()
        let store = try makeStore()
        let item = LoginItem(service: service, defaults: store)
        item.registerOnFirstLaunch()
        item.registerOnFirstLaunch()
        XCTAssertEqual(item.status, .enabled)
        XCTAssertEqual(service.registrations, 1)
        item.setEnabled(false)
        XCTAssertEqual(service.removals, 1)
        let next = LoginItem(service: service, defaults: store)
        next.registerOnFirstLaunch()
        XCTAssertFalse(next.registered)
        XCTAssertEqual(service.registrations, 1)
        next.setEnabled(true)
        XCTAssertEqual(next.status, .enabled)
    }

    func testFirstLaunchRegistersAppWithoutExistingRecord() throws {
        let service = SimulatedLoginService()
        let store = try makeStore()
        service.status = .notFound
        let item = LoginItem(service: service, defaults: store)
        item.registerOnFirstLaunch()
        XCTAssertTrue(item.registered)
        XCTAssertEqual(service.registrations, 1)

        service.status = .notFound
        let next = LoginItem(service: service, defaults: store)
        next.registerOnFirstLaunch()
        XCTAssertFalse(next.registered)
        XCTAssertEqual(service.registrations, 1)
    }

    func testSystemApprovalAndExternalRemovalAreRespected() throws {
        let service = SimulatedLoginService()
        let store = try makeStore()
        service.status = .requiresApproval
        let item = LoginItem(service: service, defaults: store)
        item.registerOnFirstLaunch()
        XCTAssertTrue(item.registered)
        XCTAssertEqual(item.status, .requiresApproval)
        service.status = .enabled
        item.refresh()
        XCTAssertEqual(item.status, .enabled)
        service.status = .notRegistered
        let next = LoginItem(service: service, defaults: store)
        next.registerOnFirstLaunch()
        XCTAssertFalse(next.registered)
        XCTAssertEqual(service.registrations, 0)
    }

    func testServiceFailureKeepsRealStatusAndAllowsManualRetry() throws {
        let service = SimulatedLoginService()
        let item = LoginItem(service: service, defaults: try makeStore())
        service.failing = true
        item.registerOnFirstLaunch()
        item.refresh()
        XCTAssertFalse(item.registered)
        XCTAssertFalse(item.failure?.isEmpty ?? true)
        service.failing = false
        item.setEnabled(true)
        XCTAssertTrue(item.registered)
        XCTAssertNil(item.failure)
        service.failing = true
        item.setEnabled(false)
        XCTAssertTrue(item.registered)
        XCTAssertFalse(item.failure?.isEmpty ?? true)
    }
}
