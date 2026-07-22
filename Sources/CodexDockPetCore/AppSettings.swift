import Foundation

public final class AppSettings {
    public enum Key {
        public static let selectedPetID = "selectedPetID"
        public static let petScale = "petScale"
        public static let liveSyncEnabled = "liveSyncEnabled"
        public static let enhancedDockFeaturesEnabled = "enhancedDockFeaturesEnabled"
        public static let dockNotificationsEnabled = "dockNotificationsEnabled"
        public static let completedFirstLaunch = "completedFirstLaunch"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        // Preserve enhanced Dock behavior for existing installs, while making
        // new users explicitly opt in during onboarding. Persist the migrated
        // value so later launches do not reinterpret the first-launch flag.
        if defaults.object(forKey: Key.enhancedDockFeaturesEnabled) == nil {
            defaults.set(
                defaults.bool(forKey: Key.completedFirstLaunch),
                forKey: Key.enhancedDockFeaturesEnabled
            )
        }

        defaults.register(defaults: [
            Key.petScale: 0.85,
            Key.liveSyncEnabled: false,
            Key.dockNotificationsEnabled: true,
            Key.completedFirstLaunch: false,
        ])
    }

    public var selectedPetID: String? {
        get { defaults.string(forKey: Key.selectedPetID) }
        set { defaults.set(newValue, forKey: Key.selectedPetID) }
    }

    public var petScale: Double {
        get { min(max(defaults.double(forKey: Key.petScale), 0.55), 1.0) }
        set { defaults.set(min(max(newValue, 0.55), 1.0), forKey: Key.petScale) }
    }

    public var liveSyncEnabled: Bool {
        get { defaults.bool(forKey: Key.liveSyncEnabled) }
        set { defaults.set(newValue, forKey: Key.liveSyncEnabled) }
    }

    public var enhancedDockFeaturesEnabled: Bool {
        get { defaults.bool(forKey: Key.enhancedDockFeaturesEnabled) }
        set { defaults.set(newValue, forKey: Key.enhancedDockFeaturesEnabled) }
    }

    public var dockNotificationsEnabled: Bool {
        get { defaults.bool(forKey: Key.dockNotificationsEnabled) }
        set { defaults.set(newValue, forKey: Key.dockNotificationsEnabled) }
    }

    public var completedFirstLaunch: Bool {
        get { defaults.bool(forKey: Key.completedFirstLaunch) }
        set { defaults.set(newValue, forKey: Key.completedFirstLaunch) }
    }
}
