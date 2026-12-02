import AppKit

// M5 Pro built-in panels accept a gamma table but never show it (Apple FB22273730). There red night uses a
// click-through pure red layer that the window server multiplies with everything beneath it.
@MainActor final class RedNightOverlay {
    private var windows: [UInt32: NSWindow] = [:]

    func show(on ids: Set<UInt32>) {
        for id in Set(windows.keys).subtracting(ids) { windows.removeValue(forKey: id)?.orderOut(nil) }
        for id in ids {
            guard let screen = NSScreen.screens.first(where: {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
            }) else {
                windows.removeValue(forKey: id)?.orderOut(nil)
                continue
            }
            let window = windows[id] ?? Self.makeWindow()
            windows[id] = window
            if window.frame != screen.frame { window.setFrame(screen.frame, display: true) }
            window.orderFrontRegardless()
        }
    }

    private static func makeWindow() -> NSWindow {
        let window = SoftwareDimmer.makeOverlayWindow()
        window.backgroundColor = .clear
        // Above the PanelLight panel too, so nothing on the panel stays white; it still ignores the mouse.
        window.level = .screenSaver
        // Screenshots and screen sharing keep their real colors.
        window.sharingType = .none
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        view.layer?.compositingFilter = "multiplyBlendMode"
        window.contentView = view
        return window
    }
}
