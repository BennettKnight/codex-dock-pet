import SwiftUI

struct AboutSettingsView: View {
    @ObservedObject var model: AppModel
    let runOnboarding: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionHeader(
                title: "Privacy & about",
                symbol: "lock.shield.fill"
            )

            GlassCard {
                HStack(spacing: 16) {
                    AppLogoView(size: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Codex Dock Pet")
                            .font(.title3.weight(.semibold))
                        Text("Version \(appVersion)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        runOnboarding()
                    } label: {
                        Label("Run setup again…", systemImage: "sparkles.rectangle.stack")
                    }
                    .buttonStyle(.bordered)
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    privacyRow(symbol: "network.slash", title: "No network access")
                    privacyRow(symbol: "internaldrive", title: "Raw session bytes are processed locally")
                    privacyRow(
                        symbol: "text.badge.xmark",
                        title: "Prompt, response, command, and reasoning fields are not extracted"
                    )
                    privacyRow(
                        symbol: "accessibility",
                        title: "Accessibility queries the Dock hierarchy for this app's item"
                    )
                }
            }

            GlassCard {
                VStack(spacing: 14) {
                    HStack {
                        SettingsControlLabel(
                            symbol: "folder.fill",
                            title: "Pet files"
                        )
                        Spacer()
                        Button("Refresh") { model.refreshPets() }
                        Button("Open folder") { model.openPetsDirectory() }
                    }
                    Divider()
                    HStack {
                        SettingsControlLabel(
                            symbol: "app.badge.checkmark",
                            title: "Installed app"
                        )
                        Spacer()
                        Button("Show in Finder") { model.revealApplication() }
                    }
                }
                .buttonStyle(.bordered)
            }

        }
    }

    private func privacyRow(symbol: String, title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(title)
                .font(.system(size: 13, weight: .medium))
        }
    }

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return short ?? "Development"
    }
}
