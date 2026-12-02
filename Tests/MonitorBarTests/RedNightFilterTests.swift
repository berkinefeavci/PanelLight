import XCTest
@testable import MonitorBar

private final class FakeColorFilters: ColorFilterSettings {
    var state: ColorFilterState
    var writes = 0
    init(_ state: ColorFilterState) { self.state = state }
    func read() -> ColorFilterState { state }
    func write(_ state: ColorFilterState) {
        self.state = state
        writes += 1
    }
}

final class RedNightFilterTests: XCTestCase {
    private let grayscaleOff = ColorFilterState(enabled: false, type: 1, hue: 1, intensity: 0.4)
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "RedNightFilterTests")
        defaults.removePersistentDomain(forName: "RedNightFilterTests")
    }

    func testRedNightGivesBackTheUsersColorFilters() {
        let system = FakeColorFilters(grayscaleOff)
        let filter = RedNightFilter(settings: system, defaults: defaults)
        XCTAssertTrue(filter.turnOn())
        XCTAssertEqual(system.state, .red)
        XCTAssertTrue(filter.isOn)
        filter.turnOff()
        XCTAssertEqual(system.state, grayscaleOff)
        XCTAssertFalse(filter.isOn)
    }

    func testCrashKeepsTheOriginalSettingForTheNextLaunch() {
        let system = FakeColorFilters(grayscaleOff)
        RedNightFilter(settings: system, defaults: defaults).turnOn()
        // Next launch with red night still on: the saved setting is not overwritten by red.
        let relaunched = RedNightFilter(settings: system, defaults: defaults)
        relaunched.turnOn()
        relaunched.turnOff()
        XCTAssertEqual(system.state, grayscaleOff)
    }

    func testCrashRecoveryRemovesRedWhenRedNightIsOff() {
        let system = FakeColorFilters(grayscaleOff)
        RedNightFilter(settings: system, defaults: defaults).turnOn()
        RedNightFilter(settings: system, defaults: defaults).recover()
        XCTAssertEqual(system.state, grayscaleOff)
        let writes = system.writes
        RedNightFilter(settings: system, defaults: defaults).recover()
        XCTAssertEqual(system.writes, writes)
    }

    func testUserChoiceInSystemSettingsWins() {
        let system = FakeColorFilters(grayscaleOff)
        let filter = RedNightFilter(settings: system, defaults: defaults)
        filter.turnOn()
        system.state.enabled = false
        XCTAssertFalse(filter.isOn)
        filter.forget()
        filter.recover()
        XCTAssertFalse(system.state.enabled)
        XCTAssertEqual(system.state.type, ColorFilterState.red.type)
    }

    func testMissingSystemFiltersAreReported() {
        XCTAssertFalse(RedNightFilter(settings: nil, defaults: defaults).turnOn())
    }

    func testTheRealFiltersAreReachable() {
        XCTAssertNotNil(SystemColorFilters())
    }
}
