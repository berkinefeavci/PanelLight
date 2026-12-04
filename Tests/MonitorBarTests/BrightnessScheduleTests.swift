import XCTest
@testable import MonitorBar

@MainActor final class BrightnessScheduleTests: XCTestCase {
    private func date(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: hour, minute: minute))!
    }

    func testNightAcrossMidnight() {
        let schedule = BrightnessSchedule(nightStart: 22 * 60, nightEnd: 7 * 60)
        XCTAssertTrue(schedule.isNight(at: date(23)))
        XCTAssertTrue(schedule.isNight(at: date(3)))
        XCTAssertFalse(schedule.isNight(at: date(7)))
        XCTAssertFalse(schedule.isNight(at: date(12)))
        XCTAssertTrue(schedule.isNight(at: date(22)))
    }

    func testNightWithinOneDayAndEqualTimes() {
        XCTAssertTrue(BrightnessSchedule(nightStart: 1 * 60, nightEnd: 5 * 60).isNight(at: date(2)))
        XCTAssertFalse(BrightnessSchedule(nightStart: 1 * 60, nightEnd: 5 * 60).isNight(at: date(23)))
        XCTAssertFalse(BrightnessSchedule(nightStart: 600, nightEnd: 600).isNight(at: date(10)))
    }

    func testLevelFollowsThePeriod() {
        let schedule = BrightnessSchedule(enabled: true, nightStart: 22 * 60, nightEnd: 7 * 60, nightBrightness: 20, dayBrightness: 90)
        XCTAssertEqual(schedule.level(at: date(23)), 20)
        XCTAssertEqual(schedule.level(at: date(9)), 90)
    }

    func testSavesAndLoadsAndIgnoresOldKeys() throws {
        let name = "PanelLightTests.schedule.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        for key in LegacySettings.obsoleteKeys { defaults.set(true, forKey: key) }
        XCTAssertEqual(BrightnessSchedule.load(from: defaults), BrightnessSchedule(), "0.1.x leftovers are not read")
        let saved = BrightnessSchedule(enabled: true, nightStart: 21 * 60 + 30, nightEnd: 6 * 60, nightBrightness: 15, dayBrightness: 70)
        saved.save(to: defaults)
        XCTAssertEqual(BrightnessSchedule.load(from: defaults), saved)
        defaults.set(500, forKey: "schedule.dayBrightness")
        defaults.set(99_999, forKey: "schedule.nightStart")
        let clamped = BrightnessSchedule.load(from: defaults)
        XCTAssertEqual(clamped.dayBrightness, 100)
        XCTAssertEqual(clamped.nightStart, 24 * 60 - 1)
    }

    func testProStatusSwitchesWithoutRestart() {
        var status = ProAccess.Status.trial(daysLeft: 3)
        let model = MonitorModel(proStatus: { status })
        XCTAssertTrue(model.isPro)
        status = .free
        model.refreshPro()
        XCTAssertFalse(model.isPro)
        XCTAssertTrue(model.proLockedDisplays.isEmpty, "no displays, nothing locked")
        status = .licensed
        model.refreshPro()
        XCTAssertTrue(model.isPro)
    }
}
