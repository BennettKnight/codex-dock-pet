import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PetPackageFileLimits {
    static let maximumManifestBytes = 256 * 1_024
    static let maximumSpritesheetBytes = 64 * 1_024 * 1_024
}

public struct PetManifest: Codable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let description: String?
    public let spriteVersionNumber: Int?
    public let spritesheetPath: String

    public init(
        id: String,
        displayName: String,
        description: String? = nil,
        spriteVersionNumber: Int? = nil,
        spritesheetPath: String
    ) {
        self.id = id
        self.displayName = displayName
        self.description = description
        self.spriteVersionNumber = spriteVersionNumber
        self.spritesheetPath = spritesheetPath
    }
}

public struct PetPackage: Identifiable, Equatable, Sendable {
    public let manifest: PetManifest
    public let directoryURL: URL
    public let spritesheetURL: URL
    public let pixelWidth: Int
    public let pixelHeight: Int

    public var id: String { manifest.id }
    public var displayName: String { manifest.displayName }
    public var description: String? { manifest.description }
    public var isV2: Bool { pixelHeight == PetAtlas.v2Height }

    public init(
        manifest: PetManifest,
        directoryURL: URL,
        spritesheetURL: URL,
        pixelWidth: Int,
        pixelHeight: Int
    ) {
        self.manifest = manifest
        self.directoryURL = directoryURL
        self.spritesheetURL = spritesheetURL
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }

    public func loadSpritesheetData() -> Data? {
        boundedRegularFileData(
            at: spritesheetURL,
            maximumBytes: PetPackageFileLimits.maximumSpritesheetBytes
        )
    }
}

public enum PetAtlas {
    public static let columns = 8
    public static let standardRows = 9
    public static let v2Rows = 11
    public static let cellWidth = 192
    public static let cellHeight = 208
    public static let width = columns * cellWidth
    public static let v1Height = standardRows * cellHeight
    public static let v2Height = v2Rows * cellHeight

    public static func sourceRect(row: Int, column: Int, atlasHeight: Int) -> CGRect {
        CGRect(
            x: column * cellWidth,
            y: atlasHeight - ((row + 1) * cellHeight),
            width: cellWidth,
            height: cellHeight
        )
    }
}

public enum PetPackageError: Error, Equatable, LocalizedError {
    case unsafePackagePath
    case unreadableManifest
    case invalidManifest
    case unsafeSpritesheetPath
    case unsupportedSpritesheetFormat
    case unreadableSpritesheet
    case unsupportedDimensions(width: Int, height: Int)
    case invalidVersion

    public var errorDescription: String? {
        switch self {
        case .unsafePackagePath: "The pet folder must be a direct, non-symlinked child of the Codex pets folder."
        case .unreadableManifest: "The pet manifest could not be read."
        case .invalidManifest: "The pet manifest is missing required values."
        case .unsafeSpritesheetPath: "The spritesheet must stay inside the pet folder."
        case .unsupportedSpritesheetFormat: "The spritesheet must be a PNG or WebP image."
        case .unreadableSpritesheet: "The spritesheet could not be decoded."
        case .unsupportedDimensions(let width, let height):
            "Unsupported spritesheet dimensions: \(width)×\(height)."
        case .invalidVersion: "An 8×11 atlas requires spriteVersionNumber 2."
        }
    }
}

public struct PetPackageLoader {
    public let codexHomeURL: URL
    private let fileManager: FileManager

    public init(
        codexHomeURL: URL = PetPackageLoader.defaultCodexHomeURL(),
        fileManager: FileManager = .default
    ) {
        self.codexHomeURL = codexHomeURL
        self.fileManager = fileManager
    }

    public var petsDirectoryURL: URL {
        codexHomeURL.appendingPathComponent("pets", isDirectory: true)
    }

    public func loadPackages() -> [PetPackage] {
        guard
            let directories = try? fileManager.contentsOfDirectory(
                at: petsDirectoryURL,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            )
        else {
            return []
        }

        var seenIDs = Set<String>()
        return
            directories
            .compactMap { directory -> PetPackage? in
                guard
                    let values = try? directory.resourceValues(
                        forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
                    ),
                    values.isDirectory == true,
                    values.isSymbolicLink != true,
                    let package = try? loadPackage(at: directory),
                    seenIDs.insert(package.id).inserted
                else { return nil }
                return package
            }
            .sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
    }

