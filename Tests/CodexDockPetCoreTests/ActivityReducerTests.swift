import XCTest

@testable import CodexDockPetCore

final class ActivityReducerTests: XCTestCase {
    func testStatePriorityAcrossConcurrentThreads() {
        let now = Date()
        var reducer = ActivityReducer(
            staleInterval: 100,
            toolFailureDuration: 2,
            abortFailureDuration: 3,
            completionDuration: 2
        )

        reducer.ingest(.init(threadID: "one", timestamp: now, kind: .taskStarted))
        XCTAssertEqual(reducer.currentState(at: now), .running)

        reducer.ingest(.init(threadID: "two", timestamp: now, kind: .inputRequested(callID: "input")))
        XCTAssertEqual(reducer.currentState(at: now), .waiting)

        reducer.ingest(.init(threadID: "two", timestamp: now, kind: .inputResolved(callID: "input")))
        reducer.ingest(.init(threadID: "one", timestamp: now, kind: .toolFailed))
        XCTAssertEqual(reducer.currentState(at: now), .failed)
        XCTAssertEqual(reducer.currentState(at: now.addingTimeInterval(2.1)), .running)
    }

    func testCompletionAndAbortBecomeTransientReactions() {
        let now = Date()
        var reducer = ActivityReducer(
            staleInterval: 100,
            toolFailureDuration: 1,
            abortFailureDuration: 2,
            completionDuration: 1.5
        )

        reducer.ingest(.init(threadID: "one", timestamp: now, kind: .taskStarted))
        reducer.ingest(.init(threadID: "one", timestamp: now, kind: .taskCompleted))
        XCTAssertEqual(reducer.currentState(at: now), .waving)
        XCTAssertEqual(reducer.currentState(at: now.addingTimeInterval(1.6)), .idle)

        reducer.ingest(.init(threadID: "two", timestamp: now.addingTimeInterval(2), kind: .taskStarted))
        reducer.ingest(.init(threadID: "two", timestamp: now.addingTimeInterval(2), kind: .turnAborted))
        XCTAssertEqual(reducer.currentState(at: now.addingTimeInterval(2.1)), .failed)
        XCTAssertEqual(reducer.currentState(at: now.addingTimeInterval(4.1)), .idle)
    }

    func testStaleTaskReturnsToIdle() {
        let now = Date()
        var reducer = ActivityReducer(staleInterval: 5)
        reducer.ingest(.init(threadID: "stale", timestamp: now, kind: .taskStarted))
        XCTAssertEqual(reducer.currentState(at: now.addingTimeInterval(6)), .idle)
        XCTAssertTrue(reducer.activities.isEmpty)
    }
}
