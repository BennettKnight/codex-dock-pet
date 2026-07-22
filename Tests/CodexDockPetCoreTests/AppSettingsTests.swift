import XCTest

@testable import CodexDockPetCore

final class AppSettingsTests: XCTestCase {
    func testDefaultsAndPersistence() throws {
        let suite = "CodexDockPetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.petScale, 0.85, accuracy: 0.001)
        XCTAssertFalse(settings.liveSyncEnabled)
        XCTAssertFalse(settings.enhancedDockFeaturesEnabled)
        XCTAssertTrue(settings.dockNotificationsEnabled)
        XCTAssertFalse(settings.completedFirstLaunch)

        settings.selectedPetID = "based-chef"
        settings.petScale = 0.7
        settings.liveSyncEnabled = false
        settings.enhancedDockFeaturesEnabled = true
        settings.dockNotificationsEnabled = false
        settings.completedFirstLaunch = true

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.selectedPetID, "based-chef")
        XCTAssertEqual(reloaded.petScale, 0.7, accuracy: 0.001)
        XCTAssertFalse(reloaded.liveSyncEnabled)
        XCTAssertTrue(reloaded.enhancedDockFeaturesEnabled)
        XCTAssertFalse(reloaded.dockNotificationsEnabled)
        XCTAssertTrue(reloaded.completedFirstLaunch)
    }

    func testExistingInstallMigratesEnhancedDockFeaturesToEnabled() throws {
        let suite = "CodexDockPetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AppSettings.Key.completedFirstLaunch)

        let settings = AppSettings(defaults: defaults)

        XCTAssertTrue(settings.enhancedDockFeaturesEnabled)
        XCTAssertEqual(
            defaults.object(forKey: AppSettings.Key.enhancedDockFeaturesEnabled) as? Bool,
            true
        )
    }

    func testExistingExplicitEnhancedDockPreferenceIsPreserved() throws {
        let suite = "CodexDockPetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AppSettings.Key.completedFirstLaunch)
        defaults.set(false, forKey: AppSettings.Key.enhancedDockFeaturesEnabled)

        let settings = AppSettings(defaults: defaults)

        XCTAssertFalse(settings.enhancedDockFeaturesEnabled)
    }

    func testExplicitLiveSyncOptInIsPreserved() throws {
        let suite = "CodexDockPetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AppSettings.Key.completedFirstLaunch)
        defaults.set(true, forKey: AppSettings.Key.liveSyncEnabled)

        let settings = AppSettings(defaults: defaults)

        XCTAssertTrue(settings.liveSyncEnabled)
    }

    func testScaleIsClamped() throws {
        let suite = "CodexDockPetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)

        settings.petScale = 2
        XCTAssertEqual(settings.petScale, 1)
        settings.petScale = 0
        XCTAssertEqual(settings.petScale, 0.55)
    }
}
