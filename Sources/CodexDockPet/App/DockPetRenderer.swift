import AppKit
import CodexDockPetCore
import CoreImage
import ImageIO

@MainActor
final class DockPetRenderer: NSView {
    private let dockTile: NSDockTile
    private var package: PetPackage?
    private var spritesheet: NSImage?
    private var spritesheetCGImage: CGImage?
    private let imageContext = CIContext(options: [.cacheIntermediates: true])
    private var outlinedFrames: [String: NSImage] = [:]
    private var frames: [AnimationFrame] = []
    private var frameIndex = 0
    private var frameTimer: Timer?
    private var reducedMotionObserver: NSObjectProtocol?
    var frameImageHandler: ((NSImage?) -> Void)?
    var isSuppressed = false {
        didSet {
            guard isSuppressed != oldValue else { return }
            refresh()
        }
    }

    private(set) var state: AnimationState = .idle
    var petScale: CGFloat = 0.85 {
        didSet {
            petScale = min(max(petScale, 0.55), 1.0)
            refresh()
        }
    }

    init(dockTile: NSDockTile) {
        self.dockTile = dockTile
        super.init(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
        autoresizingMask = [.width, .height]
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        restartAnimation()
        reducedMotionObserver = NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.restartAnimation() }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    deinit {
        frameTimer?.invalidate()
        if let reducedMotionObserver {
            NotificationCenter.default.removeObserver(reducedMotionObserver)
        }
    }

    func setPet(_ package: PetPackage?) {
        self.package = package
        if let package,
            let data = package.loadSpritesheetData(),
            let image = NSImage(data: data)
        {
            image.size = NSSize(width: package.pixelWidth, height: package.pixelHeight)
            spritesheet = image
            if let source = CGImageSourceCreateWithData(data as CFData, nil) {
                spritesheetCGImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
            } else {
                spritesheetCGImage = nil
            }
        } else {
            spritesheet = nil
            spritesheetCGImage = nil
        }
        outlinedFrames.removeAll()
        frameIndex = 0
        refresh()
    }

    func setState(_ state: AnimationState) {
        guard self.state != state else { return }
        self.state = state
        restartAnimation()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)

        guard !isSuppressed else { return }

        guard let package, let spritesheet, !frames.isEmpty else {
            drawFallbackSymbol()
            return
        }

        let frame = frames[min(frameIndex, frames.count - 1)]
        let sourceRect = PetAtlas.sourceRect(
            row: frame.rowIndex,
            column: frame.columnIndex,
            atlasHeight: package.pixelHeight
        )
        let maxHeight = min(bounds.width, bounds.height) * petScale
        let width = maxHeight * CGFloat(PetAtlas.cellWidth) / CGFloat(PetAtlas.cellHeight)
        let destination = NSRect(
            x: bounds.midX - width / 2,
            y: bounds.midY - maxHeight / 2,
            width: width,
            height: maxHeight
        ).integral

        NSGraphicsContext.current?.imageInterpolation = .none
        if let outlined = outlinedFrame(row: frame.rowIndex, column: frame.columnIndex) {
            outlined.draw(in: destination, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            spritesheet.draw(
                in: destination,
                from: sourceRect,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: false,
                hints: nil
            )
        }
    }

    /// Builds a style-independent white keyline from the frame's alpha channel.
    /// Expanding alpha—not color—keeps the outline consistent for pixel, plush,
    /// sticker, vector, painterly, and translucent-edged pets.
    private func outlinedFrame(row: Int, column: Int) -> NSImage? {
        let key = "\(row):\(column)"
        if let cached = outlinedFrames[key] { return cached }
        guard let atlas = spritesheetCGImage,
            let frame = atlas.cropping(
                to: CGRect(
                    x: column * PetAtlas.cellWidth,
                    y: row * PetAtlas.cellHeight,
                    width: PetAtlas.cellWidth,
                    height: PetAtlas.cellHeight
                ))
        else { return nil }

        let input = CIImage(cgImage: frame)
        let alphaAsWhite = input.applyingFilter(
            "CIColorMatrix",
            parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            ])
        let expanded =
            alphaAsWhite
            .clampedToExtent()
            .applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": 5.0])
            .cropped(to: input.extent)
        let result = input.composited(over: expanded)
        guard let output = imageContext.createCGImage(result, from: input.extent) else { return nil }
        let image = NSImage(
            cgImage: output,
            size: NSSize(
                width: PetAtlas.cellWidth,
                height: PetAtlas.cellHeight
            ))
        outlinedFrames[key] = image
        return image
    }

    private func drawFallbackSymbol() {
        guard
            let symbol = NSImage(
                systemSymbolName: "pawprint.fill",
                accessibilityDescription: "Codex Dock Pet"
            )
        else { return }
        let side = min(bounds.width, bounds.height) * 0.58
        symbol.draw(
            in: NSRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side),
            from: .zero,
            operation: .sourceOver,
            fraction: 0.85
        )
    }

    private func restartAnimation() {
        frameTimer?.invalidate()
        frames = AnimationTimeline.frames(
            for: state,
            reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        )
        frameIndex = 0
        refresh()
        scheduleNextFrame()
    }

    private func scheduleNextFrame() {
        guard frames.count > 1 else { return }
        let duration = TimeInterval(frames[frameIndex].frameDurationMs) / 1_000
        let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.advanceFrame() }
        }
        RunLoop.main.add(timer, forMode: .common)
        frameTimer = timer
    }

    private func advanceFrame() {
        guard !frames.isEmpty else { return }
        frameIndex = (frameIndex + 1) % frames.count
        refresh()
        scheduleNextFrame()
    }

    private func refresh() {
        frameImageHandler?(currentFrameImage())
        needsDisplay = true
        displayIfNeeded()
        dockTile.display()
    }

    private func currentFrameImage() -> NSImage? {
        guard !frames.isEmpty else { return Self.fallbackFrameImage }
        let frame = frames[min(frameIndex, frames.count - 1)]
        return outlinedFrame(row: frame.rowIndex, column: frame.columnIndex)
            ?? Self.fallbackFrameImage
    }

    private static let fallbackFrameImage = NSImage(
        systemSymbolName: "pawprint.fill",
        accessibilityDescription: "Codex Dock Pet"
    )
}
