import CoreGraphics
import XCTest

@testable import CodexDockPetCore

final class AnimationTests: XCTestCase {
    func testAtlasSourceRectUsesBottomLeftImageCoordinates() {
        XCTAssertEqual(
            PetAtlas.sourceRect(row: 0, column: 0, atlasHeight: PetAtlas.v2Height),
            CGRect(x: 0, y: 2080, width: 192, height: 208)
        )
        XCTAssertEqual(
            PetAtlas.sourceRect(row: 8, column: 7, atlasHeight: PetAtlas.v1Height),
            CGRect(x: 1344, y: 0, width: 192, height: 208)
        )
    }

    func testEveryStandardStateUsesExpectedRowAndFrameCount() {
        let expectedCounts: [AnimationState: Int] = [
            .idle: 6,
            .runningRight: 8,
            .runningLeft: 8,
            .waving: 4,
            .jumping: 5,
            .failed: 8,
            .waiting: 6,
            .running: 6,
            .review: 6,
        ]

        for state in AnimationState.allCases {
            let frames = AnimationTimeline.frames(for: state)
            XCTAssertEqual(frames.count, expectedCounts[state])
            XCTAssertTrue(frames.allSatisfy { $0.rowIndex == state.rowIndex })
            XCTAssertEqual(frames.map(\.columnIndex), Array(0..<frames.count))
            XCTAssertGreaterThan(AnimationTimeline.loopDuration(for: state), 0)
        }
    }

    func testReducedMotionUsesFirstFrameOnly() {
        XCTAssertEqual(AnimationTimeline.frames(for: .running, reducedMotion: true).count, 1)
        XCTAssertEqual(AnimationTimeline.frames(for: .running, reducedMotion: true).first?.columnIndex, 0)
    }
}
