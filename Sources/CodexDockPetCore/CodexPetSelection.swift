import Foundation

public enum CodexPetSelection {
    public static func desktopAvatarID(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return findValue(named: "selected-avatar-id", in: object).flatMap(normalize)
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
}
