import CoreGraphics
import Foundation

func adjustedContrastTable(_ values: [CGGammaValue], percent: Double) -> [CGGammaValue] {
    let factor = Float(0.5 + min(100, max(0, percent)) / 100)
    return values.map { min(1, max(0, ($0 - 0.5) * factor + 0.5)) }
}

// Contrast through the display's gamma table: the built-in display, and monitors that keep DDC/CI contrast fixed.
final class GammaContrastController {
    // The key name predates external displays; kept so a crash in an older build is still recovered.
    private static let modifiedKey = "builtInGammaModified"

    // A crash skips restore, leaving the contrast curve on screen until the next launch.
    static func recoverAfterCrash() {
        guard UserDefaults.standard.bool(forKey: modifiedKey) else { return }
        CGDisplayRestoreColorSyncSettings()
        UserDefaults.standard.set(false, forKey: modifiedKey)
    }

    private typealias Table = ([CGGammaValue], [CGGammaValue], [CGGammaValue])
    private var originals: [CGDirectDisplayID: Table] = [:]

    private var contrast: [CGDirectDisplayID: Double] = [:]
    private var nightDisplays: Set<CGDirectDisplayID> = []

    // Both features share one original table. Disabling either leaves the other in effect.
    func setRedNight(on displays: Set<CGDirectDisplayID>) -> Bool {
        let affected = nightDisplays.union(displays)
        nightDisplays = displays
        var success = true
        for id in affected {
            if displays.contains(id) || contrast[id] != nil {
                if !write(contrast[id] ?? 50, to: id) { success = false }
            } else {
                restore(id)
            }
        }
        return success
    }

    var redNightDisplays: Set<CGDirectDisplayID> { nightDisplays }

    // macOS drops a display's gamma table when a monitor sleeps, wakes or reloads its profile, often without a reconfiguration event.
    func reassertRedNight() {
        for id in nightDisplays where !showsRedOnly(id) { _ = write(contrast[id] ?? 50, to: id) }
    }

    private func showsRedOnly(_ display: CGDirectDisplayID) -> Bool {
        let capacity = CGDisplayGammaTableCapacity(display)
        guard capacity > 0 else { return true }
        var red = [CGGammaValue](repeating: 0, count: Int(capacity)), green = red, blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &red, &green, &blue, &count) == .success else { return true }
        return !green.prefix(Int(count)).contains { $0 > 0 } && !blue.prefix(Int(count)).contains { $0 > 0 }
    }

    func clearContrast(_ display: CGDirectDisplayID) {
        contrast.removeValue(forKey: display)
        if nightDisplays.contains(display) { _ = write(50, to: display) }
        else { restore(display) }
    }

    var adjustedDisplays: Set<CGDirectDisplayID> { Set(originals.keys) }

    func apply(_ percent: Double, to display: CGDirectDisplayID) -> Bool {
        guard write(percent, to: display) else { return false }
        contrast[display] = percent
        return true
    }

    private func write(_ percent: Double, to display: CGDirectDisplayID) -> Bool {
        if originals[display] == nil {
            let capacity = CGDisplayGammaTableCapacity(display)
            guard capacity > 0 else { return false }
            var red = [CGGammaValue](repeating: 0, count: Int(capacity))
            var green = red
            var blue = red
            var count: UInt32 = 0
            guard CGGetDisplayTransferByTable(display, capacity, &red, &green, &blue, &count) == .success,
                  count > 0 else { return false }
            originals[display] = (Array(red.prefix(Int(count))), Array(green.prefix(Int(count))),
                                  Array(blue.prefix(Int(count))))
        }
        guard let original = originals[display] else { return false }
        let red = adjustedContrastTable(original.0, percent: percent)
        let green = nightDisplays.contains(display) ? Array(repeating: CGGammaValue(0), count: red.count) : adjustedContrastTable(original.1, percent: percent)
        let blue = nightDisplays.contains(display) ? green : adjustedContrastTable(original.2, percent: percent)
        guard CGSetDisplayTransferByTable(display, UInt32(red.count), red, green, blue) == .success else { return false }
        UserDefaults.standard.set(true, forKey: Self.modifiedKey)
        return true
    }

    func restore(_ display: CGDirectDisplayID) {
        contrast.removeValue(forKey: display)
        nightDisplays.remove(display)
        if let original = originals.removeValue(forKey: display) {
            _ = CGSetDisplayTransferByTable(display, UInt32(original.0.count), original.0, original.1, original.2)
        }
        if originals.isEmpty { UserDefaults.standard.set(false, forKey: Self.modifiedKey) }
    }

    func restoreAll() {
        for display in adjustedDisplays { restore(display) }
        UserDefaults.standard.set(false, forKey: Self.modifiedKey)
    }
}
