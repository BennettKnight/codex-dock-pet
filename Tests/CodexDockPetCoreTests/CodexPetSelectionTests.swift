import Foundation
import XCTest
@testable import CodexDockPetCore

final class CodexPetSelectionTests: XCTestCase {
    func testReadsNestedDesktopCustomSelection() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "electron-persisted-atom-state": ["selected-avatar-id": "custom:based-chef"]
        ])
        XCTAssertEqual(CodexPetSelection.desktopAvatarID(from: data), "based-chef")
    }

    func testReadsDesktopBuiltInSelection() throws {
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
}
