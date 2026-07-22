import Foundation
import XCTest

@testable import CodexDockPetCore

final class CodexSessionWatcherTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CodexDockPetWatcherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryDirectory.appendingPathComponent("sessions/2026/07/21", isDirectory: true),
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    func testWatcherHandlesPartialLinesAndTruncation() throws {
        let file = temporaryDirectory.appendingPathComponent("sessions/2026/07/21/thread.jsonl")
        FileManager.default.createFile(atPath: file.path, contents: Data())

        let sawRunning = expectation(description: "saw running")
        let sawWaiting = expectation(description: "saw waiting after truncation")
        var states: [AnimationState] = []
        let watcher = CodexSessionWatcher(
            codexHomeURL: temporaryDirectory,
            pollInterval: 0.03,
            maximumInitialReadBytes: 1_024,
            reducer: ActivityReducer(staleInterval: 30)
        ) { state in
            states.append(state)
            if state == .running { sawRunning.fulfill() }
            if state == .waiting { sawWaiting.fulfill() }
        }
        watcher.start()

        let started = Data(#"{"type":"event_msg","payload":{"type":"task_started"}}"#.utf8)
        try append(started.prefix(started.count / 2), to: file)
        usleep(80_000)
        try append(started.suffix(from: started.count / 2) + Data([0x0A]), to: file)
        wait(for: [sawRunning], timeout: 2)

        var waiting = Data(#"{"type":"response_item","payload":{"type":"function_call","name":"wait","call_id":"input"}}"#.utf8)
        waiting.append(0x0A)
        try waiting.write(to: file, options: .atomic)
        wait(for: [sawWaiting], timeout: 2)
        watcher.stop()

        XCTAssertTrue(states.contains(.running))
        XCTAssertTrue(states.contains(.waiting))
    }

    func testWatcherDiscardsOversizedPartialLineAndRecoversAtNextNewline() throws {
        let file = temporaryDirectory.appendingPathComponent("sessions/2026/07/21/oversized.jsonl")
        FileManager.default.createFile(atPath: file.path, contents: Data())

        let sawRunning = expectation(description: "parsed event after oversized line")
        let watcher = CodexSessionWatcher(
            codexHomeURL: temporaryDirectory,
            pollInterval: 0.02,
            maximumInitialReadBytes: 1_024,
            maximumReadBytesPerPoll: 32,
            maximumBufferedLineBytes: 64,
            reducer: ActivityReducer(staleInterval: 30)
        ) { state in
            if state == .running { sawRunning.fulfill() }
        }
        watcher.start()
        defer { watcher.stop() }

        try append(Data(repeating: 0x78, count: 256), to: file)
        XCTAssertTrue(waitUntil { watcher.cursorMetricsForTesting().fileCount == 1 })
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertLessThanOrEqual(watcher.cursorMetricsForTesting().maximumBufferedBytes, 64)

        var validLine = Data([0x0A])
        validLine.append(Data(#"{"type":"event_msg","payload":{"type":"task_started"}}"#.utf8))
        validLine.append(0x0A)
        try append(validLine, to: file)

        wait(for: [sawRunning], timeout: 2)
    }

    func testWatcherPrunesCursorWhenSessionFileDisappears() throws {
        let file = temporaryDirectory.appendingPathComponent("sessions/2026/07/21/deleted.jsonl")
        FileManager.default.createFile(atPath: file.path, contents: Data("partial".utf8))

        let watcher = CodexSessionWatcher(
            codexHomeURL: temporaryDirectory,
            pollInterval: 0.02,
            maximumBufferedLineBytes: 64
        ) { _ in }
        watcher.start()
        defer { watcher.stop() }

        XCTAssertTrue(waitUntil { watcher.cursorMetricsForTesting().fileCount == 1 })
        try FileManager.default.removeItem(at: file)
        XCTAssertTrue(waitUntil { watcher.cursorMetricsForTesting().fileCount == 0 })
    }

    func testWatcherRejectsSymlinkedSessionOutsideSessionsDirectory() throws {
        let outside = temporaryDirectory.appendingPathComponent("outside.jsonl")
        var event = Data(#"{"type":"event_msg","payload":{"type":"task_started"}}"#.utf8)
        event.append(0x0A)
        try event.write(to: outside)

        let link = temporaryDirectory.appendingPathComponent("sessions/2026/07/21/linked.jsonl")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)

        let didReadLink = expectation(description: "symlink is ignored")
        didReadLink.isInverted = true
        let watcher = CodexSessionWatcher(
            codexHomeURL: temporaryDirectory,
            pollInterval: 0.02
        ) { state in
            if state == .running { didReadLink.fulfill() }
        }
        watcher.start()
        defer { watcher.stop() }

        wait(for: [didReadLink], timeout: 0.25)
        XCTAssertEqual(watcher.cursorMetricsForTesting().fileCount, 0)
    }

    func testWatcherRejectsSymlinkedSessionsRoot() throws {
        let sessions = temporaryDirectory.appendingPathComponent("sessions", isDirectory: true)
        let target = temporaryDirectory.appendingPathComponent("sessions-target", isDirectory: true)
        try FileManager.default.moveItem(at: sessions, to: target)
        try FileManager.default.createSymbolicLink(at: sessions, withDestinationURL: target)

        let file = target.appendingPathComponent("2026/07/21/thread.jsonl")
        var event = Data(#"{"type":"event_msg","payload":{"type":"task_started"}}"#.utf8)
        event.append(0x0A)
        try event.write(to: file)

        let didReadRoot = expectation(description: "symlinked sessions root is ignored")
        didReadRoot.isInverted = true
        let watcher = CodexSessionWatcher(
            codexHomeURL: temporaryDirectory,
            pollInterval: 0.02
        ) { state in
            if state == .running { didReadRoot.fulfill() }
        }
        watcher.start()
        defer { watcher.stop() }

        wait(for: [didReadRoot], timeout: 0.25)
        XCTAssertEqual(watcher.cursorMetricsForTesting().fileCount, 0)
    }

    private func append<D: DataProtocol>(_ data: D, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(data))
    }

    private func waitUntil(timeout: TimeInterval = 1, condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        return condition()
    }
}
