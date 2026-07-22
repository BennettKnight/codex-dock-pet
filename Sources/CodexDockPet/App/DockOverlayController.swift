import AppKit
import ApplicationServices
import CodexDockPetCore
import OSLog
import SwiftUI

@MainActor
final class DockOverlayController {
    var accessibilityStatusHandler: ((Bool, Bool) -> Void)?
    var hoverVisibilityHandler: ((Bool) -> Void)?

    private let appName: String
    private let presentation = DockOverlayPresentation()
    private let hoverPanel: NSPanel
    private let notificationPanel: NSPanel
    private var pollTimer: Timer?
    private var applicationActivationObserver: NSObjectProtocol?
    private var isStarted = false
    private var enhancedFeaturesEnabled = false
    private var notificationsEnabled = false
    private var notificationWorkItem: DispatchWorkItem?
    private var notificationHideWorkItem: DispatchWorkItem?
    private var hoverExitWorkItem: DispatchWorkItem?
    private var lastDockItemFrame: NSRect?
    private var isHoverPresented = false
    private var isNotificationPresented = false
    private var dockPetScale: CGFloat = 0.85
    private let hoverMultiplier: CGFloat = 1.45
    private let logger = Logger(subsystem: "com.bennettknight.CodexDockPet", category: "dock-hover")
    private var lastLoggedStatus: String?

    init(appName: String) {
        self.appName = appName
        hoverPanel = Self.makePanel(size: NSSize(width: 240, height: 240), acceptsMouse: true)
        notificationPanel = Self.makePanel(size: NSSize(width: 360, height: 82), acceptsMouse: true)

        let openCodex = Self.openCodex
        hoverPanel.contentView = Self.hostingView(
            DockHoverPetView(presentation: presentation, openCodex: openCodex)
        )
        notificationPanel.contentView = Self.hostingView(
            DockNotificationView(presentation: presentation, openCodex: openCodex)
        )
    }

