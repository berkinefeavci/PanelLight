import XCTest
@testable import MonitorBar

/// Keys come from lisans-sunucusu/test/vector.json (a TEST-ONLY key pair), so the server and the app agree on the same bytes.
final class LicenseTests: XCTestCase {
    private let testKey = Data(base64Encoded: "yPj+HQj/j2TL8ho/0leBeLQbsWUY9T0OOrlCSYFkLNc=")!
    // vector.json: products 1 (Healthy Battery), issued 2026-10-16, id 0102030405060708
    private let batteryKey = "BEA1-AEAQCIABAIBQIBIGA4EENGBHDOTJY4ZX6DIHYH4J3PJFLIDVLXJCMHRTR7O63FOZPFEXGQS74JSR4SIVEQ5PGKZCDNRAQEMR3GGUSQB2ZSKNFWWLEYPMIJUVBI"
    // The same test pair, signed for PanelLight only (products 2).
    private let panelKey = "BEA1-AEBACIB6IYOPN5AGWI6TODFP7LLPW5ADZVOZ6BPLTZUWZ5BERBAAUXR5PTAMWLT3ZQVKKLQIE6QUHTCFKZFOTYZNIM74BCJAQ3WB4FACUTNIEJSCRWHPKMKHAI"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func freshDefaults() -> UserDefaults {
        let name = "PanelLightTests.license.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testSharedVectorFileMatchesTheEmbeddedKeys() throws {
        let path = NSString(string: "~/Depo/30-39_Aktif_Isler/lisans-sunucusu/test/vector.json").expandingTildeInPath
        guard let data = FileManager.default.contents(atPath: path) else { throw XCTSkip("vector.json not on this machine") }
        let vector = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(vector["publicKey"] as? String, testKey.base64EncodedString())
        XCTAssertEqual(vector["license"] as? String, batteryKey)
        XCTAssertEqual(vector["products"] as? Int, 1)
        XCTAssertEqual(vector["issued"] as? String, "2026-10-16")
        XCTAssertEqual(vector["id"] as? String, "0102030405060708")
    }

    func testReadsTheVectorAndChecksTheProductBit() {
        XCTAssertEqual(LicenseKey.read(batteryKey, publicKey: testKey), .init(products: 1, issued: "2026-10-16", id: "0102030405060708"))
        XCTAssertEqual(LicenseKey.read(panelKey, publicKey: testKey)?.products, 2)
        XCTAssertTrue(LicenseKey.unlocksThisApp(panelKey, publicKey: testKey))
        XCTAssertFalse(LicenseKey.unlocksThisApp(batteryKey, publicKey: testKey), "another app's key does not unlock PanelLight")
        XCTAssertEqual(LicenseKey.productBit, 2)
    }

    func testPastedKeysAndRejections() {
        let spaced = "  " + panelKey.prefix(5).lowercased() + panelKey.dropFirst(5).enumerated()
            .map { $0.offset % 8 == 7 ? "\($0.element)-" : "\($0.element)" }.joined() + "\n"
        XCTAssertTrue(LicenseKey.unlocksThisApp(spaced, publicKey: testKey))
        var tampered = Array(panelKey)
        tampered[8] = tampered[8] == "A" ? "B" : "A"
        XCTAssertNil(LicenseKey.read(String(tampered), publicKey: testKey))
        XCTAssertNil(LicenseKey.read(panelKey), "a test-key license is not valid for the production key")
        XCTAssertNil(LicenseKey.read("BEA1-AAAA", publicKey: testKey))
        XCTAssertNil(LicenseKey.read("XYZ1-" + panelKey.dropFirst(5), publicKey: testKey))
        XCTAssertNil(LicenseKey.read("", publicKey: testKey))
        XCTAssertEqual(LicenseKey.productionPublicKey.count, 32)
    }

