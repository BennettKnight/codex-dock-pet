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

    func testRejectsAbsoluteSpritesheetPathEvenInsidePackage() throws {
        let directory = try makePackage(id: "absolute", height: PetAtlas.v1Height, version: nil)
        let manifest = PetManifest(
            id: "absolute",
            displayName: "Absolute",
            spritesheetPath: directory.appendingPathComponent("spritesheet.png").path
        )
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent("pet.json"))

        XCTAssertThrowsError(
            try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)
        ) {
            XCTAssertEqual($0 as? PetPackageError, .unsafeSpritesheetPath)
        }
    }

    func testRejectsUnsupportedSpritesheetExtensionBeforeDecode() throws {
        let directory = try makePackage(id: "unsupported-format", height: PetAtlas.v1Height, version: nil)
        let original = directory.appendingPathComponent("spritesheet.png")
        let renamed = directory.appendingPathComponent("spritesheet.gif")
        try FileManager.default.moveItem(at: original, to: renamed)
        let manifest = PetManifest(
            id: "unsupported-format",
            displayName: "Unsupported Format",
            spritesheetPath: renamed.lastPathComponent
        )
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent("pet.json"))

        XCTAssertThrowsError(
            try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)
        ) {
            XCTAssertEqual($0 as? PetPackageError, .unsupportedSpritesheetFormat)
        }
    }

    func testAcceptsSupportedSpritesheetExtensionCaseInsensitively() throws {
        let directory = try makePackage(id: "uppercase-png", height: PetAtlas.v1Height, version: nil)
        let original = directory.appendingPathComponent("spritesheet.png")
        let renamed = directory.appendingPathComponent("spritesheet.PNG")
        try FileManager.default.moveItem(at: original, to: renamed)
        let manifest = PetManifest(
            id: "uppercase-png",
            displayName: "Uppercase PNG",
            spritesheetPath: renamed.lastPathComponent
        )
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent("pet.json"))

        let package = try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)
        XCTAssertEqual(package.id, "uppercase-png")
    }

    func testRejectsGIFContentRenamedAsPNG() throws {
        let directory = try makePackage(id: "renamed-gif", height: PetAtlas.v1Height, version: nil)
        let spritesheet = directory.appendingPathComponent("spritesheet.png")
        try FileManager.default.removeItem(at: spritesheet)
        try writeTransparentImage(
            width: PetAtlas.width,
            height: PetAtlas.v1Height,
            type: .gif,
            to: spritesheet
        )

        XCTAssertThrowsError(
            try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: directory)
        ) {
            XCTAssertEqual($0 as? PetPackageError, .unsupportedSpritesheetFormat)
        }
    }

    func testRejectsPackageOutsideConfiguredPetsDirectory() throws {
        let directory = try makePackage(id: "outside", height: PetAtlas.v1Height, version: nil)
        let outsideDirectory = temporaryDirectory.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.moveItem(at: directory, to: outsideDirectory)

        XCTAssertThrowsError(
            try PetPackageLoader(codexHomeURL: temporaryDirectory).loadPackage(at: outsideDirectory)
        ) {
            XCTAssertEqual($0 as? PetPackageError, .unsafePackagePath)
        }
    }

    func testRejectsSymlinkedPackageDirectory() throws {
        let target = try makePackage(id: "target", height: PetAtlas.v1Height, version: nil)
        let link =
            temporaryDirectory
            .appendingPathComponent("pets", isDirectory: true)
            .appendingPathComponent("linked", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        let loader = PetPackageLoader(codexHomeURL: temporaryDirectory)
        XCTAssertThrowsError(try loader.loadPackage(at: link)) {
            XCTAssertEqual($0 as? PetPackageError, .unsafePackagePath)
        }
        XCTAssertEqual(loader.loadPackages().map(\.id), ["target"])
    }

    func testRejectsSymlinkedPetsRoot() throws {
        try makePackage(id: "linked-root", height: PetAtlas.v1Height, version: nil)
        let pets = temporaryDirectory.appendingPathComponent("pets", isDirectory: true)
        let target = temporaryDirectory.appendingPathComponent("pets-target", isDirectory: true)
        try FileManager.default.moveItem(at: pets, to: target)
        try FileManager.default.createSymbolicLink(at: pets, withDestinationURL: target)

        let loader = PetPackageLoader(codexHomeURL: temporaryDirectory)
        XCTAssertTrue(loader.loadPackages().isEmpty)
        XCTAssertThrowsError(
            try loader.loadPackage(at: pets.appendingPathComponent("linked-root", isDirectory: true))
        ) {
            XCTAssertEqual($0 as? PetPackageError, .unsafePackagePath)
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

    @discardableResult
    private func makePackage(
        id: String,
        width: Int = PetAtlas.width,
        height: Int,
        version: Int?
    ) throws -> URL {
        let directory =
            temporaryDirectory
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
        try writeTransparentImage(width: width, height: height, type: .png, to: url)
    }

    private func writeTransparentImage(width: Int, height: Int, type: UTType, to url: URL) throws {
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
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func extendFileBeyondSpritesheetLimit(_ url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: UInt64(PetPackageFileLimits.maximumSpritesheetBytes + 1))
    }
}
