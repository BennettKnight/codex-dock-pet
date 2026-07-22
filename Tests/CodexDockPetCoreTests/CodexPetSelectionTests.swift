import Foundation
import XCTest

@testable import CodexDockPetCore

final class CodexPetSelectionTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CodexPetSelectionTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    func testReadsNestedDesktopCustomSelection() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "electron-persisted-atom-state": ["selected-avatar-id": "custom:based-chef"]
        ])
        XCTAssertEqual(CodexPetSelection.desktopAvatarID(from: data), "based-chef")
    }

    func testReadsDesktopSelectionWithoutCustomPrefix() throws {
        let data = try JSONSerialization.data(withJSONObject: ["selected-avatar-id": "codex"])
        XCTAssertEqual(CodexPetSelection.desktopAvatarID(from: data), "codex")
    }

    func testReadsOnlyTUISectionPetSetting() {
        let config = """
            pet = "wrong-section"

            [tui]
            animations = true
            pet = "custom:night-owl" # selected in Codex TUI
            """
        XCTAssertEqual(CodexPetSelection.tuiPetID(from: config), "night-owl")
    }

    func testMalformedSelectionIsIgnored() {
        XCTAssertNil(CodexPetSelection.desktopAvatarID(from: Data("{".utf8)))
        XCTAssertNil(CodexPetSelection.tuiPetID(from: "[tui]\npet = \"\""))
    }

    func testReadsSelectionFromBoundedRegularFiles() throws {
        let stateURL = temporaryDirectory.appendingPathComponent(".codex-global-state.json")
        let state = try JSONSerialization.data(withJSONObject: [
            "selected-avatar-id": "custom:based-chef"
        ])
        try state.write(to: stateURL)

        let configURL = temporaryDirectory.appendingPathComponent("config.toml")
        try Data("[tui]\npet = \"custom:night-owl\"\n".utf8).write(to: configURL)

        XCTAssertEqual(CodexPetSelection.desktopAvatarID(at: stateURL), "based-chef")
        XCTAssertEqual(CodexPetSelection.tuiPetID(at: configURL), "night-owl")
    }

    func testRejectsSymlinkedSelectionFiles() throws {
        let stateTarget = temporaryDirectory.appendingPathComponent("state-target.json")
        try Data(#"{"selected-avatar-id":"custom:linked"}"#.utf8).write(to: stateTarget)
        let stateLink = temporaryDirectory.appendingPathComponent("state-link.json")
        try FileManager.default.createSymbolicLink(at: stateLink, withDestinationURL: stateTarget)

        let configTarget = temporaryDirectory.appendingPathComponent("config-target.toml")
        try Data("[tui]\npet = \"custom:linked\"\n".utf8).write(to: configTarget)
        let configLink = temporaryDirectory.appendingPathComponent("config-link.toml")
        try FileManager.default.createSymbolicLink(at: configLink, withDestinationURL: configTarget)

        XCTAssertNil(CodexPetSelection.desktopAvatarID(at: stateLink))
        XCTAssertNil(CodexPetSelection.tuiPetID(at: configLink))
    }

    func testRejectsSelectionFilesAboveConfiguredLimits() throws {
        let stateURL = temporaryDirectory.appendingPathComponent("large-state.json")
        try Data(#"{"selected-avatar-id":"custom:too-large"}"#.utf8).write(to: stateURL)
        let configURL = temporaryDirectory.appendingPathComponent("large-config.toml")
        try Data("[tui]\npet = \"custom:too-large\"\n".utf8).write(to: configURL)

        XCTAssertNil(CodexPetSelection.desktopAvatarID(at: stateURL, maximumBytes: 8))
        XCTAssertNil(CodexPetSelection.tuiPetID(at: configURL, maximumBytes: 8))
    }

    func testRejectsMaximumByteLimitThatWouldOverflow() throws {
        let stateURL = temporaryDirectory.appendingPathComponent("state.json")
        try Data(#"{"selected-avatar-id":"custom:safe"}"#.utf8).write(to: stateURL)
        let configURL = temporaryDirectory.appendingPathComponent("config.toml")
        try Data("[tui]\npet = \"custom:safe\"\n".utf8).write(to: configURL)

        XCTAssertNil(CodexPetSelection.desktopAvatarID(at: stateURL, maximumBytes: Int.max))
        XCTAssertNil(CodexPetSelection.tuiPetID(at: configURL, maximumBytes: Int.max))
    }

    func testRejectsNonRegularSelectionPaths() throws {
        let directory = temporaryDirectory.appendingPathComponent("not-a-file", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)

        XCTAssertNil(CodexPetSelection.desktopAvatarID(at: directory))
        XCTAssertNil(CodexPetSelection.tuiPetID(at: directory))
    }
}
