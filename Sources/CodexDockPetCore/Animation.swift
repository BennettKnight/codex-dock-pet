import Foundation

public enum AnimationState: String, CaseIterable, Identifiable, Codable, Sendable {
    case idle
    case runningRight = "running-right"
    case runningLeft = "running-left"
    case waving
    case jumping
    case failed
    case waiting
    case running
    case review

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .idle: "Idle"
        case .runningRight: "Run Right"
        case .runningLeft: "Run Left"
        case .waving: "Wave"
        case .jumping: "Jump"
        case .failed: "Failed"
        case .waiting: "Waiting"
        case .running: "Working"
        case .review: "Review"
        }
    }

    public var rowIndex: Int {
        switch self {
        case .idle: 0
        case .runningRight: 1
        case .runningLeft: 2
        case .waving: 3
        case .jumping: 4
        case .failed: 5
        case .waiting: 6
        case .running: 7
        case .review: 8
        }
    }
}

public struct AnimationFrame: Equatable, Sendable {
    public let rowIndex: Int
    public let columnIndex: Int
    public let frameDurationMs: Int

    public init(rowIndex: Int, columnIndex: Int, frameDurationMs: Int) {
        self.rowIndex = rowIndex
        self.columnIndex = columnIndex
        self.frameDurationMs = frameDurationMs
    }
}

public enum AnimationTimeline {
    public static func frames(for state: AnimationState, reducedMotion: Bool = false) -> [AnimationFrame] {
        let frames = baseFrames(for: state)
        return reducedMotion ? Array(frames.prefix(1)) : frames
    }

    public static func baseFrames(for state: AnimationState) -> [AnimationFrame] {
        switch state {
        case .idle:
            return make(row: state.rowIndex, durations: [280, 110, 110, 140, 140, 320])
        case .runningRight, .runningLeft:
            return repeated(row: state.rowIndex, count: 8, duration: 120, finalDuration: 220)
        case .waving:
            return repeated(row: state.rowIndex, count: 4, duration: 140, finalDuration: 280)
        case .jumping:
            return repeated(row: state.rowIndex, count: 5, duration: 140, finalDuration: 280)
        case .failed:
            return repeated(row: state.rowIndex, count: 8, duration: 140, finalDuration: 240)
        case .waiting:
            return repeated(row: state.rowIndex, count: 6, duration: 150, finalDuration: 260)
        case .running:
            return repeated(row: state.rowIndex, count: 6, duration: 120, finalDuration: 220)
        case .review:
            return repeated(row: state.rowIndex, count: 6, duration: 150, finalDuration: 280)
        }
    }

    public static func loopDuration(for state: AnimationState) -> TimeInterval {
        TimeInterval(baseFrames(for: state).reduce(0) { $0 + $1.frameDurationMs }) / 1_000
    }

    private static func repeated(row: Int, count: Int, duration: Int, finalDuration: Int) -> [AnimationFrame] {
        (0..<count).map {
            AnimationFrame(
                rowIndex: row,
                columnIndex: $0,
                frameDurationMs: $0 == count - 1 ? finalDuration : duration
            )
        }
    }

    private static func make(row: Int, durations: [Int]) -> [AnimationFrame] {
        durations.enumerated().map {
            AnimationFrame(rowIndex: row, columnIndex: $0.offset, frameDurationMs: $0.element)
        }
    }
}
