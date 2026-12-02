import CoreGraphics
import Foundation

func adjustedContrastTable(_ values: [CGGammaValue], percent: Double) -> [CGGammaValue] {
    let factor = Float(0.5 + min(100, max(0, percent)) / 100)
    return values.map { min(1, max(0, ($0 - 0.5) * factor + 0.5)) }
}

// Contrast and red night through the display's gamma table, for external monitors only.
final class GammaContrastController {
    // Built-in panels never get a gamma table. On M5 Pro/Max the table is accepted but never shown (Apple FB22273730),
    // and on a built-in XDR panel with auto-brightness macOS stretches it over the whole EDR range: the screen washes
    // out to white and can stay that way after the app quits. Screen captures still look normal, so it is easy to miss.
    static func usesGamma(isBuiltIn: Bool, tableCapacity: UInt32) -> Bool { !isBuiltIn && tableCapacity > 0 }

    static func usesGamma(_ display: CGDirectDisplayID) -> Bool {
        usesGamma(isBuiltIn: CGDisplayIsBuiltin(display) != 0, tableCapacity: CGDisplayGammaTableCapacity(display))
    }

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
    // Returns the displays that stay unred here (the built-in panel, screens without a gamma table, failed writes);
    // the caller covers those with the red layer instead.
    func setRedNight(on displays: Set<CGDirectDisplayID>) -> Set<CGDirectDisplayID> {
        let targets = displays.filter(Self.usesGamma)
        let affected = nightDisplays.union(targets)
        nightDisplays = targets
        var uncovered = displays.subtracting(targets)
        for id in affected {
            if targets.contains(id) || contrast[id] != nil {
                if !write(contrast[id] ?? 50, to: id), targets.contains(id) { uncovered.insert(id) }
            } else {
                restore(id)
            }
        }
        return uncovered
    }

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
        guard Self.usesGamma(display) else { return false }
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
