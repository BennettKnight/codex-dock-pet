import Foundation

public enum CodexPetSelectionFileLimits {
    public static let maximumDesktopStateBytes = 4 * 1_024 * 1_024
    public static let maximumConfigBytes = 1 * 1_024 * 1_024
}

public enum CodexPetSelection {
    public static func desktopAvatarID(
        at stateURL: URL,
        maximumBytes: Int = CodexPetSelectionFileLimits.maximumDesktopStateBytes
    ) -> String? {
        guard let data = boundedRegularFileData(at: stateURL, maximumBytes: maximumBytes) else {
            return nil
        }
        return desktopAvatarID(from: data)
    }

    public static func desktopAvatarID(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return findValue(named: "selected-avatar-id", in: object).flatMap(normalize)
    }

    public static func tuiPetID(
        at configURL: URL,
        maximumBytes: Int = CodexPetSelectionFileLimits.maximumConfigBytes
    ) -> String? {
        guard let data = boundedRegularFileData(at: configURL, maximumBytes: maximumBytes),
            let config = String(data: data, encoding: .utf8)
        else { return nil }
        return tuiPetID(from: config)
    }

    public static func tuiPetID(from config: String) -> String? {
        var section = ""
        for rawLine in config.split(whereSeparator: \Character.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                continue
            }
            guard section == "tui", line.hasPrefix("pet") else { continue }
            let pieces = line.split(separator: "=", maxSplits: 1)
            guard pieces.count == 2,
                pieces[0].trimmingCharacters(in: .whitespaces) == "pet"
            else { continue }
            var value = pieces[1].trimmingCharacters(in: .whitespaces)
            if let comment = value.firstIndex(of: "#") {
                value = String(value[..<comment]).trimmingCharacters(in: .whitespaces)
            }
            value = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            return normalize(value)
        }
        return nil
    }

    public static func normalize(_ value: String) -> String? {
        var id = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if id.hasPrefix("custom:") { id.removeFirst("custom:".count) }
        return id.isEmpty ? nil : id
    }

    private static func findValue(named key: String, in object: Any) -> String? {
        if let dictionary = object as? [String: Any] {
            if let value = dictionary[key] as? String { return value }
            for value in dictionary.values {
                if let match = findValue(named: key, in: value) { return match }
            }
        } else if let array = object as? [Any] {
            for value in array {
                if let match = findValue(named: key, in: value) { return match }
            }
        }
        return nil
    }

    private static func boundedRegularFileData(at url: URL, maximumBytes: Int) -> Data? {
        guard maximumBytes >= 0,
            maximumBytes < Int.max,
            let values = try? url.resourceValues(
                forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
            ),
            values.isRegularFile == true,
            values.isSymbolicLink != true,
            let fileSize = values.fileSize,
            fileSize >= 0,
            fileSize <= maximumBytes,
            let handle = try? FileHandle(forReadingFrom: url)
        else { return nil }
        defer { try? handle.close() }

        do {
            var result = Data()
            while result.count <= maximumBytes {
                let remainingCapacity = maximumBytes + 1 - result.count
                let readCount = min(remainingCapacity, 64 * 1_024)
                guard let chunk = try handle.read(upToCount: readCount), !chunk.isEmpty else { break }
                result.append(chunk)
            }
            return result.count <= maximumBytes ? result : nil
        } catch {
            return nil
        }
    }
}