    public func loadPackage(at directoryURL: URL) throws -> PetPackage {
        guard let root = validatedPackageRoot(at: directoryURL) else {
            throw PetPackageError.unsafePackagePath
        }
        let manifestURL = root.appendingPathComponent("pet.json", isDirectory: false)
        guard
            let data = boundedRegularFileData(
                at: manifestURL,
                maximumBytes: PetPackageFileLimits.maximumManifestBytes
            )
        else {
            throw PetPackageError.unreadableManifest
        }

        let manifest: PetManifest
        do {
            manifest = try JSONDecoder().decode(PetManifest.self, from: data)
        } catch {
            throw PetPackageError.unreadableManifest
        }

        guard !manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !manifest.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !manifest.spritesheetPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw PetPackageError.invalidManifest
        }

        guard !(manifest.spritesheetPath as NSString).isAbsolutePath else {
            throw PetPackageError.unsafeSpritesheetPath
        }

        let spritesheetExtension = URL(fileURLWithPath: manifest.spritesheetPath)
            .pathExtension
            .lowercased()
        guard spritesheetExtension == "png" || spritesheetExtension == "webp" else {
            throw PetPackageError.unsupportedSpritesheetFormat
        }

        let unresolvedSpritesheetURL =
            root
            .appendingPathComponent(manifest.spritesheetPath, isDirectory: false)
            .standardizedFileURL
        let spritesheetURL =
            unresolvedSpritesheetURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard spritesheetURL.path.hasPrefix(rootPrefix) else {
            throw PetPackageError.unsafeSpritesheetPath
        }

        guard
            let spritesheetData = boundedRegularFileData(
                at: unresolvedSpritesheetURL,
                maximumBytes: PetPackageFileLimits.maximumSpritesheetBytes
            )
        else {
            throw PetPackageError.unreadableSpritesheet
        }
        let dimensions = try imageDimensions(in: spritesheetData)
        let width = dimensions.width
        let height = dimensions.height

        guard width == PetAtlas.width, height == PetAtlas.v1Height || height == PetAtlas.v2Height else {
            throw PetPackageError.unsupportedDimensions(width: width, height: height)
        }
        if height == PetAtlas.v2Height, manifest.spriteVersionNumber != 2 {
            throw PetPackageError.invalidVersion
        }

        return PetPackage(
            manifest: manifest,
            directoryURL: root,
            spritesheetURL: spritesheetURL,
            pixelWidth: width,
            pixelHeight: height
        )
    }

    private func imageDimensions(in data: Data) throws -> (width: Int, height: Int) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw PetPackageError.unreadableSpritesheet
        }
        guard let typeIdentifier = CGImageSourceGetType(source) as String? else {
            throw PetPackageError.unreadableSpritesheet
        }
        guard let contentType = UTType(typeIdentifier),
            contentType.conforms(to: .png) || contentType.conforms(to: .webP)
        else {
            throw PetPackageError.unsupportedSpritesheetFormat
        }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw PetPackageError.unreadableSpritesheet }
        return (width, height)
    }

    private func validatedPackageRoot(at directoryURL: URL) -> URL? {
        let petsRoot = petsDirectoryURL.standardizedFileURL
        guard
            let petsValues = try? petsRoot.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            ),
            petsValues.isDirectory == true,
            petsValues.isSymbolicLink != true
        else { return nil }

        let candidate = directoryURL.standardizedFileURL
        guard
            let candidateValues = try? candidate.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            ),
            candidateValues.isDirectory == true,
            candidateValues.isSymbolicLink != true
        else { return nil }

        let resolvedPetsRoot = petsRoot.resolvingSymlinksInPath().standardizedFileURL
        let resolvedCandidate = candidate.resolvingSymlinksInPath().standardizedFileURL
        guard resolvedCandidate.deletingLastPathComponent().standardizedFileURL == resolvedPetsRoot else {
            return nil
        }
        return resolvedCandidate
    }

    public static func defaultCodexHomeURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let override = environment["CODEX_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex", isDirectory: true)
    }
}

private func isBoundedRegularFile(at url: URL, maximumBytes: Int) -> Bool {
    guard maximumBytes >= 0,
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
        attributes[.type] as? FileAttributeType == .typeRegular,
        let size = (attributes[.size] as? NSNumber)?.uint64Value
    else { return false }
    return size <= UInt64(maximumBytes)
}

private func boundedRegularFileData(at url: URL, maximumBytes: Int) -> Data? {
    guard isBoundedRegularFile(at: url, maximumBytes: maximumBytes),
        let handle = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? handle.close() }

    do {
        var result = Data()
        while result.count <= maximumBytes {
            let remainingCapacity = maximumBytes + 1 - result.count
            let readCount = min(remainingCapacity, 64 * 1_024)
            guard let chunk = try handle.read(upToCount: readCount), !chunk.isEmpty else { break }
            result.append(chunk)
        }
        return result.count <= maximumBytes ? result : nil
    } catch {
        return nil
    }
}
