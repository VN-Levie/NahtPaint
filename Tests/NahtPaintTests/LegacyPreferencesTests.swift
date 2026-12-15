import Foundation
import XCTest
@testable import NahtPaint

final class LegacyPreferencesTests: XCTestCase {
    private func withDomains(_ test: (UserDefaults, String, String) throws -> Void) throws {
        let prefix = "NahtPaintTests." + UUID().uuidString
        let source = prefix + ".legacy"
        let destination = prefix + ".melab"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: destination))
        defer {
            defaults.removePersistentDomain(forName: source)
            defaults.removePersistentDomain(forName: destination)
        }
        try test(defaults, source, destination)
    }

    func testSetupAlreadyImportedAndUserResetSettings() throws {
        try withDomains { defaults, source, destination in
            defaults.setPersistentDomain(["appTheme": "dark"], forName: source)
            defaults.setPersistentDomain(["MeLabImportedV1": true], forName: destination)
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            XCTAssertNil(defaults.persistentDomain(forName: destination)?["appTheme"])
        }
    }

    func testLegacySettingsAndSparkleOptOutTransferWithoutChangingSource() throws {
        try withDomains { defaults, source, destination in
            let old: [String: Any] = [
                "appLanguage": "vi", "appTheme": "dark", "appVisibility": "menuBarOnly",
                "quickOpen": "singleClick", "imagePasteMode": "expandCanvas",
                "fitViewAfterPasting": false, "optimizeScreenshots": true,
                "clearCanvasOnCloseOrQuit": false, "didChooseCanvasCloseBehavior": true,
                "SUEnableAutomaticChecks": false,
                "NSWindow Frame NathPaint.Editor": "-200 80 720 640 0 0 1440 900 "
            ]
            defaults.setPersistentDomain(old, forName: source)
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            let copied = try XCTUnwrap(defaults.persistentDomain(forName: destination))
            XCTAssertEqual(copied.filter { old[$0.key] != nil } as NSDictionary, old as NSDictionary)
            XCTAssertEqual(defaults.object(forKey: "SUEnableAutomaticChecks") as? Bool, false)
            XCTAssertEqual(defaults.persistentDomain(forName: source) as NSDictionary?, old as NSDictionary)
        }
    }

    func testMeLabSettingsWinAndLaterResetsStayReset() throws {
        try withDomains { defaults, source, destination in
            defaults.setPersistentDomain(["appTheme": "dark", "appLanguage": "ja",
                                           "SUEnableAutomaticChecks": true, "quickOpen": "doubleClick"], forName: source)
            defaults.setPersistentDomain(["appTheme": "light", "SUEnableAutomaticChecks": false,
                                           "localOnly": 42], forName: destination)
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            XCTAssertEqual(defaults.string(forKey: "appTheme"), "light")
            XCTAssertEqual(defaults.string(forKey: "appLanguage"), "ja")
            XCTAssertEqual(defaults.string(forKey: "quickOpen"), "menuOnly")
            XCTAssertEqual(defaults.object(forKey: "SUEnableAutomaticChecks") as? Bool, false)
            XCTAssertEqual(defaults.integer(forKey: "localOnly"), 42)
            defaults.removeObject(forKey: "appLanguage")
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            XCTAssertNil(defaults.persistentDomain(forName: destination)?["appLanguage"])
        }
    }

    func testRejectsInvalidValuesAndNonPreferenceData() throws {
        try withDomains { defaults, source, destination in
            let old: [String: Any] = [
                "appTheme": "sun", "appLanguage": ["vi"], "fitViewAfterPasting": 0,
                "clearCanvasOnCloseOrQuit": "YES", "SUEnableAutomaticChecks": 1,
                "NSWindow Frame NathPaint.Editor": "broken",
                "SUFeedURL": "invalid", "SUPublicEDKey": "invalid", "unrelated": Data([1])
            ]
            defaults.setPersistentDomain(old, forName: source)
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            let copied = try XCTUnwrap(defaults.persistentDomain(forName: destination))
            XCTAssertTrue(Set(copied.keys).isDisjoint(with: old.keys))
        }
    }

    func testFreshInstallRetainsFirstLaunchDefaults() throws {
        try withDomains { defaults, source, destination in
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            let fresh = try XCTUnwrap(defaults.persistentDomain(forName: destination))
            XCTAssertNil(fresh["didChooseCanvasCloseBehavior"])
            XCTAssertNil(fresh["SUEnableAutomaticChecks"])
            XCTAssertNil(fresh["appLanguage"])
            XCTAssertNil(defaults.persistentDomain(forName: source))
            LegacyPreferences.migrate(defaults: defaults, from: source, to: destination)
            XCTAssertEqual(defaults.persistentDomain(forName: destination) as NSDictionary?, fresh as NSDictionary)
        }
    }
}
