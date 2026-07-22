import AppKit
import CodexDockPetCore
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var model: AppModel
    let openSettings: () -> Void

    var body: some View {
        Label(model.activityState.displayName, systemImage: statusSymbol)

        Menu("Choose pet") {
            ForEach(model.packages) { pet in
                Button {
                    model.selectPet(id: pet.id)
                } label: {
                    if pet.id == model.selectedPetID {
                        Label(pet.displayName, systemImage: "checkmark")
                    } else {
                        Text(pet.displayName)
                    }
                }
            }
        }

        Toggle(
            "Mirror Codex activity",
            isOn: Binding(
                get: { model.liveSyncEnabled },
                set: model.setLiveSyncEnabled
            ))

        Toggle(
            "Dock hover & alerts",
            isOn: Binding(
                get: { model.enhancedDockFeaturesEnabled },
                set: model.setEnhancedDockFeaturesEnabled
            ))

        if model.enhancedDockStatus == .connected {
            Toggle(
                "Dock notifications",
                isOn: Binding(
                    get: { model.dockNotificationsEnabled },
                    set: model.setDockNotificationsEnabled
                )
            )
            .disabled(!model.liveSyncEnabled)
        }

        if model.enhancedDockStatus == .needsPermission {
            Button {
                openSettings()
            } label: {
                Label("Accessibility permission needed…", systemImage: "lock.fill")
            }
        } else if model.enhancedDockStatus == .locating {
            Label("Finding Dock item…", systemImage: "arrow.clockwise")
        }

        Divider()

        Button(action: openSettings) {
            Label("Open settings…", systemImage: "gearshape")
        }
        .keyboardShortcut(",", modifiers: .command)

        Button("Quit Codex Dock Pet") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }

    private var statusSymbol: String {
        switch model.activityState {
        case .idle: "moon.zzz"
        case .waiting: "person.crop.circle.badge.questionmark"
        case .failed: "exclamationmark.triangle"
        case .waving: "checkmark.circle"
        default: "sparkles"
        }
    }
}