    func testNewInstallGetsSevenDaysThenFree() {
        let defaults = freshDefaults()
        ProAccess.bootstrapIfNeeded(defaults: defaults, existingUser: false, now: start)
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start, publicKey: testKey), .trial(daysLeft: 7))
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(6.5 * 86_400), publicKey: testKey), .trial(daysLeft: 1))
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(7 * 86_400), publicKey: testKey), .free)
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(-86_400), publicKey: testKey), .trial(daysLeft: 7),
                       "a clock set back does not extend the trial")
        ProAccess.bootstrapIfNeeded(defaults: defaults, existingUser: false, now: start.addingTimeInterval(30 * 86_400))
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(8 * 86_400), publicKey: testKey), .free,
                       "a relaunch does not restart the trial")
    }

    func testEarlyUserKeepsProForGoodAndIsDecidedOnce() {
        let defaults = freshDefaults()
        ProAccess.bootstrapIfNeeded(defaults: defaults, existingUser: true, now: start)
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(999 * 86_400), publicKey: testKey), .earlyAdopter)
        ProAccess.bootstrapIfNeeded(defaults: defaults, existingUser: false, now: start)
        XCTAssertNil(defaults.object(forKey: ProAccess.trialStartDefault), "the second launch does not start a trial")
    }

    func testExistingUserDetection() {
        XCTAssertTrue(ProAccess.looksLikeExistingUser(preferences: ["externalBarColor": "#3489FC"]))
        XCTAssertTrue(ProAccess.looksLikeExistingUser(preferences: ["NSStatusItem Visible Item-0": true]))
        XCTAssertTrue(ProAccess.looksLikeExistingUser(preferences: nil, loginItemRegistered: true))
        XCTAssertFalse(ProAccess.looksLikeExistingUser(preferences: nil))
        XCTAssertFalse(ProAccess.looksLikeExistingUser(preferences: [:]))
    }

    func testActivationStoresOnlyValidKeys() {
        let defaults = freshDefaults()
        ProAccess.bootstrapIfNeeded(defaults: defaults, existingUser: false, now: start)
        XCTAssertFalse(ProAccess.activate("BEA1-AAAA", defaults: defaults, publicKey: testKey))
        XCTAssertFalse(ProAccess.activate(batteryKey, defaults: defaults, publicKey: testKey))
        XCTAssertNil(defaults.string(forKey: ProAccess.licenseKeyDefault))
        XCTAssertTrue(ProAccess.activate(panelKey, defaults: defaults, publicKey: testKey))
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(400 * 86_400), publicKey: testKey), .licensed,
                       "a license never expires")
        ProAccess.deactivate(defaults: defaults)
        XCTAssertEqual(ProAccess.status(defaults: defaults, now: start.addingTimeInterval(8 * 86_400), publicKey: testKey), .free)
    }

    func testActivationLink() {
        XCTAssertEqual(ProAccess.key(fromActivationURL: URL(string: "panellight://activate?key=\(panelKey)")!), panelKey)
        XCTAssertNil(ProAccess.key(fromActivationURL: URL(string: "healthybattery://activate?key=x")!))
        XCTAssertNil(ProAccess.key(fromActivationURL: URL(string: "panellight://settings?key=x")!))
        XCTAssertNil(ProAccess.key(fromActivationURL: URL(string: "https://example.com/activate?key=x")!))
    }

    func testStoreLinks() {
        XCTAssertEqual(ProAccess.purchaseURL.absoluteString, "https://panellightapp.com/pro?from=app")
        XCTAssertEqual(ProAccess.restoreURL.absoluteString, "https://panellightapp.com/pro#restore")
    }

    func testInfoPlistRegistersTheActivationScheme() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Info.plist")
        let plist = try XCTUnwrap(NSDictionary(contentsOf: url))
        let types = try XCTUnwrap(plist["CFBundleURLTypes"] as? [[String: Any]])
        XCTAssertTrue(types.contains { ($0["CFBundleURLSchemes"] as? [String])?.contains("panellight") == true })
        XCTAssertEqual(plist["CFBundleShortVersionString"] as? String, "0.4.0")
    }
}
