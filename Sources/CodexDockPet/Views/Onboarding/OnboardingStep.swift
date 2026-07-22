import Foundation

enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome
    case pet
    case activity
    case dockFeatures

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .welcome: "Welcome"
        case .pet: "Choose a pet"
        case .activity: "Codex activity"
        case .dockFeatures: "Dock features"
        }
    }

    var next: OnboardingStep? {
        OnboardingStep(rawValue: rawValue + 1)
    }

    var previous: OnboardingStep? {
        OnboardingStep(rawValue: rawValue - 1)
    }
}
