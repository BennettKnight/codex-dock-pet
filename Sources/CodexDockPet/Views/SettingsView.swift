import CodexDockPetCore
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case pet
    case activity
    case dockFeatures
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pet: "Pet"
        case .activity: "Activity"
        case .dockFeatures: "Dock & alerts"
        case .about: "Privacy & about"
        }
    }

    var symbol: String {
        switch self {
        case .pet: "pawprint.fill"
        case .activity: "waveform.path.ecg"
        case .dockFeatures: "dock.rectangle"
        case .about: "lock.shield.fill"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    let runOnboarding: () -> Void
    @State private var selection: SettingsSection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        model: AppModel,
        initialSection: SettingsSection = .pet,
        runOnboarding: @escaping () -> Void = {}
    ) {
        self.model = model
        self.runOnboarding = runOnboarding
        _selection = State(initialValue: initialSection)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detail
        }
        .frame(minWidth: 760, minHeight: 590)
        .background(Color(nsColor: .windowBackgroundColor))
        .fontDesign(.default)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                AppLogoView(size: 38)
                Text("Codex Dock Pet")
                    .font(.headline)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)

            VStack(spacing: 4) {
                ForEach(SettingsSection.allCases) { section in
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                            selection = section
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: section.symbol)
                                .font(.system(size: 13, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .frame(width: 18)
                            Text(section.title)
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                        }
                        .foregroundStyle(selection == section ? Color.accentColor : .primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background {
                            if selection == section {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(.tint.opacity(0.12))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == section ? .isSelected : [])
                }
            }
            .padding(.horizontal, 8)

            Spacer()

            HStack(spacing: 8) {
                Circle()
                    .fill(model.activityState == .idle ? Color.secondary : Color.green)
                    .frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.activityState.displayName)
                        .font(.caption.weight(.medium))
                    Text(model.selectedPet?.displayName ?? "Default paw")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(11)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .padding(10)
        }
        .frame(width: 190)
        .background(.ultraThinMaterial)
    }

    private var detail: some View {
        ScrollView {
            Group {
                switch selection {
                case .pet:
                    PetSettingsView(model: model)
                case .activity:
                    ActivitySettingsView(model: model) {
                        selection = .dockFeatures
                    }
                case .dockFeatures:
                    DockFeaturesSettingsView(model: model)
                case .about:
                    AboutSettingsView(model: model, runOnboarding: runOnboarding)
                }
            }
            .id(selection)
            .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: selection)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