    func start() {
        isStarted = true
        poll()
        applicationActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication,
                  application.bundleIdentifier == "com.openai.codex"
            else { return }
            Task { @MainActor in self?.dismissNotification() }
        }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func stop() {
        isStarted = false
        pollTimer?.invalidate()
        pollTimer = nil
        if let applicationActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(applicationActivationObserver)
            self.applicationActivationObserver = nil
        }
        hideEnhancedPresentationsImmediately(forceRestoreRenderer: true)
        lastDockItemFrame = nil
    }

    func updatePetImage(_ image: NSImage?) {
        presentation.petImage = image
    }

    func updateDockPetScale(_ scale: CGFloat) {
        dockPetScale = min(max(scale, 0.55), 1.0)
    }

    func setEnhancedFeaturesEnabled(_ enabled: Bool) {
        enhancedFeaturesEnabled = enabled
        if !enabled {
            lastDockItemFrame = nil
            hideEnhancedPresentationsImmediately(forceRestoreRenderer: true)
        }
        if isStarted {
            poll()
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        notificationsEnabled = enabled
        if !enabled {
            notificationWorkItem?.cancel()
            notificationWorkItem = nil
            notificationHideWorkItem?.cancel()
            notificationHideWorkItem = nil
            presentation.notification = nil
            isNotificationPresented = false
            notificationPanel.orderOut(nil)
        }
    }

    func requestAccessibilityAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        poll()
    }

    func refreshAccessibilityStatus() {
        poll()
    }

    func showCodexStatus(_ state: CodexDockPetCore.AnimationState) {
        guard notificationsEnabled else {
            dismissNotification()
            return
        }
        guard !Self.isCodexFrontmost else {
            dismissNotification()
            return
        }
        guard isStarted, let dockFrame = currentDockItemFrame() else {
            lastDockItemFrame = nil
            hideEnhancedPresentationsImmediately()
            return
        }
        lastDockItemFrame = dockFrame
        guard let notification = Self.notification(for: state) else { return }
        notificationWorkItem?.cancel()
        notificationHideWorkItem?.cancel()
        notificationHideWorkItem = nil

        let wasPresented = isNotificationPresented
        isNotificationPresented = true
        if !wasPresented {
            presentation.notification = nil
        }
        updateNotificationPanel()
        if wasPresented {
            presentation.notification = notification
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isNotificationPresented else { return }
                self.presentation.notification = notification
            }
        }

        let workItem = DispatchWorkItem { [weak self] in
            self?.dismissNotification()
        }
        notificationWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: workItem)
    }

    private func dismissNotification() {
        guard isNotificationPresented else { return }
        presentation.notification = nil
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.isNotificationPresented = false
            self.notificationHideWorkItem = nil
            self.notificationPanel.orderOut(nil)
        }
        notificationHideWorkItem = workItem
        let delay = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func poll() {
        guard isStarted else { return }
        guard let frame = currentDockItemFrame() else {
            lastDockItemFrame = nil
            hideEnhancedPresentationsImmediately()
            return
        }

        lastDockItemFrame = frame
        let hitFrame = isHoverPresented ? hoverHitFrame(for: frame) : frame.insetBy(dx: -8, dy: -8)
        let hovering = hitFrame.contains(NSEvent.mouseLocation)
        if hovering {
            DockItemLocator.dismissHelpTag(matching: appName)
        }
        setHovering(hovering, dockFrame: frame)
        updateNotificationPanel()
    }

    private func currentDockItemFrame() -> NSRect? {
        let trusted = AXIsProcessTrusted()
        let locatedFrame = enhancedFeaturesEnabled && trusted
            ? DockItemLocator.frame(for: appName)
            : nil
        accessibilityStatusHandler?(trusted, locatedFrame != nil)

        let status = "enabled=\(enhancedFeaturesEnabled), trusted=\(trusted), dockLocated=\(locatedFrame != nil)"
        if status != lastLoggedStatus {
            logger.info("Enhanced Dock status: \(status, privacy: .public)")
            lastLoggedStatus = status
        }
        return locatedFrame
    }

    private func hideEnhancedPresentationsImmediately(forceRestoreRenderer: Bool = false) {
        let shouldRestoreRenderer = forceRestoreRenderer
            || isHoverPresented
            || hoverExitWorkItem != nil
            || hoverPanel.isVisible

        notificationWorkItem?.cancel()
        notificationWorkItem = nil
        notificationHideWorkItem?.cancel()
        notificationHideWorkItem = nil
        hoverExitWorkItem?.cancel()
        hoverExitWorkItem = nil
        presentation.notification = nil
        isNotificationPresented = false
        isHoverPresented = false
        hoverPanel.orderOut(nil)
        notificationPanel.orderOut(nil)
        if shouldRestoreRenderer {
            hoverVisibilityHandler?(false)
        }
    }

    private func setHovering(_ hovering: Bool, dockFrame: NSRect?) {
        guard let dockFrame else { return }
        if hovering {
            let wasExiting = hoverExitWorkItem != nil
            hoverExitWorkItem?.cancel()
            hoverExitWorkItem = nil
            positionHoverPanel(for: dockFrame)
            if isHoverPresented {
                if wasExiting { presentation.hoverScale = 1 }
                return
            }

            isHoverPresented = true
            presentation.hoverScale = min(dockPetScale / hoverMultiplier, 1)
            hoverPanel.orderFrontRegardless()
            hoverVisibilityHandler?(true)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isHoverPresented else { return }
                self.presentation.hoverScale = 1
            }
        } else if isHoverPresented, hoverExitWorkItem == nil {
            presentation.hoverScale = min(dockPetScale / hoverMultiplier, 1)
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.isHoverPresented = false
                self.hoverExitWorkItem = nil
                self.hoverPanel.orderOut(nil)
                self.hoverVisibilityHandler?(false)
            }
            hoverExitWorkItem = workItem
            let delay = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.2
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }
    }

    private func positionHoverPanel(for dockFrame: NSRect) {
        presentation.petHeight = min(dockFrame.height * hoverMultiplier, 220)
        hoverPanel.setFrame(hoverPanelFrame(for: dockFrame), display: true)
    }

    private func hoverHitFrame(for dockFrame: NSRect) -> NSRect {
        hoverPanelFrame(for: dockFrame)
            .insetBy(dx: -8, dy: -8)
            .union(dockFrame.insetBy(dx: -8, dy: -8))
    }

    private func hoverPanelFrame(for dockFrame: NSRect) -> NSRect {
        let targetHeight = min(dockFrame.height * hoverMultiplier, 220)
        let width = targetHeight * CGFloat(PetAtlas.cellWidth) / CGFloat(PetAtlas.cellHeight) + 24
        let height = targetHeight + 12
        guard let screen = Self.screen(containing: NSPoint(x: dockFrame.midX, y: dockFrame.midY))
                ?? NSScreen.main
                ?? NSScreen.screens.first
        else {
            return NSRect(x: dockFrame.midX - width / 2, y: dockFrame.minY, width: width, height: height)
        }

        let proposedOrigin: NSPoint
        switch Self.dockEdge(for: dockFrame, on: screen) {
        case .bottom:
            proposedOrigin = NSPoint(x: dockFrame.midX - width / 2, y: dockFrame.minY)
        case .left:
            proposedOrigin = NSPoint(x: dockFrame.minX, y: dockFrame.midY - height / 2)
        case .right:
            proposedOrigin = NSPoint(x: dockFrame.maxX - width, y: dockFrame.midY - height / 2)
        }

        return Self.clampedFrame(
            NSRect(origin: proposedOrigin, size: NSSize(width: width, height: height)),
            inside: screen.frame.insetBy(dx: 2, dy: 2)
        )
    }

    private func updateNotificationPanel() {
        guard isNotificationPresented, let dockFrame = lastDockItemFrame else {
            notificationPanel.orderOut(nil)
            return
        }

        let screen = Self.screen(containing: NSPoint(x: dockFrame.midX, y: dockFrame.midY))
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else {
            notificationPanel.orderOut(nil)
            return
        }

        let size = NSSize(width: 360, height: 82)
        let edge = Self.dockEdge(for: dockFrame, on: screen)
        let proposedOrigin: NSPoint
        switch edge {
        case .bottom:
            proposedOrigin = NSPoint(
                x: dockFrame.midX - size.width / 2,
                y: (isHoverPresented ? hoverPanel.frame.maxY + 10 : dockFrame.maxY + 8)
            )
        case .left:
            proposedOrigin = NSPoint(
                x: (isHoverPresented ? hoverPanel.frame.maxX + 10 : dockFrame.maxX + 8),
                y: dockFrame.midY - size.height / 2
            )
        case .right:
            proposedOrigin = NSPoint(
                x: (isHoverPresented ? hoverPanel.frame.minX - size.width - 10 : dockFrame.minX - size.width - 8),
                y: dockFrame.midY - size.height / 2
            )
        }
        let targetFrame = Self.clampedFrame(
            NSRect(origin: proposedOrigin, size: size),
            inside: screen.visibleFrame.insetBy(dx: 8, dy: 8)
        )
        if notificationPanel.isVisible,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           !Self.approximatelyEqual(notificationPanel.frame, targetFrame) {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.allowsImplicitAnimation = true
                notificationPanel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            notificationPanel.setFrame(targetFrame, display: true)
        }
        notificationPanel.orderFrontRegardless()
    }

    private static func approximatelyEqual(_ lhs: NSRect, _ rhs: NSRect) -> Bool {
        abs(lhs.minX - rhs.minX) < 0.5 &&
            abs(lhs.minY - rhs.minY) < 0.5 &&
            abs(lhs.width - rhs.width) < 0.5 &&
            abs(lhs.height - rhs.height) < 0.5
    }

    private enum DockEdge {
        case bottom
        case left
        case right
    }

    private static func dockEdge(for dockFrame: NSRect, on screen: NSScreen) -> DockEdge {
        let distances: [(DockEdge, CGFloat)] = [
            (.bottom, abs(dockFrame.minY - screen.frame.minY)),
            (.left, abs(dockFrame.minX - screen.frame.minX)),
            (.right, abs(screen.frame.maxX - dockFrame.maxX)),
        ]
        return distances.min(by: { $0.1 < $1.1 })?.0 ?? .bottom
    }

    private static func clampedFrame(_ frame: NSRect, inside bounds: NSRect) -> NSRect {
        let maximumX = max(bounds.minX, bounds.maxX - frame.width)
        let maximumY = max(bounds.minY, bounds.maxY - frame.height)
        return NSRect(
            x: min(max(frame.minX, bounds.minX), maximumX),
            y: min(max(frame.minY, bounds.minY), maximumY),
            width: frame.width,
            height: frame.height
        )
    }

    private static func makePanel(size: NSSize, acceptsMouse: Bool) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = !acceptsMouse
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false
        return panel
    }

    private static func hostingView<Content: View>(_ rootView: Content) -> NSHostingView<Content> {
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        return hostingView
    }

    private static func openCodex() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    private static var isCodexFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.openai.codex"
    }

    private static func notification(for state: CodexDockPetCore.AnimationState) -> DockStatusNotification? {
        switch state {
        case .running:
            DockStatusNotification(
                kind: "running",
                symbol: "sparkles",
                title: "Codex is working",
                subtitle: "Thinking through your task",
                tint: .blue
            )
        case .waiting:
            DockStatusNotification(
                kind: "waiting",
                symbol: "person.crop.circle.badge.questionmark",
                title: "Codex needs your input",
                subtitle: "Open Codex to respond",
                tint: .orange
            )
        case .failed:
            DockStatusNotification(
                kind: "failed",
                symbol: "exclamationmark.triangle.fill",
                title: "Codex hit an issue",
                subtitle: "Open Codex to review it",
                tint: .red
            )
        case .waving:
            DockStatusNotification(
                kind: "complete",
                symbol: "checkmark.circle.fill",
                title: "Codex is ready",
                subtitle: "Your task has finished",
                tint: .green
            )
        default:
            nil
        }
    }

    private static func screen(containing point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }
}

