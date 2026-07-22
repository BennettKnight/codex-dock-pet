import Foundation

public final class CodexSessionWatcher {
    public typealias StateHandler = (AnimationState) -> Void

    private struct Cursor {
        var offset: UInt64
        var buffer = Data()
        var discardLeadingPartialLine: Bool
        var fileIdentifier: UInt64?
    }

    private let sessionsDirectoryURL: URL
    private let queue = DispatchQueue(label: "com.bennettknight.CodexDockPet.session-watcher", qos: .utility)
    private let handler: StateHandler
    private let fileManager: FileManager
    private let maximumInitialReadBytes: UInt64
    private let maximumReadBytesPerPoll: Int
    private let maximumBufferedLineBytes: Int
    private var timer: DispatchSourceTimer?
    private var cursors: [URL: Cursor] = [:]
    private var reducer: ActivityReducer
    private var lastDeliveredState: AnimationState?

    public init(
        codexHomeURL: URL = PetPackageLoader.defaultCodexHomeURL(),
        pollInterval: TimeInterval = 0.75,
        maximumInitialReadBytes: UInt64 = 1_048_576,
        maximumReadBytesPerPoll: Int = 1_048_576,
        maximumBufferedLineBytes: Int = 1_048_576,
        reducer: ActivityReducer = ActivityReducer(),
        fileManager: FileManager = .default,
        handler: @escaping StateHandler
    ) {
        sessionsDirectoryURL =
            codexHomeURL
            .appendingPathComponent("sessions", isDirectory: true)
            .standardizedFileURL
        self.maximumInitialReadBytes = maximumInitialReadBytes
        self.maximumReadBytesPerPoll = max(maximumReadBytesPerPoll, 1)
        self.maximumBufferedLineBytes = max(maximumBufferedLineBytes, 1)
        self.reducer = reducer
        self.fileManager = fileManager
        self.handler = handler

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: pollInterval, leeway: .milliseconds(150))
        timer.setEventHandler { [weak self] in self?.poll() }
        self.timer = timer
    }

    deinit {
        timer?.setEventHandler {}
        timer?.cancel()
    }

    public func start() {
        queue.async { [weak self] in
            guard let self, let timer = self.timer else { return }
            timer.resume()
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self, let timer = self.timer else { return }
            timer.setEventHandler {}
            timer.cancel()
            self.timer = nil
        }
    }

    private func poll() {
        let files = discoverSessionFiles()
        let discoveredFiles = Set(files)
        let staleFiles = cursors.keys.filter { !discoveredFiles.contains($0) }
        for fileURL in staleFiles {
            cursors.removeValue(forKey: fileURL)
        }

        for fileURL in files {
            readNewData(from: fileURL)
        }

        let state = reducer.currentState()
        guard state != lastDeliveredState else { return }
        lastDeliveredState = state
        DispatchQueue.main.async { [handler] in handler(state) }
    }

    private func discoverSessionFiles() -> [URL] {
        guard let resolvedSessionsDirectoryURL = validatedSessionsDirectoryURL() else {
            return []
        }
        guard
            let enumerator = fileManager.enumerator(
                at: resolvedSessionsDirectoryURL,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )
        else { return [] }

        var files: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                values.isRegularFile == true,
                values.isSymbolicLink != true
            else { continue }

            let resolvedURL = url.resolvingSymlinksInPath().standardizedFileURL
            guard Self.contains(resolvedURL, inside: resolvedSessionsDirectoryURL) else { continue }
            files.append(resolvedURL)
        }
        return files.sorted { $0.path < $1.path }
    }

    private func readNewData(from fileURL: URL) {
        guard let resolvedSessionsDirectoryURL = validatedSessionsDirectoryURL() else {
            cursors.removeValue(forKey: fileURL)
            return
        }
        let resolvedURL = fileURL.resolvingSymlinksInPath().standardizedFileURL
        guard resolvedURL == fileURL.standardizedFileURL,
            Self.contains(resolvedURL, inside: resolvedSessionsDirectoryURL),
            let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
            attributes[.type] as? FileAttributeType == .typeRegular,
            let sizeNumber = attributes[.size] as? NSNumber
        else {
            cursors.removeValue(forKey: fileURL)
            return
        }

        let size = sizeNumber.uint64Value
        let fileIdentifier = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        var cursor = cursors[fileURL] ?? initialCursor(forFileSize: size, fileIdentifier: fileIdentifier)
        if size < cursor.offset || (cursor.fileIdentifier != nil && cursor.fileIdentifier != fileIdentifier) {
            cursor = Cursor(offset: 0, discardLeadingPartialLine: false, fileIdentifier: fileIdentifier)
        }
        guard size > cursor.offset else {
            cursors[fileURL] = cursor
            return
        }

        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return }
        defer { try? handle.close() }

        do {
            try handle.seek(toOffset: cursor.offset)
            let unreadBytes = size - cursor.offset
            let readCount = Int(min(unreadBytes, UInt64(maximumReadBytesPerPoll)))
            guard let data = try handle.read(upToCount: readCount), !data.isEmpty else {
                cursors[fileURL] = cursor
                return
            }
            cursor.offset += UInt64(data.count)
            cursor.buffer.append(data)
            consumeLines(in: &cursor, threadID: fileURL.deletingPathExtension().lastPathComponent)
            cursors[fileURL] = cursor
        } catch {
            return
        }
    }

    private func initialCursor(forFileSize size: UInt64, fileIdentifier: UInt64?) -> Cursor {
        let offset = size > maximumInitialReadBytes ? size - maximumInitialReadBytes : 0
        return Cursor(
            offset: offset,
            discardLeadingPartialLine: offset > 0,
            fileIdentifier: fileIdentifier
        )
    }

    private func consumeLines(in cursor: inout Cursor, threadID: String) {
        var lineStart = cursor.buffer.startIndex
        var consumedThrough = cursor.buffer.startIndex

        for index in cursor.buffer.indices where cursor.buffer[index] == 0x0A {
            let line = cursor.buffer.subdata(in: lineStart..<index)
            lineStart = cursor.buffer.index(after: index)
            consumedThrough = lineStart

            if cursor.discardLeadingPartialLine {
                cursor.discardLeadingPartialLine = false
                continue
            }
            guard !line.isEmpty,
                line.count <= maximumBufferedLineBytes,
                let event = CodexEventParser.parse(line: line, threadID: threadID)
            else { continue }
            reducer.ingest(event)
        }

        if consumedThrough > cursor.buffer.startIndex {
            cursor.buffer.removeSubrange(cursor.buffer.startIndex..<consumedThrough)
        }

        if cursor.discardLeadingPartialLine {
            // The cursor began in the middle of a line, or an oversized partial
            // line was already discarded. Do not retain its transcript bytes
            // while waiting for the terminating newline.
            cursor.buffer.removeAll(keepingCapacity: false)
        } else if cursor.buffer.count > maximumBufferedLineBytes {
            // A JSONL record without a newline must not grow memory without
            // bound. Drop it and ignore bytes until its eventual newline.
            cursor.buffer.removeAll(keepingCapacity: false)
            cursor.discardLeadingPartialLine = true
        }
    }

    private func validatedSessionsDirectoryURL() -> URL? {
        guard
            let values = try? sessionsDirectoryURL.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            ),
            values.isDirectory == true,
            values.isSymbolicLink != true
        else { return nil }
        return sessionsDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
    }

    private static func contains(_ candidate: URL, inside directory: URL) -> Bool {
        let directoryPath = directory.standardizedFileURL.path
        let candidatePath = candidate.standardizedFileURL.path
        let prefix = directoryPath.hasSuffix("/") ? directoryPath : directoryPath + "/"
        return candidatePath.hasPrefix(prefix)
    }

    func cursorMetricsForTesting() -> (fileCount: Int, maximumBufferedBytes: Int) {
        queue.sync {
            (cursors.count, cursors.values.map(\.buffer.count).max() ?? 0)
        }
    }
}
