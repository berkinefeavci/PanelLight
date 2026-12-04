import XCTest
import SwiftUI
@testable import MonitorBar

/// Offscreen PNGs of the Pro screens for review. Runs only with PANELLIGHT_RENDER_DIR=<existing folder>:
///   PANELLIGHT_RENDER_DIR=/tmp/pl swift test --filter ProRenderTests
@MainActor final class ProRenderTests: XCTestCase {
    private func render<V: View>(_ view: V, name: String, into dir: String) throws {
        let content = view
            .padding(14).frame(width: 300).fixedSize(horizontal: false, vertical: true)
            .background(Color(white: 0.12))
            .preferredColorScheme(.dark)
        let host = NSHostingView(rootView: content)
        host.appearance = NSAppearance(named: .darkAqua)
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host   // never shown: it only gives the controls a window to draw in
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), name)
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }

    func testRenderProScreens() throws {
        guard let dir = ProcessInfo.processInfo.environment["PANELLIGHT_RENDER_DIR"] else { throw XCTSkip("set PANELLIGHT_RENDER_DIR") }
        for (name, status) in [("pro-trial", ProAccess.Status.trial(daysLeft: 5)), ("pro-free", .free),
                               ("pro-licensed", .licensed), ("pro-early", .earlyAdopter)] {
            let model = MonitorModel(proStatus: { status })
            try render(VStack(alignment: .leading, spacing: 6) {
                Text("PanelLight Pro").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                ProSettingsView(model: model)
            }.font(.system(size: 11)), name: "\(name).png", into: dir)
        }
        let free = MonitorModel(proStatus: { .free })
        try render(VStack(alignment: .leading, spacing: 8) {
            ProLockedRow(title: "Software dimming", detail: "These displays have no DDC/CI brightness. Dimming them is part of Pro.")
                .font(.system(size: 11, weight: .medium))
            Divider()
            ScheduleSettingsView(model: free, tint: .blue)
        }.font(.system(size: 11)), name: "locked-free.png", into: dir)
        let pro = MonitorModel(proStatus: { .licensed })
        pro.setSchedule(BrightnessSchedule(enabled: true))
        UserDefaults.standard.removeObject(forKey: "schedule.enabled")
        try render(ScheduleSettingsView(model: pro, tint: .blue).font(.system(size: 11)), name: "schedule-pro.png", into: dir)
        BrightnessSchedule().save()
        for key in ["schedule.enabled", "schedule.nightStart", "schedule.nightEnd", "schedule.nightBrightness", "schedule.dayBrightness"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
