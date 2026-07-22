import Foundation
import XCTest

@testable import CodexDockPetCore

final class CodexEventParserTests: XCTestCase {
    func testParsesLifecycleEventsWithoutRetainingText() throws {
        let line = Data(
            #"{"timestamp":"2026-07-21T20:00:00.000Z","type":"event_msg","payload":{"type":"task_started","private_prompt":"do not retain me"}}"#
                .utf8)
        let event = try XCTUnwrap(CodexEventParser.parse(line: line, threadID: "thread"))

        XCTAssertEqual(event.threadID, "thread")
        XCTAssertEqual(event.kind, .taskStarted)
        XCTAssertFalse(String(describing: event).contains("do not retain me"))
    }

    func testParsesInputRequestAndResolution() throws {
        let request = Data(
            #"{"type":"response_item","payload":{"type":"function_call","name":"request_user_input","call_id":"call-1","arguments":"secret"}}"#
                .utf8)
        let output = Data(#"{"type":"response_item","payload":{"type":"function_call_output","call_id":"call-1","output":"secret"}}"#.utf8)

        XCTAssertEqual(
            CodexEventParser.parse(line: request, threadID: "thread")?.kind,
            .inputRequested(callID: "call-1")
        )
        XCTAssertEqual(
            CodexEventParser.parse(line: output, threadID: "thread")?.kind,
            .inputResolved(callID: "call-1")
        )
    }

    func testIgnoresMessagesAndMalformedJSON() {
        let message = Data(#"{"type":"response_item","payload":{"type":"message","content":"private"}}"#.utf8)
        XCTAssertNil(CodexEventParser.parse(line: message, threadID: "thread"))
        XCTAssertNil(CodexEventParser.parse(line: Data("not-json".utf8), threadID: "thread"))
    }
}
