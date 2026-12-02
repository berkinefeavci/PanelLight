import CoreGraphics
import XCTest
@testable import MonitorBar

final class DisplayAdjustmentTests: XCTestCase {
    func testContrastUsesNeutralMidpointAndPreservesChannelValues() {
        let original: [Float] = [0, 0.25, 0.5, 0.75, 1]
        XCTAssertEqual(adjustedContrastTable(original, percent: 50), original)
        XCTAssertEqual(adjustedContrastTable(original, percent: 0), [0.25, 0.375, 0.5, 0.625, 0.75])
        XCTAssertEqual(adjustedContrastTable(original, percent: 100), [0, 0.125, 0.5, 0.875, 1])
    }

    // A gamma table on the built-in panel washed the M5 Pro XDR screen out to white; it must never get one.
    func testBuiltInPanelNeverGetsAGammaTable() {
        XCTAssertFalse(GammaContrastController.usesGamma(isBuiltIn: true, tableCapacity: 1024))
        XCTAssertFalse(GammaContrastController.usesGamma(isBuiltIn: false, tableCapacity: 0))
        XCTAssertTrue(GammaContrastController.usesGamma(isBuiltIn: false, tableCapacity: 1024))
    }

    func testRedNightHandsScreensWithoutGammaToTheRedLayer() {
        let controller = GammaContrastController()
        let missing: CGDirectDisplayID = 0x7FFF_FF01
        XCTAssertEqual(controller.setRedNight(on: [missing]), [missing])
        XCTAssertTrue(controller.adjustedDisplays.isEmpty)
        XCTAssertEqual(controller.setRedNight(on: []), [])
        XCTAssertFalse(controller.apply(80, to: missing))
    }
}
