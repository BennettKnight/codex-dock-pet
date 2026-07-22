import SwiftUI

struct DockFeaturesSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionHeader(
                title: "Dock features",
                symbol: "dock.rectangle"
            )

            GlassCard {
                VStack(alignment: .leading, spacing: 16) {
                    DockHoverPreview(petImage: model.currentPetFrame)
                    Divider()
                    featureControls
                }
            }
        }
    }

    @ViewBuilder
    private var featureControls: some View {
        switch model.enhancedDockStatus {
        case .locating:
            locatingState
        case .connected, .off:
            featureToggles
        case .needsPermission:
            permissionSetup
        }
    }

    private var featureToggles: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SettingsControlLabel(
                    symbol: "wand.and.stars",
                    title: "Enhanced Dock",
                    detail: "Grow the pet on hover and keep alerts above it."
                )
                Spacer()
                Toggle("Enhanced Dock", isOn: enhancedFeaturesBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            if model.enhancedDockStatus == .connected {
                Divider()
                HStack(spacing: 12) {
                    SettingsControlLabel(
                        symbol: "bell.fill",
                        title: "Dock notifications",
                        detail: model.liveSyncEnabled
                            ? "Show Codex updates above the pet."
                            : "Turn on Codex activity to receive updates."
                    )
                    Spacer()
                    Toggle("Dock notifications", isOn: dockNotificationsBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(!model.liveSyncEnabled)
                }
            }
        }
    }

    private var permissionSetup: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                SettingsControlLabel(
                    symbol: "accessibility",
                    title: "Accessibility permission",
                    detail: "Enhanced Dock queries the Dock hierarchy for this app's item. It does not inspect or control Codex."
                )
                Spacer(minLength: 12)
                SettingsStatusBadge(title: "Permission needed", symbol: "lock.fill", tint: .orange)
            }

            HStack(spacing: 8) {
                Button {
                    model.requestEnhancedHoverAccess()
                } label: {
                    Label("Request access", systemImage: "accessibility")
                }
                .buttonStyle(.borderedProminent)

                Button {
                    model.openAccessibilitySettings()
                } label: {
                    Label("Open System Settings", systemImage: "gear")
                }
                .buttonStyle(.bordered)

                Button("Turn off") {
                    model.setEnhancedDockFeaturesEnabled(false)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var locatingState: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SettingsControlLabel(
                    symbol: "dock.rectangle",
                    title: "Finding your pet",
                    detail: "Keep Codex Dock Pet in the Dock."
                )
                Spacer()
                SettingsStatusBadge(title: "Finding Dock", symbol: "arrow.clockwise", tint: .orange)
            }

            HStack(spacing: 8) {
                Button {
                    model.revealApplication()
                } label: {
                    Label("Show app", systemImage: "finder")
                }
                .buttonStyle(.borderedProminent)

                Button("Check again") {
                    model.refreshEnhancedDockStatus()
                }
                .buttonStyle(.bordered)

                Button("Turn off") {
                    model.setEnhancedDockFeaturesEnabled(false)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var enhancedFeaturesBinding: Binding<Bool> {
        Binding(
            get: { model.enhancedDockFeaturesEnabled },
            set: model.setEnhancedDockFeaturesEnabled
        )
    }

    private var dockNotificationsBinding: Binding<Bool> {
        Binding(
            get: { model.dockNotificationsEnabled },
            set: model.setDockNotificationsEnabled
        )
    }
}
