import Foundation

public struct ThreadActivity: Equatable, Sendable {
    public var isActive = false
    public var pendingInputCallIDs = Set<String>()
    public var lastEventDate = Date.distantPast

    public init() {}
}

public struct ActivityReducer: Sendable {
    public var staleInterval: TimeInterval
    public var toolFailureDuration: TimeInterval
    public var abortFailureDuration: TimeInterval
    public var completionDuration: TimeInterval

    private var threads: [String: ThreadActivity] = [:]
    private var failureUntil = Date.distantPast
    private var completionUntil = Date.distantPast

    public init(
        staleInterval: TimeInterval = 6 * 60 * 60,
        toolFailureDuration: TimeInterval = 0.9,
        abortFailureDuration: TimeInterval = 2.5,
        completionDuration: TimeInterval = 1.8
    ) {
        self.staleInterval = staleInterval
        self.toolFailureDuration = toolFailureDuration
        self.abortFailureDuration = abortFailureDuration
        self.completionDuration = completionDuration
    }

    public mutating func ingest(_ event: CodexEvent) {
        var thread = threads[event.threadID] ?? ThreadActivity()
        thread.lastEventDate = max(thread.lastEventDate, event.timestamp)

        switch event.kind {
        case .taskStarted:
            thread.isActive = true
        case .taskCompleted:
            thread.isActive = false
            thread.pendingInputCallIDs.removeAll()
            completionUntil = max(completionUntil, event.timestamp.addingTimeInterval(completionDuration))
        case .turnAborted:
            thread.isActive = false
            thread.pendingInputCallIDs.removeAll()
            failureUntil = max(failureUntil, event.timestamp.addingTimeInterval(abortFailureDuration))
        case .toolFailed:
            failureUntil = max(failureUntil, event.timestamp.addingTimeInterval(toolFailureDuration))
        case let .inputRequested(callID):
            thread.isActive = true
            thread.pendingInputCallIDs.insert(callID)
        case let .inputResolved(callID):
            thread.pendingInputCallIDs.remove(callID)
        }

        threads[event.threadID] = thread
    }

    public mutating func currentState(at date: Date = Date()) -> AnimationState {
        for (id, thread) in threads where date.timeIntervalSince(thread.lastEventDate) > staleInterval {
            threads.removeValue(forKey: id)
        }

        if threads.values.contains(where: { $0.isActive && !$0.pendingInputCallIDs.isEmpty }) {
            return .waiting
        }
        if failureUntil > date {
            return .failed
        }
        if threads.values.contains(where: \.isActive) {
            return .running
        }
        if completionUntil > date {
            return .waving
        }
        return .idle
    }

    public var activities: [String: ThreadActivity] { threads }
}
