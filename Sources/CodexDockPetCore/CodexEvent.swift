import Foundation

public struct CodexEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case taskStarted
        case taskCompleted
        case turnAborted
        case toolFailed
        case inputRequested(callID: String)
        case inputResolved(callID: String)
    }

    public let threadID: String
    public let timestamp: Date
    public let kind: Kind

    public init(threadID: String, timestamp: Date, kind: Kind) {
        self.threadID = threadID
        self.timestamp = timestamp
        self.kind = kind
    }
}

public enum CodexEventParser {
    private struct Record: Decodable {
        let timestamp: String?
        let type: String
        let payload: Payload
    }

    private struct Payload: Decodable {
        let type: String?
        let status: String?
        let name: String?
        let callID: String?
        let id: String?

        private enum CodingKeys: String, CodingKey {
            case type
            case status
            case name
            case callID = "call_id"
            case id
        }
    }

    public static func parse(line: Data, threadID: String, fallbackDate: Date = Date()) -> CodexEvent? {
        guard let record = try? JSONDecoder().decode(Record.self, from: line) else { return nil }

        let timestamp = parseTimestamp(record.timestamp) ?? fallbackDate
        let payload = record.payload

        if record.type == "event_msg" {
            switch payload.type {
            case "task_started":
                return CodexEvent(threadID: threadID, timestamp: timestamp, kind: .taskStarted)
            case "task_complete":
                return CodexEvent(threadID: threadID, timestamp: timestamp, kind: .taskCompleted)
            case "turn_aborted":
                return CodexEvent(threadID: threadID, timestamp: timestamp, kind: .turnAborted)
            default:
                if payload.type?.hasSuffix("_end") == true, payload.status == "failed" {
                    return CodexEvent(threadID: threadID, timestamp: timestamp, kind: .toolFailed)
                }
            }
        }

        if record.type == "response_item", payload.type == "function_call" {
            if payload.name == "request_user_input" || payload.name == "wait" {
                let callID = payload.callID ?? payload.id ?? "pending-input"
                return CodexEvent(threadID: threadID, timestamp: timestamp, kind: .inputRequested(callID: callID))
            }
        }

        if record.type == "response_item", payload.type == "function_call_output" {
            if let callID = payload.callID ?? payload.id {
                return CodexEvent(threadID: threadID, timestamp: timestamp, kind: .inputResolved(callID: callID))
            }
        }

        return nil
    }

    private static func parseTimestamp(_ value: String?) -> Date? {
        guard let value else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        return ISO8601DateFormatter().date(from: value)
    }
}
