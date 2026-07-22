import CoreGraphics
import Foundation
import ImageIO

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
    public enum Origin: String, Equatable, Sendable {
        case custom
        case codexBuiltIn
    }

    public let manifest: PetManifest
    public let directoryURL: URL
    public let spritesheetURL: URL
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let origin: Origin
    public let archiveEntry: ArchiveEntry?

    public struct ArchiveEntry: Equatable, Sendable {
        public let archiveURL: URL
        public let offset: UInt64
        public let size: Int

        public init(archiveURL: URL, offset: UInt64, size: Int) {
            self.archiveURL = archiveURL
            self.offset = offset
            self.size = size
        }
    }

    public var id: String { manifest.id }
    public var displayName: String { manifest.displayName }
    public var description: String? { manifest.description }
    public var isV2: Bool { pixelHeight == PetAtlas.v2Height }

    public init(
        manifest: PetManifest,
        directoryURL: URL,
        spritesheetURL: URL,
        pixelWidth: Int,
        pixelHeight: Int,
        origin: Origin = .custom,
        archiveEntry: ArchiveEntry? = nil
    ) {
        self.manifest = manifest
        self.directoryURL = directoryURL
        self.spritesheetURL = spritesheetURL
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.origin = origin
        self.archiveEntry = archiveEntry
    }

    public func loadSpritesheetData() -> Data? {
        guard let archiveEntry else {
            return boundedRegularFileData(
                at: spritesheetURL,
                maximumBytes: PetPackageFileLimits.maximumSpritesheetBytes
            )
        }
        return boundedRegularFileRange(
            at: archiveEntry.archiveURL,
            offset: archiveEntry.offset,
            length: archiveEntry.size,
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
    case unreadableManifest
    case invalidManifest
    case unsafeSpritesheetPath
    case unreadableSpritesheet
    case unsupportedDimensions(width: Int, height: Int)
    case invalidVersion

    public var errorDescription: String? {
        switch self {
        case .unreadableManifest: "The pet manifest could not be read."
        case .invalidManifest: "The pet manifest is missing required values."
        case .unsafeSpritesheetPath: "The spritesheet must stay inside the pet folder."
        case .unreadableSpritesheet: "The spritesheet could not be decoded."
        case let .unsupportedDimensions(width, height):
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
        guard let directories = try? fileManager.contentsOfDirectory(
            at: petsDirectoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var seenIDs = Set<String>()
        return directories
            .compactMap { directory -> PetPackage? in
                guard let values = try? directory.resourceValues(forKeys: [.isDirectoryKey]),
                      values.isDirectory == true,
                      let package = try? loadPackage(at: directory),
                      seenIDs.insert(package.id).inserted
                else { return nil }
                return package
            }
            .sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
    }

    /// Discovers compatible atlases inside an installed Codex app bundle without
    /// copying or modifying the signed application. Some Codex releases keep
    /// these assets inside an archive; those releases simply return no built-ins.
    public func loadBundledPackages(resourceDirectories: [URL]) -> [PetPackage] {
        var packages: [PetPackage] = []
        var seenURLs = Set<URL>()

        for root in resourceDirectories where fileManager.fileExists(atPath: root.path) {
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            for case let fileURL as URL in enumerator {
                let extensionName = fileURL.pathExtension.lowercased()
                guard extensionName == "png" || extensionName == "webp",
                      seenURLs.insert(fileURL.standardizedFileURL).inserted,
                      isBoundedRegularFile(
                          at: fileURL,
                          maximumBytes: PetPackageFileLimits.maximumSpritesheetBytes
                      ),
                      let dimensions = imageDimensions(at: fileURL),
                      dimensions.width == PetAtlas.width,
                      dimensions.height == PetAtlas.v1Height || dimensions.height == PetAtlas.v2Height
                else { continue }

                let rawName = fileURL.deletingPathExtension().lastPathComponent
                let id = Self.normalizedBundledID(rawName)
                guard !id.isEmpty else { continue }
                let displayName = id
                    .split(separator: "-")
                    .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                    .joined(separator: " ")
                let manifest = PetManifest(
                    id: id,
                    displayName: displayName,
                    spriteVersionNumber: dimensions.height == PetAtlas.v2Height ? 2 : nil,
                    spritesheetPath: fileURL.lastPathComponent
                )
                packages.append(PetPackage(
                    manifest: manifest,
                    directoryURL: fileURL.deletingLastPathComponent(),
                    spritesheetURL: fileURL,
                    pixelWidth: dimensions.width,
                    pixelHeight: dimensions.height,
                    origin: .codexBuiltIn
                ))
            }
        }

        var seenIDs = Set<String>()
        return packages
            .sorted { lhs, rhs in
                if lhs.id == "codex" { return true }
                if rhs.id == "codex" { return false }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
            .filter { seenIDs.insert($0.id).inserted }
    }

    /// Reads compatible built-in atlases directly from Electron's ASAR archive.
    /// Entries remain in the signed Codex bundle and are loaded into memory only
    /// when selected; the archive is never extracted or modified.
    public func loadAsarBundledPackages(archiveURLs: [URL]) -> [PetPackage] {
        var packages: [PetPackage] = []
        for archiveURL in archiveURLs {
            guard let archive = try? AsarArchive(url: archiveURL) else { continue }
            for entry in archive.entries where Self.isSpritesheetName(entry.path) {
                guard let absoluteOffset = archive.absoluteOffset(for: entry),
                      let data = archive.data(for: entry),
                      let dimensions = imageDimensions(in: data),
                      dimensions.width == PetAtlas.width,
                      dimensions.height == PetAtlas.v1Height || dimensions.height == PetAtlas.v2Height
                else { continue }

                let filename = URL(fileURLWithPath: entry.path).deletingPathExtension().lastPathComponent
                let id = Self.normalizedBundledID(filename)
                guard !id.isEmpty else { continue }
                let displayName = id.split(separator: "-")
                    .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                    .joined(separator: " ")
                let manifest = PetManifest(
                    id: id,
                    displayName: displayName,
                    spriteVersionNumber: dimensions.height == PetAtlas.v2Height ? 2 : nil,
                    spritesheetPath: entry.path
                )
                packages.append(PetPackage(
                    manifest: manifest,
                    directoryURL: archiveURL.deletingLastPathComponent(),
                    spritesheetURL: archiveURL,
                    pixelWidth: dimensions.width,
                    pixelHeight: dimensions.height,
                    origin: .codexBuiltIn,
                    archiveEntry: PetPackage.ArchiveEntry(
                        archiveURL: archiveURL,
                        offset: absoluteOffset,
                        size: entry.size
                    )
                ))
            }
        }

        var seenIDs = Set<String>()
        return packages.sorted { $0.displayName < $1.displayName }
            .filter { seenIDs.insert($0.id).inserted }
    }

    public func loadPackage(at directoryURL: URL) throws -> PetPackage {
        let root = directoryURL.resolvingSymlinksInPath().standardizedFileURL
        let manifestURL = root.appendingPathComponent("pet.json", isDirectory: false)
        guard let data = boundedRegularFileData(
            at: manifestURL,
            maximumBytes: PetPackageFileLimits.maximumManifestBytes
        ) else {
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

        let unresolvedSpritesheetURL = root
            .appendingPathComponent(manifest.spritesheetPath, isDirectory: false)
            .standardizedFileURL
        let spritesheetURL = unresolvedSpritesheetURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard spritesheetURL.path.hasPrefix(rootPrefix) else {
            throw PetPackageError.unsafeSpritesheetPath
        }

        guard let spritesheetData = boundedRegularFileData(
                  at: unresolvedSpritesheetURL,
                  maximumBytes: PetPackageFileLimits.maximumSpritesheetBytes
              ),
              let dimensions = imageDimensions(in: spritesheetData)
        else {
            throw PetPackageError.unreadableSpritesheet
        }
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

    private func imageDimensions(at url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }

    private func imageDimensions(in data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }

    private static func normalizedBundledID(_ filename: String) -> String {
        var value = filename.lowercased()
        if let range = value.range(of: "-spritesheet") {
            value = String(value[..<range.lowerBound])
        }
        value = value.replacingOccurrences(of: "spritesheet", with: "")
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "-_ "))
        if let range = value.range(of: #"-[a-z0-9_]{8,}$"#, options: .regularExpression) {
            value.removeSubrange(range)
        }
        return value.replacingOccurrences(of: "_", with: "-")
    }


    private static func isSpritesheetName(_ path: String) -> Bool {
        let name = path.lowercased()
        return name.contains("spritesheet") && (name.hasSuffix(".webp") || name.hasSuffix(".png"))
    }

    public static func defaultCodexHomeURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let override = environment["CODEX_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex", isDirectory: true)
    }
}

private struct AsarArchive {
    struct Entry {
        let path: String
        let offset: UInt64
        let size: Int
    }

    let url: URL
    let dataOffset: UInt64
    let entries: [Entry]

    init(url: URL) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let archiveSize = try handle.seekToEnd()
        try handle.seek(toOffset: 0)
        let prefix = try handle.read(upToCount: 16) ?? Data()
        guard prefix.count == 16 else { throw CocoaError(.fileReadCorruptFile) }
        let headerContainerSize = UInt64(prefix.uint32LE(at: 4))
        let jsonSize = Int(prefix.uint32LE(at: 12))
        guard headerContainerSize >= 8, headerContainerSize <= 32 * 1_024 * 1_024,
              jsonSize > 0, UInt64(jsonSize) <= headerContainerSize
        else { throw CocoaError(.fileReadCorruptFile) }
        let jsonData = try handle.read(upToCount: jsonSize) ?? Data()
        guard jsonData.count == jsonSize,
              let root = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let files = root["files"] as? [String: Any]
        else { throw CocoaError(.fileReadCorruptFile) }

        dataOffset = 8 + headerContainerSize
        guard dataOffset <= archiveSize else { throw CocoaError(.fileReadCorruptFile) }
        self.url = url
        var found: [Entry] = []
        Self.walk(files: files, prefix: "", into: &found)
        entries = found
    }

    func data(for entry: Entry) -> Data? {
        guard let offset = absoluteOffset(for: entry) else { return nil }
        return boundedRegularFileRange(
            at: url,
            offset: offset,
            length: entry.size,
            maximumBytes: PetPackageFileLimits.maximumSpritesheetBytes
        )
    }

    func absoluteOffset(for entry: Entry) -> UInt64? {
        let (offset, overflow) = dataOffset.addingReportingOverflow(entry.offset)
        return overflow ? nil : offset
    }

    private static func walk(files: [String: Any], prefix: String, into entries: inout [Entry]) {
        for (name, rawNode) in files {
            guard let node = rawNode as? [String: Any] else { continue }
            let path = prefix.isEmpty ? name : "\(prefix)/\(name)"
            if let children = node["files"] as? [String: Any] {
                walk(files: children, prefix: path, into: &entries)
            } else if let size = node["size"] as? Int,
                      let offsetText = node["offset"] as? String,
                      let offset = UInt64(offsetText) {
                entries.append(Entry(path: path, offset: offset, size: size))
            }
        }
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

private func boundedRegularFileRange(
    at url: URL,
    offset: UInt64,
    length: Int,
    maximumBytes: Int
) -> Data? {
    guard length > 0,
          length <= maximumBytes,
          let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
          attributes[.type] as? FileAttributeType == .typeRegular,
          let fileSize = (attributes[.size] as? NSNumber)?.uint64Value,
          offset <= fileSize,
          UInt64(length) <= fileSize - offset,
          let handle = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? handle.close() }

    do {
        try handle.seek(toOffset: offset)
        let data = try handle.read(upToCount: length)
        return data?.count == length ? data : nil
    } catch {
        return nil
    }
}

private extension Data {
    func uint32LE(at index: Int) -> UInt32 {
        self[index..<(index + 4)].enumerated().reduce(0) { result, element in
            result | (UInt32(element.element) << UInt32(element.offset * 8))
        }
    }
}
