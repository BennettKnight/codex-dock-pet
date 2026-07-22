import AppKit
import CodexDockPetCore
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var packages: [PetPackage] = []
    @Published private(set) var selectedPetID: String?
    @Published private(set) var petScale: Double
    @Published private(set) var liveSyncEnabled: Bool
    @Published private(set) var enhancedDockFeaturesEnabled: Bool
    @Published private(set) var dockNotificationsEnabled: Bool
    @Published private(set) var activityState: AnimationState = .idle
    @Published private(set) var followedPetID: String?
    @Published private(set) var enhancedHoverAvailable = false
    @Published private(set) var enhancedHoverAuthorized = false
    @Published private(set) var currentPetFrame: NSImage?

    let codexHomeURL: URL
    private let loader: PetPackageLoader
    private let settings: AppSettings
    private var renderer: DockPetRenderer?
    private var watcher: CodexSessionWatcher?
    private var previewResetWorkItem: DispatchWorkItem?
    private var selectionTimer: Timer?
    private var isPreviewing = false
    private var overlayController: DockOverlayController?
    private var lastNotifiedState: AnimationState = .idle

    init(
        codexHomeURL: URL = PetPackageLoader.defaultCodexHomeURL(),
        settings: AppSettings = AppSettings()
    ) {
        self.codexHomeURL = codexHomeURL
        loader = PetPackageLoader(codexHomeURL: codexHomeURL)
        self.settings = settings
        selectedPetID = settings.selectedPetID
        petScale = settings.petScale
        liveSyncEnabled = settings.liveSyncEnabled
        enhancedDockFeaturesEnabled = settings.enhancedDockFeaturesEnabled
        dockNotificationsEnabled = settings.dockNotificationsEnabled
    }

    var petsDirectoryURL: URL { loader.petsDirectoryURL }

    var selectedPet: PetPackage? {
        packages.first { $0.id == selectedPetID }
    }

    var shouldShowOnboarding: Bool {
        !settings.completedFirstLaunch
    }

    var enhancedDockStatus: EnhancedDockStatus {
        guard enhancedDockFeaturesEnabled else { return .off }
        guard enhancedHoverAuthorized else { return .needsPermission }
        return enhancedHoverAvailable ? .connected : .locating
    }

    var dockNotificationsActive: Bool {
        liveSyncEnabled && dockNotificationsEnabled && enhancedDockStatus == .connected
    }

    func start(dockTile: NSDockTile) {
        let renderer = DockPetRenderer(dockTile: dockTile)
        let overlayController = DockOverlayController(appName: "Codex Dock Pet")
        renderer.frameImageHandler = { [weak self, weak overlayController] image in
            self?.currentPetFrame = image
            overlayController?.updatePetImage(image)
        }
        overlayController.hoverVisibilityHandler = { [weak renderer] visible in
            renderer?.isSuppressed = visible
        }
        overlayController.accessibilityStatusHandler = { [weak self] authorized, dockLocated in
            guard let self else { return }
            self.enhancedHoverAuthorized = authorized
            self.enhancedHoverAvailable = self.enhancedDockFeaturesEnabled && authorized && dockLocated
        }
        renderer.petScale = petScale
        overlayController.updateDockPetScale(petScale)
        overlayController.setEnhancedFeaturesEnabled(enhancedDockFeaturesEnabled)
        overlayController.setNotificationsEnabled(dockNotificationsEnabled && liveSyncEnabled)
        dockTile.contentView = renderer
        self.renderer = renderer
        self.overlayController = overlayController
        overlayController.start()
        refreshPets()
        if liveSyncEnabled {
            configureWatcher()
        }
        configurePetSelectionSync()
    }

    func stop() {
        watcher?.stop()
        watcher = nil
        previewResetWorkItem?.cancel()
        selectionTimer?.invalidate()
        selectionTimer = nil
        overlayController?.stop()
        overlayController = nil
    }

    func refreshPets() {
        let customPackages = loader.loadPackages()
        let builtInPackages = loader.loadBundledPackages(resourceDirectories: codexResourceDirectories())
        let archivedPackages = loader.loadAsarBundledPackages(archiveURLs: codexArchiveURLs())
        var seenIDs = Set<String>()
        packages = (customPackages + builtInPackages + archivedPackages)
            .filter { seenIDs.insert($0.id).inserted }

        let availableIDs = Set(packages.map(\.id))
        if let selectedPetID, availableIDs.contains(selectedPetID) {
            // Keep the user's current selection.
        } else if availableIDs.contains("based-chef") {
            selectedPetID = "based-chef"
        } else {
            selectedPetID = packages.first?.id
        }

        settings.selectedPetID = selectedPetID
        renderer?.setPet(packages.first { $0.id == selectedPetID })
    }

    private func configurePetSelectionSync() {
        syncPetSelectionFromCodex()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.syncPetSelectionFromCodex() }
        }
        RunLoop.main.add(timer, forMode: .common)
        selectionTimer = timer
    }

    private func syncPetSelectionFromCodex() {
        let globalStateURL = codexHomeURL.appendingPathComponent(".codex-global-state.json")
        let configURL = codexHomeURL.appendingPathComponent("config.toml")
        let desktopID = (try? Data(contentsOf: globalStateURL))
            .flatMap(CodexPetSelection.desktopAvatarID)
        let tuiID = (try? String(contentsOf: configURL, encoding: .utf8))
            .flatMap(CodexPetSelection.tuiPetID)
        guard let id = desktopID ?? tuiID, id != followedPetID else { return }

        followedPetID = id
        if !packages.contains(where: { $0.id == id }) { refreshPets() }
        guard packages.contains(where: { $0.id == id }) else { return }
        selectedPetID = id
        settings.selectedPetID = id
        renderer?.setPet(packages.first { $0.id == id })
    }

    private func codexResourceDirectories() -> [URL] {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else {
            return []
        }
        let resources = appURL.appendingPathComponent("Contents/Resources", isDirectory: true)
        return [
            resources.appendingPathComponent("app.asar.unpacked", isDirectory: true),
            resources.appendingPathComponent("webview", isDirectory: true),
            resources,
        ]
    }

    private func codexArchiveURLs() -> [URL] {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else {
            return []
        }
        return [appURL.appendingPathComponent("Contents/Resources/app.asar", isDirectory: false)]
    }

    func selectPet(id: String) {
        guard packages.contains(where: { $0.id == id }) else { return }
        selectedPetID = id
        settings.selectedPetID = id
        renderer?.setPet(packages.first { $0.id == id })
    }

    func setScale(_ scale: Double) {
        let value = min(max(scale, 0.55), 1.0)
        petScale = value
        settings.petScale = value
        renderer?.petScale = value
        overlayController?.updateDockPetScale(value)
    }

    func setLiveSyncEnabled(_ enabled: Bool) {
        liveSyncEnabled = enabled
        settings.liveSyncEnabled = enabled
        if enabled {
            configureWatcher()
            overlayController?.setNotificationsEnabled(dockNotificationsEnabled)
            renderer?.setState(activityState)
        } else {
            watcher?.stop()
            watcher = nil
            activityState = .idle
            lastNotifiedState = .idle
            renderer?.setState(.idle)
            overlayController?.setNotificationsEnabled(false)
        }
    }

    func setEnhancedDockFeaturesEnabled(_ enabled: Bool) {
        enhancedDockFeaturesEnabled = enabled
        settings.enhancedDockFeaturesEnabled = enabled
        if !enabled {
            enhancedHoverAvailable = false
        }
        overlayController?.setEnhancedFeaturesEnabled(enabled)
    }

    func setDockNotificationsEnabled(_ enabled: Bool) {
        dockNotificationsEnabled = enabled
        settings.dockNotificationsEnabled = enabled
        overlayController?.setNotificationsEnabled(enabled && liveSyncEnabled)
    }

    func requestEnhancedHoverAccess() {
        overlayController?.requestAccessibilityAccess()
    }

    func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    func refreshEnhancedDockStatus() {
        overlayController?.refreshAccessibilityStatus()
    }

    func revealApplication() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func openCodex() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else {
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    func preview(_ state: AnimationState) {
        previewResetWorkItem?.cancel()
        isPreviewing = true
        renderer?.setState(state)
        overlayController?.showCodexStatus(state)

        let reset = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.isPreviewing = false
            self.previewResetWorkItem = nil
            self.renderer?.setState(self.liveSyncEnabled ? self.activityState : .idle)
        }
        previewResetWorkItem = reset
        let previewDuration = max(AnimationTimeline.loopDuration(for: state), 1.2)
        DispatchQueue.main.asyncAfter(deadline: .now() + previewDuration, execute: reset)
    }

    func openPetsDirectory() {
        let target = FileManager.default.fileExists(atPath: petsDirectoryURL.path)
            ? petsDirectoryURL
            : codexHomeURL
        NSWorkspace.shared.open(target)
    }

    func completeOnboarding() {
        settings.completedFirstLaunch = true
    }

    private func configureWatcher() {
        guard watcher == nil, liveSyncEnabled else { return }
        let watcher = CodexSessionWatcher(codexHomeURL: codexHomeURL) { [weak self] state in
            guard let self, self.liveSyncEnabled else { return }
            self.activityState = state
            if self.lastNotifiedState != state {
                self.overlayController?.showCodexStatus(state)
                self.lastNotifiedState = state
            }
            if self.liveSyncEnabled, !self.isPreviewing {
                self.renderer?.setState(state)
            }
        }
        self.watcher = watcher
        watcher.start()
    }
}

enum EnhancedDockStatus: Equatable {
    case off
    case needsPermission
    case locating
    case connected
}
