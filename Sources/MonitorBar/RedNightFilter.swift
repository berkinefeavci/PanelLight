import Foundation

// One snapshot of the Color Filters setting (System Settings › Accessibility › Display › Color filters).
struct ColorFilterState: Equatable {
    var enabled: Bool
    var type: Int
    var hue: Double
    var intensity: Double

    // "Color tint" at full strength on hue 0: every display shows only shades of red.
    static let red = ColorFilterState(enabled: true, type: 16, hue: 0, intensity: 1)

    var isRed: Bool {
        enabled && type == Self.red.type && abs(hue - Self.red.hue) < 0.01 && intensity > 0.99
    }
}

protocol ColorFilterSettings: AnyObject {
    func read() -> ColorFilterState
    func write(_ state: ColorFilterState)
}

// MediaAccessibility owns the setting; the window server applies it after compositing, on every display.
final class SystemColorFilters: ColorFilterSettings {
    private static let colorCategory = 1

    private let getEnabled: @convention(c) (Int) -> Bool
    private let setEnabled: @convention(c) (Int, Bool) -> Void
    private let getType: @convention(c) (Int) -> Int
    private let setType: @convention(c) (Int, Int) -> Void
    private let getHue: @convention(c) () -> Double
    private let setHue: @convention(c) (Double) -> Void
    private let getIntensity: @convention(c) () -> Double
    private let setIntensity: @convention(c) (Double) -> Void

    init?() {
        guard let handle = dlopen("/System/Library/Frameworks/MediaAccessibility.framework/MediaAccessibility",
                                  RTLD_NOW) else { return nil }
        func load<T>(_ name: String, as type: T.Type) -> T? { dlsym(handle, name).map { unsafeBitCast($0, to: type) } }
        guard let getEnabled = load("MADisplayFilterPrefGetCategoryEnabled", as: (@convention(c) (Int) -> Bool).self),
              let setEnabled = load("MADisplayFilterPrefSetCategoryEnabled", as: (@convention(c) (Int, Bool) -> Void).self),
              let getType = load("MADisplayFilterPrefGetType", as: (@convention(c) (Int) -> Int).self),
              let setType = load("MADisplayFilterPrefSetType", as: (@convention(c) (Int, Int) -> Void).self),
              let getHue = load("MADisplayFilterPrefGetSingleColorHue", as: (@convention(c) () -> Double).self),
              let setHue = load("MADisplayFilterPrefSetSingleColorHue", as: (@convention(c) (Double) -> Void).self),
              let getIntensity = load("MADisplayFilterPrefGetSingleColorIntensity", as: (@convention(c) () -> Double).self),
              let setIntensity = load("MADisplayFilterPrefSetSingleColorIntensity", as: (@convention(c) (Double) -> Void).self)
        else { return nil }
        self.getEnabled = getEnabled
        self.setEnabled = setEnabled
        self.getType = getType
        self.setType = setType
        self.getHue = getHue
        self.setHue = setHue
        self.getIntensity = getIntensity
        self.setIntensity = setIntensity
    }

    func read() -> ColorFilterState {
        ColorFilterState(enabled: getEnabled(Self.colorCategory), type: getType(Self.colorCategory),
                         hue: getHue(), intensity: getIntensity())
    }

    // Switch off before changing the filter, and on only after it is set, so the old filter never flashes.
    func write(_ state: ColorFilterState) {
        if !state.enabled { setEnabled(Self.colorCategory, false) }
        setType(Self.colorCategory, state.type)
        setHue(state.hue)
        setIntensity(state.intensity)
        if state.enabled { setEnabled(Self.colorCategory, true) }
    }
}

// Red night through macOS's own Color Filters. The filter is applied after compositing, so the built-in panel,
// monitors, video planes, Space transitions and the pointer all turn red together. Earlier routes failed on the
// M5 Pro: its built-in panel ignores gamma tables (Apple FB22273730) or, with auto-brightness, washes out to white;
// a multiplied red window went white whenever the window server composited it without a backdrop.
final class RedNightFilter {
    private static let savedKey = "redNightSavedColorFilter"

    private let settings: ColorFilterSettings?
    private let defaults: UserDefaults

    init(settings: ColorFilterSettings? = SystemColorFilters(), defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
    }

    var isAvailable: Bool { settings != nil }

    var isOn: Bool { settings?.read().isRed ?? false }

    // The user's own Color Filters setting is kept, across a crash too, and given back when red night ends.
    @discardableResult func turnOn() -> Bool {
        guard let settings else { return false }
        let current = settings.read()
        if !current.isRed && saved == nil { saved = current }
        settings.write(.red)
        return true
    }

    func turnOff() {
        guard let settings else { return }
        if let saved {
            settings.write(saved)
        } else {
            var current = settings.read()
            if current.isRed {
                current.enabled = false
                settings.write(current)
            }
        }
        saved = nil
    }

    // A crash left red on screen while red night is off.
    func recover() {
        if saved != nil { turnOff() }
    }

    // The user changed Color Filters in System Settings while red night was on: their choice stays.
    func forget() { saved = nil }

    private var saved: ColorFilterState? {
        get {
            guard let value = defaults.dictionary(forKey: Self.savedKey),
                  let enabled = value["enabled"] as? Bool, let type = value["type"] as? Int,
                  let hue = value["hue"] as? Double, let intensity = value["intensity"] as? Double else { return nil }
            return ColorFilterState(enabled: enabled, type: type, hue: hue, intensity: intensity)
        }
        set {
            guard let newValue else { return defaults.removeObject(forKey: Self.savedKey) }
            defaults.set(["enabled": newValue.enabled, "type": newValue.type, "hue": newValue.hue,
                          "intensity": newValue.intensity], forKey: Self.savedKey)
        }
    }
}
