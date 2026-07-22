import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import CodexDockPetCore

final class PetPackageLoaderTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CodexDockPetTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    func testLoadsLegacyAndV2Packages() throws {
        try makePackage(id: "legacy", height: PetAtlas.v1Height, version: nil)
        try makePackage(id: "modern", height: PetAtlas.v2Height, version: 2)

        let packages = PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackages()
        XCTAssertEqual(Set(packages.map(\.id)), Set(["legacy", "modern"]))
        XCTAssertFalse(try XCTUnwrap(packages.first { $0.id == "legacy" }).isV2)
        XCTAssertTrue(try XCTUnwrap(packages.first { $0.id == "modern" }).isV2)
    }

    func testRejectsV2AtlasWithoutVersionTwo() throws {
        let directory = try makePackage(id: "bad-version", height: PetAtlas.v2Height, version: nil)
        XCTAssertThrowsError(try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)) {
            XCTAssertEqual($0 as? PetPackageError, .invalidVersion)
        }
    }

    func testRejectsUnsafeSpritesheetPath() throws {
        let pets = temporaryDirectory.appendingPathComponent("pets", isDirectory: true)
        let directory = pets.appendingPathComponent("unsafe", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let manifest = PetManifest(id: "unsafe", displayName: "Unsafe", spritesheetPath: "../outside.png")
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent("pet.json"))

        XCTAssertThrowsError(try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)) {
            XCTAssertEqual($0 as? PetPackageError, .unsafeSpritesheetPath)
        }
    }

    func testRejectsWrongDimensions() throws {
        let directory = try makePackage(id: "wrong", width: 32, height: 32, version: nil)
        XCTAssertThrowsError(try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)) {
            XCTAssertEqual($0 as? PetPackageError, .unsupportedDimensions(width: 32, height: 32))
        }
    }

    func testRejectsManifestSymlinkOutsidePackage() throws {
        let directory = try makePackage(id: "linked-manifest", height: PetAtlas.v1Height, version: nil)
        let manifestURL = directory.appendingPathComponent("pet.json")
        let outsideManifest = temporaryDirectory.appendingPathComponent("outside-pet.json")
        try FileManager.default.removeItem(at: manifestURL)
        let manifest = PetManifest(
            id: "linked-manifest",
            displayName: "Linked Manifest",
            spritesheetPath: "spritesheet.png"
        )
        try JSONEncoder().encode(manifest).write(to: outsideManifest)
        try FileManager.default.createSymbolicLink(at: manifestURL, withDestinationURL: outsideManifest)

        XCTAssertThrowsError(try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)) {
            XCTAssertEqual($0 as? PetPackageError, .unreadableManifest)
        }
    }

    func testRejectsOversizedManifest() throws {
        let directory = try makePackage(id: "large-manifest", height: PetAtlas.v1Height, version: nil)
        let manifest = PetManifest(
            id: "large-manifest",
            displayName: "Large Manifest",
            description: String(repeating: "x", count: PetPackageFileLimits.maximumManifestBytes),
            spritesheetPath: "spritesheet.png"
        )
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent("pet.json"))

        XCTAssertThrowsError(try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)) {
            XCTAssertEqual($0 as? PetPackageError, .unreadableManifest)
        }
    }

    func testRejectsOversizedSpritesheetBeforeDecode() throws {
        let directory = try makePackage(id: "large-sprite", height: PetAtlas.v1Height, version: nil)
        let spritesheet = directory.appendingPathComponent("spritesheet.png")
        try extendFileBeyondSpritesheetLimit(spritesheet)

        XCTAssertThrowsError(try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)) {
            XCTAssertEqual($0 as? PetPackageError, .unreadableSpritesheet)
        }
    }

    func testLoadedPackageRefusesSpritesheetThatGrowsBeyondLimit() throws {
        let directory = try makePackage(id: "growing-sprite", height: PetAtlas.v1Height, version: nil)
        let package = try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)
        try extendFileBeyondSpritesheetLimit(directory.appendingPathComponent("spritesheet.png"))

        XCTAssertNil(package.loadSpritesheetData())
    }

    func testMalformedAsarOffsetIsIgnoredWithoutOverflow() throws {
        let archive = temporaryDirectory.appendingPathComponent("bad-offset.asar")
        let json = try JSONSerialization.data(withJSONObject: [
            "files": [
                "bad-spritesheet.png": [
                    "size": 1,
                    "offset": String(UInt64.max),
                ],
            ],
        ])
        var prefix = Data(repeating: 0, count: 16)
        prefix.writeUInt32LE(UInt32(json.count + 8), at: 4)
        prefix.writeUInt32LE(UInt32(json.count), at: 12)
        var contents = prefix
        contents.append(json)
        try contents.write(to: archive)

        let packages = PetPackageLoader(codexHomeURL: temporaryDirectory)
            .loadAsarBundledPackages(archiveURLs: [archive])
        XCTAssertTrue(packages.isEmpty)
    }

    func testDiscoversCompatibleCodexBundledAtlasWithoutCopyingIt() throws {
        let resources = temporaryDirectory.appendingPathComponent("CodexResources", isDirectory: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let atlas = resources.appendingPathComponent("codex-A1B2C3D4.png")
        try writeTransparentPNG(width: PetAtlas.width, height: PetAtlas.v1Height, to: atlas)
        try writeTransparentPNG(width: 32, height: 32, to: resources.appendingPathComponent("not-a-pet.png"))

        let packages = PetPackageLoader(codexHomeURL: temporaryDirectory)
            .loadBundledPackages(resourceDirectories: [resources])

        XCTAssertEqual(packages.map(\.id), ["codex"])
        XCTAssertEqual(packages.first?.origin, .codexBuiltIn)
        XCTAssertEqual(
            packages.first?.spritesheetURL.resolvingSymlinksInPath(),
            atlas.resolvingSymlinksInPath()
        )
    }

    @discardableResult
    private func makePackage(
        id: String,
        width: Int = PetAtlas.width,
        height: Int,
        version: Int?
    ) throws -> URL {
        let directory = temporaryDirectory
            .appendingPathComponent("pets", isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let manifest = PetManifest(
            id: id,
            displayName: id.capitalized,
            spriteVersionNumber: version,
            spritesheetPath: "spritesheet.png"
        )
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent("pet.json"))
        try writeTransparentPNG(width: width, height: height, to: directory.appendingPathComponent("spritesheet.png"))
        return directory
    }

    private func writeTransparentPNG(width: Int, height: Int, to url: URL) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try XCTUnwrap(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func extendFileBeyondSpritesheetLimit(_ url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: UInt64(PetPackageFileLimits.maximumSpritesheetBytes + 1))
    }
}

private extension Data {
    mutating func writeUInt32LE(_ value: UInt32, at index: Int) {
        for byteOffset in 0..<4 {
            self[index + byteOffset] = UInt8(truncatingIfNeeded: value >> UInt32(byteOffset * 8))
        }
    }
}
