import CodexDockPetCore
import SwiftUI

struct PetSettingsView: View {
    @ObservedObject var model: AppModel
    @State private var previewState: CodexDockPetCore.AnimationState = .waving

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionHeader(
                title: "Pet",
                symbol: "pawprint.fill"
            )

            GlassCard {
                VStack(spacing: 16) {
                    HStack(alignment: .center, spacing: 18) {
                        SettingsControlLabel(
                            symbol: "person.crop.square",
                            title: "Pet"
                        )
                        Spacer(minLength: 12)
                        if model.followedPetID == model.selectedPetID {
                            SettingsStatusBadge(
                                title: "Synced with Codex",
                                symbol: "arrow.triangle.2.circlepath",
                                tint: .green
                            )
                        }
                        Picker("Pet", selection: selectedPetBinding) {
                            if model.packages.isEmpty {
                                Text("No valid pets found").tag(String?.none)
                            } else {
                                ForEach(model.packages) { pet in
                                    Text(pet.origin == .codexBuiltIn ? "\(pet.displayName) · built-in" : pet.displayName)
                                        .tag(Optional(pet.id))
                                }
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }

                    Divider()

                    HStack(alignment: .center, spacing: 18) {
                        SettingsControlLabel(
                            symbol: "arrow.up.left.and.arrow.down.right",
                            title: "Dock tile size"
                        )
                        Spacer(minLength: 12)
                        HStack(spacing: 9) {
                            Image(systemName: "pawprint.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Slider(value: scaleBinding, in: 0.55...1, step: 0.05)
                                .frame(width: 140)
                            Image(systemName: "pawprint.fill")
                                .font(.body)
                                .foregroundStyle(.secondary)
                            Text("\(Int((model.petScale * 100).rounded()))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
            }

            GlassCard {
                HStack(spacing: 18) {
                    SettingsControlLabel(
                        symbol: "play.rectangle.fill",
                        title: "Animation preview"
                    )
                    Spacer(minLength: 12)
                    Picker("Animation", selection: $previewState) {
                        ForEach(CodexDockPetCore.AnimationState.allCases) { state in
                            Label(state.displayName, systemImage: state.settingsSymbol)
                                .tag(state)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 145)
                    Button {
                        model.preview(previewState)
                    } label: {
                        Label("Preview", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            HStack {
                Button {
                    model.refreshPets()
                } label: {
                    Label("Refresh pets", systemImage: "arrow.clockwise")
                }
                Button {
                    model.openPetsDirectory()
                } label: {
                    Label("Open pet folder", systemImage: "folder")
                }
                Spacer()
            }
            .buttonStyle(.bordered)
        }
    }

    private var selectedPetBinding: Binding<String?> {
        Binding(
            get: { model.selectedPetID },
            set: { if let id = $0 { model.selectPet(id: id) } }
        )
    }

    private var scaleBinding: Binding<Double> {
        Binding(get: { model.petScale }, set: model.setScale)
    }
}