private enum DockItemLocator {
    static func frame(for title: String) -> NSRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return nil
        }
        let application = AXUIElementCreateApplication(dock.processIdentifier)
        guard let element = findDockItem(in: application, matching: title, depth: 0),
              let position = pointAttribute(kAXPositionAttribute, from: element),
              let size = sizeAttribute(kAXSizeAttribute, from: element)
        else { return nil }
        return convertFromAXCoordinates(position: position, size: size)
    }

    /// The Dock owns its app-name help tag and NSDockTile does not expose a
    /// tooltip setting. Enhanced mode already has Accessibility permission, so
    /// dismiss only a help tag whose accessible text matches this app.
    static func dismissHelpTag(matching title: String) {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return
        }
        let application = AXUIElementCreateApplication(dock.processIdentifier)
        dismissMatchingHelpTags(in: application, title: title, depth: 0)
    }

    private static func dismissMatchingHelpTags(in element: AXUIElement, title: String, depth: Int) {
        guard depth < 10 else { return }
        let role = stringAttribute(kAXRoleAttribute, from: element)
        if role == (kAXHelpTagRole as String) {
            let labels = [
                stringAttribute(kAXTitleAttribute, from: element),
                stringAttribute(kAXValueAttribute, from: element),
                stringAttribute(kAXDescriptionAttribute, from: element),
            ].compactMap { $0 }
            if labels.contains(where: { matches($0, title) }) {
                _ = AXUIElementPerformAction(element, kAXCancelAction as CFString)
                var canHide = DarwinBoolean(false)
                if AXUIElementIsAttributeSettable(element, kAXHiddenAttribute as CFString, &canHide) == .success,
                   canHide.boolValue {
                    _ = AXUIElementSetAttributeValue(
                        element,
                        kAXHiddenAttribute as CFString,
                        kCFBooleanTrue
                    )
                }
            }
        }
        guard let children = attribute(kAXChildrenAttribute, from: element) as? [AXUIElement] else { return }
        for child in children {
            dismissMatchingHelpTags(in: child, title: title, depth: depth + 1)
        }
    }

    private static func findDockItem(in element: AXUIElement, matching title: String, depth: Int) -> AXUIElement? {
        guard depth < 8 else { return nil }
        if let itemURL = urlAttribute(from: element), matchesCurrentApplication(itemURL) {
            return element
        }
        let candidates = [
            stringAttribute(kAXTitleAttribute, from: element),
            stringAttribute(kAXDescriptionAttribute, from: element),
            stringAttribute(kAXHelpAttribute, from: element),
            stringAttribute(kAXIdentifierAttribute, from: element),
        ].compactMap { $0 }
        if candidates.contains(where: { matches($0, title) }) {
            return element
        }
        guard let children = attribute(kAXChildrenAttribute, from: element) as? [AXUIElement] else {
            return nil
        }
        for child in children {
            if let match = findDockItem(in: child, matching: title, depth: depth + 1) { return match }
        }
        return nil
    }

    private static func attribute(_ name: String, from element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func stringAttribute(_ name: String, from element: AXUIElement) -> String? {
        attribute(name, from: element) as? String
    }

    private static func urlAttribute(from element: AXUIElement) -> URL? {
        if let url = attribute(kAXURLAttribute, from: element) as? URL { return url }
        if let string = attribute(kAXURLAttribute, from: element) as? String { return URL(string: string) }
        return nil
    }

    private static func matches(_ candidate: String, _ expected: String) -> Bool {
        let candidateKey = normalized(candidate)
        let expectedKey = normalized(expected)
        return !candidateKey.isEmpty && candidateKey == expectedKey
    }

    private static func matchesCurrentApplication(_ candidate: URL) -> Bool {
        let candidateURL = candidate.resolvingSymlinksInPath().standardizedFileURL
        let bundleURL = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
        return candidateURL == bundleURL
    }

    private static func normalized(_ value: String) -> String {
        value.lowercased().unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init)
            .joined()
    }

    private static func pointAttribute(_ name: String, from element: AXUIElement) -> CGPoint? {
        guard let value = attribute(name, from: element), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static func sizeAttribute(_ name: String, from element: AXUIElement) -> CGSize? {
        guard let value = attribute(name, from: element), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }

    private static func convertFromAXCoordinates(position: CGPoint, size: CGSize) -> NSRect? {
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            let displayBounds = CGDisplayBounds(CGDirectDisplayID(number.uint32Value))
            let axRect = CGRect(origin: position, size: size)
            guard displayBounds.intersects(axRect) else { continue }
            return NSRect(
                x: screen.frame.minX + position.x - displayBounds.minX,
                y: screen.frame.minY + displayBounds.maxY - position.y - size.height,
                width: size.width,
                height: size.height
            )
        }
        return nil
    }
}
