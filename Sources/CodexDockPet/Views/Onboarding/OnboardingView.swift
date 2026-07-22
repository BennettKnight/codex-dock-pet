import CodexDockPetCore
import SwiftUI

struct OnboardingView: View {
    @ObservedObject var model: AppModel
    let finish: () -> Void

    @State private var step: OnboardingStep = .welcome
    @State private var movingForward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            progressHeader
            Divider()

            ZStack {
                stepContent
                    .id(step)
                    .transition(stepTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            Divider()
            footer
        }
        .frame(width: 700, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .fontDesign(.default)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: step)
    }

    private var progressHeader: some View {
        HStack(spacing: 14) {
            HStack(spacing: 9) {
                AppLogoView(size: 34)
                Text("Codex Dock Pet")
                    .font(.headline)
            }

            Spacer()

            HStack(spacing: 7) {
                ForEach(OnboardingStep.allCases) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? Color.accentColor : Color.secondary.opacity(0.2))
                        .frame(width: item == step ? 26 : 8, height: 7)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: step)
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(item == step ? .isSelected : [])
                }
            }

            Text("\(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 22)
        .frame(height: 62)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .welcome:
            welcomeStep
        case .pet:
            petStep
        case .activity:
            activityStep
        case .dockFeatures:
            dockFeaturesStep
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 18) {
            AppLogoView(size: 124)
                .shadow(color: .blue.opacity(0.18), radius: 22, y: 8)

            VStack(spacing: 7) {
                Text("Your Codex pet, in the Dock")
                    .font(.system(size: 28, weight: .bold))
            }

            HStack(spacing: 10) {
                welcomeFeature("Matches Codex", symbol: "arrow.triangle.2.circlepath")
                welcomeFeature("Shows task status", symbol: "waveform.path.ecg")
                welcomeFeature("Runs locally", symbol: "lock.shield.fill")
            }
        }
        .padding(34)
    }

    private var petStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            onboardingTitle(
                "Choose your pet",
                subtitle: "Changes in Codex sync automatically.",
                symbol: "pawprint.fill"
            )

            GlassCard {
                HStack(spacing: 20) {
                    OnboardingPetPreview(
                        petImage: model.currentPetFrame,
                        scale: model.petScale
                    )
                    VStack(alignment: .leading, spacing: 15) {
                        HStack {
                            Text("Pet")
                                .font(.headline)
                            Spacer()
                            Picker("Pet", selection: selectedPetBinding) {
                                if model.packages.isEmpty {
                                    Text("Default paw").tag(String?.none)
                                } else {
                                    ForEach(model.packages) { pet in
                                        Text(pet.displayName).tag(Optional(pet.id))
                                    }
                                }
                            }
                            .labelsHidden()
                            .frame(width: 210)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Dock tile size")
                                    .font(.headline)
                                Spacer()
                                Text("\(Int((model.petScale * 100).rounded()))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 10) {
                                Image(systemName: "pawprint.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Slider(value: scaleBinding, in: 0.55...1, step: 0.05)
                                Image(systemName: "pawprint.fill")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Spacer()
                Button {
                    model.preview(.waving)
                } label: {
                    Label("Wave hello", systemImage: "hand.wave.fill")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(30)
    }

    private var activityStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            onboardingTitle(
                "Show task status",
                symbol: "waveform.path.ecg"
            )

            GlassCard {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 16) {
                        SettingsControlLabel(
                            symbol: "bolt.horizontal.circle.fill",
                            title: "Mirror Codex activity",
                            detail:
                                "Processes raw session bytes on this Mac and extracts lifecycle fields only. Prompt and response fields are not stored or logged."
                        )
                        Spacer(minLength: 12)
                        Toggle("Mirror Codex activity", isOn: liveSyncBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider()

                    HStack(spacing: 8) {
                        activityType("Working", symbol: "sparkles", tint: .blue)
                        activityType(
                            "Needs input",
                            symbol: "person.crop.circle.badge.questionmark",
                            tint: .orange
                        )
                        activityType("Complete", symbol: "checkmark.circle.fill", tint: .green)
                        activityType("Failed", symbol: "exclamationmark.triangle.fill", tint: .red)
                    }
                }
            }
        }
        .padding(30)
    }

    @ViewBuilder
    private var dockFeatureControls: some View {
        switch model.enhancedDockStatus {
        case .locating:
            locatingDockSetup
        case .connected, .off:
            availableDockControls
        case .needsPermission:
            accessibilitySetup
        }
    }

    private var availableDockControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SettingsControlLabel(
                    symbol: "wand.and.stars",
                    title: "Enhanced Dock",
                    detail: "Grow the pet on hover and keep notifications above it."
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

    private var accessibilitySetup: some View {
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

    private var locatingDockSetup: some View {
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

    private var dockFeaturesStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            onboardingTitle(
                "Set up Dock features",
                subtitle: "Preview the hover effect, then choose whether to enable it.",
                symbol: "dock.rectangle"
            )

            GlassCard {
                VStack(alignment: .leading, spacing: 16) {
                    DockHoverPreview(petImage: model.currentPetFrame)

                    Divider()

                    dockFeatureControls
                }
            }
        }
        .padding(30)
        .onAppear {
            model.refreshEnhancedDockStatus()
        }
    }

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Back") { move(to: step.previous, forward: false) }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
            }

            Spacer()

            Button {
                if step == .dockFeatures {
                    finishOnboarding()
                } else if let next = step.next {
                    move(to: next, forward: true)
                }
            } label: {
                Label(
                    step == .dockFeatures ? finishActionTitle : "Continue",
                    systemImage: step == .dockFeatures ? "checkmark.circle.fill" : "arrow.right"
                )
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 22)
        .frame(height: 64)
        .background(.ultraThinMaterial)
    }

    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private func move(to destination: OnboardingStep?, forward: Bool) {
        guard let destination else { return }
        movingForward = forward
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
            step = destination
        }
    }

    private func finishOnboarding() {
        guard step == .dockFeatures else { return }

        if model.enhancedDockStatus != .connected {
            model.setDockNotificationsEnabled(false)
            model.setEnhancedDockFeaturesEnabled(false)
        }

        model.completeOnboarding()
        finish()
    }

    private var finishActionTitle: String {
        model.enhancedDockStatus == .connected
            ? "Finish setup"
            : "Finish without enhanced Dock"
    }

    private func welcomeFeature(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.primary.opacity(0.055), in: Capsule())
    }

    private func activityType(_ title: String, symbol: String, tint: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func onboardingTitle(_ title: String, subtitle: String? = nil, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 34, height: 34)
                .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title2.weight(.semibold))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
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

    private var liveSyncBinding: Binding<Bool> {
        Binding(get: { model.liveSyncEnabled }, set: model.setLiveSyncEnabled)
    }

    private var enhancedFeaturesBinding: Binding<Bool> {
        Binding(
            get: { model.enhancedDockFeaturesEnabled },
            set: { enabled in
                model.setEnhancedDockFeaturesEnabled(enabled)
                if !enabled {
                    model.setDockNotificationsEnabled(false)
                }
            }
        )
    }

    private var dockNotificationsBinding: Binding<Bool> {
        Binding(
            get: { model.dockNotificationsEnabled },
            set: { enabled in
                guard model.enhancedDockStatus == .connected else { return }
                model.setDockNotificationsEnabled(enabled)
            }
        )
    }
}
