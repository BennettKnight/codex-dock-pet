import AppKit
import SwiftUI

@main
struct CodexDockPetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Codex Dock Pet", systemImage: "pawprint.fill") {
            MenuBarView(model: appDelegate.model) {
                appDelegate.showSettings()
            }
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { appDelegate.showSettings() }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var settingsWindowController: SettingsWindowController?
    private var onboardingWindowController: OnboardingWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        model.start(dockTile: NSApp.dockTile)

        let arguments = ProcessInfo.processInfo.arguments
        if model.shouldShowOnboarding || arguments.contains("--show-onboarding") {
            DispatchQueue.main.async { [weak self] in self?.showOnboarding() }
        } else if arguments.contains("--show-settings") {
            DispatchQueue.main.async { [weak self] in self?.showSettings() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model.openCodex()
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu(title: "Codex Dock Pet")
        let status = NSMenuItem(title: "Status: \(model.activityState.displayName)", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let settings = NSMenuItem(
            title: "Open settings…",
            action: #selector(openSettingsFromMenu(_:)),
            keyEquivalent: ""
        )
        settings.target = self
        menu.addItem(settings)

        let setup = NSMenuItem(
            title: "Run setup again…",
            action: #selector(runSetupFromMenu(_:)),
            keyEquivalent: ""
        )
        setup.target = self
        menu.addItem(setup)

        let refresh = NSMenuItem(
            title: "Refresh pets",
            action: #selector(refreshPetsFromMenu(_:)),
            keyEquivalent: ""
        )
        refresh.target = self
        menu.addItem(refresh)
        return menu
    }

    @objc private func openSettingsFromMenu(_ sender: Any?) {
        showSettings()
    }

    @objc private func refreshPetsFromMenu(_ sender: Any?) {
        model.refreshPets()
    }

    @objc private func runSetupFromMenu(_ sender: Any?) {
        showOnboarding()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(model: model) { [weak self] in
                self?.showOnboarding()
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
    }

    func showOnboarding() {
        if onboardingWindowController == nil {
            onboardingWindowController = OnboardingWindowController(model: model) { [weak self] in
                self?.onboardingWindowController?.close()
                self?.onboardingWindowController = nil
            }
        }
        settingsWindowController?.window?.orderOut(nil)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindowController?.showWindow(nil)
        onboardingWindowController?.window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
private final class SettingsWindowController: NSWindowController {
    init(model: AppModel, runOnboarding: @escaping () -> Void) {
        let hostingController = NSHostingController(
            rootView: SettingsView(model: model, runOnboarding: runOnboarding)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 790, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hostingController
        window.setContentSize(NSSize(width: 790, height: 620))
        window.contentMinSize = NSSize(width: 760, height: 590)
        window.title = "Codex Dock Pet Settings"
        window.isReleasedWhenClosed = false
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = false
        window.titlebarSeparatorStyle = .automatic
        window.backgroundColor = .windowBackgroundColor
        window.isMovableByWindowBackground = false
        window.tabbingMode = .disallowed
        window.center()
        super.init(window: window)
        shouldCascadeWindows = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}

@MainActor
private final class OnboardingWindowController: NSWindowController {
    init(model: AppModel, finish: @escaping () -> Void) {
        let hostingController = NSHostingController(
            rootView: OnboardingView(model: model, finish: finish)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 540),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hostingController
        window.setContentSize(NSSize(width: 700, height: 540))
        window.contentMinSize = NSSize(width: 700, height: 540)
        window.contentMaxSize = NSSize(width: 700, height: 540)
        window.title = "Welcome to Codex Dock Pet"
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = false
        window.titlebarSeparatorStyle = .automatic
        window.backgroundColor = .windowBackgroundColor
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = false
        window.tabbingMode = .disallowed
        window.center()
        super.init(window: window)
        shouldCascadeWindows = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}
