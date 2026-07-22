import CodexDockPetCore
import SwiftUI

struct ActivitySettingsView: View {
    @ObservedObject var model: AppModel
    let showDockFeatures: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionHeader(
                title: "Codex activity",
                symbol: "waveform.path.ecg"
            )

            GlassCard {
                VStack(spacing: 16) {
                    HStack(alignment: .center, spacing: 18) {
                        SettingsControlLabel(
                            symbol: "bolt.horizontal.circle.fill",
                            title: "Mirror Codex activity",
                            detail:
                                "Processes raw session bytes locally and extracts lifecycle fields only. Prompt and response fields are not stored or logged."
                        )
                        Spacer(minLength: 12)
                        Toggle("Mirror Codex activity", isOn: liveSyncBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider()

                    HStack(spacing: 12) {
                        SettingsControlLabel(
                            symbol: model.activityState.settingsSymbol,
                            title: "Current state"
                        )
                        Spacer()
                        SettingsStatusBadge(
                            title: model.activityState.displayName,
                            symbol: model.activityState.settingsSymbol,
                            tint: stateTint
                        )
                    }
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        SettingsControlLabel(
                            symbol: "bell.and.waves.left.and.right.fill",
                            title: "Dock notifications",
                            detail: "Hidden while Codex is in front."
                        )
                        Spacer()
                        dockFeatureBadge
                    }

                    if model.dockNotificationsActive {
                        Divider()
                        HStack(spacing: 8) {
                            alertButton("Working", symbol: "sparkles", state: .running, tint: .blue)
                            alertButton("Needs input", symbol: "person.crop.circle.badge.questionmark", state: .waiting, tint: .orange)
                            alertButton("Complete", symbol: "checkmark.circle.fill", state: .waving, tint: .green)
                            alertButton("Failed", symbol: "exclamationmark.triangle.fill", state: .failed, tint: .red)
                        }
                    } else {
                        Divider()
                        HStack(spacing: 10) {
                            Image(systemName: "lock.fill")
                                .foregroundStyle(.secondary)
                            Text(alertSetupExplanation)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Open Dock settings", action: showDockFeatures)
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }

        }
    }

    private var liveSyncBinding: Binding<Bool> {
        Binding(get: { model.liveSyncEnabled }, set: model.setLiveSyncEnabled)
    }

    @ViewBuilder
    private var dockFeatureBadge: some View {
        if model.dockNotificationsActive {
            SettingsStatusBadge(title: "Ready", symbol: "checkmark.circle.fill", tint: .green)
        } else if !model.liveSyncEnabled {
            SettingsStatusBadge(title: "Activity off", symbol: "waveform.slash", tint: .gray)
        } else if model.enhancedDockStatus == .locating {
            SettingsStatusBadge(title: "Finding Dock", symbol: "arrow.clockwise", tint: .orange)
        } else if model.enhancedDockStatus == .needsPermission {
            SettingsStatusBadge(title: "Needs access", symbol: "lock.fill", tint: .orange)
        } else {
            SettingsStatusBadge(title: "Off", symbol: "bell.slash.fill", tint: .gray)
        }
    }

    private var alertSetupExplanation: String {
        if !model.liveSyncEnabled {
            return "Turn on Codex activity first."
        }
        if model.enhancedDockStatus == .needsPermission {
            return "Grant Accessibility access first."
        }
        if model.enhancedDockStatus == .locating {
            return "Keep Codex Dock Pet in the Dock."
        }
        if model.enhancedDockStatus == .off {
            return "Turn on enhanced Dock first."
        }
        if !model.dockNotificationsEnabled {
            return "Dock notifications are off."
        }
        return "Dock notifications are unavailable."
    }

    private func alertButton(
        _ title: String,
        symbol: String,
        state: CodexDockPetCore.AnimationState,
        tint: Color
    ) -> some View {
        Button {
            model.preview(state)
        } label: {
            Label(title, systemImage: symbol)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }

    private var stateTint: Color {
        switch model.activityState {
        case .failed: .red
        case .waiting: .orange
        case .waving: .green
        case .idle: .secondary
        default: .blue
        }
    }
}
