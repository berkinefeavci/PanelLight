import Foundation

// Timed day/night brightness (Pro). It existed in 0.1.x and was removed in 0.2.0; this is the same
// day/night rule with its own preference keys, so values left by 0.1.x are never read.
struct BrightnessSchedule: Equatable {
    var enabled = false
    /// Minutes after midnight.
    var nightStart = 22 * 60
    var nightEnd = 7 * 60
    var nightBrightness = 25.0
    var dayBrightness = 80.0

    func isNight(at date: Date, calendar: Calendar = .current) -> Bool {
        let now = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if nightStart == nightEnd { return false }
        if nightStart < nightEnd { return now >= nightStart && now < nightEnd }
        return now >= nightStart || now < nightEnd
    }

    func level(at date: Date, calendar: Calendar = .current) -> Double {
        isNight(at: date, calendar: calendar) ? nightBrightness : dayBrightness
    }

    private enum Key {
        static let enabled = "schedule.enabled", start = "schedule.nightStart", end = "schedule.nightEnd"
        static let night = "schedule.nightBrightness", day = "schedule.dayBrightness"
    }

    static func load(from defaults: UserDefaults = .standard) -> BrightnessSchedule {
        var value = BrightnessSchedule()
        value.enabled = defaults.bool(forKey: Key.enabled)
        if defaults.object(forKey: Key.start) != nil { value.nightStart = clampMinutes(defaults.integer(forKey: Key.start)) }
        if defaults.object(forKey: Key.end) != nil { value.nightEnd = clampMinutes(defaults.integer(forKey: Key.end)) }
        if defaults.object(forKey: Key.night) != nil { value.nightBrightness = clampLevel(defaults.double(forKey: Key.night)) }
        if defaults.object(forKey: Key.day) != nil { value.dayBrightness = clampLevel(defaults.double(forKey: Key.day)) }
        return value
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: Key.enabled)
        defaults.set(nightStart, forKey: Key.start)
        defaults.set(nightEnd, forKey: Key.end)
        defaults.set(nightBrightness, forKey: Key.night)
        defaults.set(dayBrightness, forKey: Key.day)
    }

    private static func clampMinutes(_ value: Int) -> Int { min(24 * 60 - 1, max(0, value)) }
    private static func clampLevel(_ value: Double) -> Double { min(100, max(0, value)) }
}
