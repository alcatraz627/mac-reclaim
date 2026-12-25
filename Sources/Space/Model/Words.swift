import Foundation

/// Figures and times as the terminal writes them, so the two never disagree.
enum Words {
    /// The same arithmetic as `zreclaim home`: 1000 to the unit, as Finder and Storage settings count,
    /// one decimal. The terminal writes "38.5G" where this writes "38.5 GB".
    static func bytes(_ n: Int64?) -> String {
        guard let n else { return "?" }
        for (unit, size) in [("GB", Int64(1_000_000_000)), ("MB", 1_000_000), ("KB", 1_000)] where n >= size {
            return String(format: "%.1f \(unit)", Double(n) / Double(size))
        }
        return "\(n) B"
    }

    /// How long, in whole words: "3 months", "21 days", "2 hours".
    static func span(_ seconds: Double) -> String {
        func say(_ size: Double, _ one: String) -> String { count(Int(seconds / size), one) }
        if seconds < 3600 { return say(60, "minute") }
        if seconds < 48 * 3600 { return say(3600, "hour") }
        if seconds < 60 * 86400 { return say(86400, "day") }
        return seconds < 730 * 86400 ? say(30.44 * 86400, "month") : say(365.25 * 86400, "year")
    }
    /// For where recency matters. The exact time goes in a tooltip.
    static func ago(_ epoch: Double, now: Date = Date()) -> String {
        let age = now.timeIntervalSince1970 - epoch
        return age < 60 ? "just now" : span(age) + " ago"
    }

    static func exact(_ epoch: Double) -> String {
        Date(timeIntervalSince1970: epoch).formatted(date: .abbreviated, time: .shortened)
    }

    /// The command's own quoting (`quote` in home.py), so a copied line pastes as written.
    static func quote(_ text: String) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_@%+=:,./-")
        if !text.isEmpty, text.unicodeScalars.allSatisfy(plain.contains) { return text }
        return "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The words of a command line written by `quote`. Nothing is run or expanded.
    static func split(_ line: String) -> [String] {
        var words: [String] = [], word = "", open = false, quoted = false, bare = false
        for c in line {
            if quoted { if c == "'" { quoted = false } else { word.append(c) }; continue }
            if bare { word.append(c); bare = false; continue }
            switch c {
            case "'": quoted = true; open = true
            case "\\": bare = true; open = true
            case " ": if open { words.append(word); word = ""; open = false }
            default: word.append(c); open = true
            }
        }
        return open ? words + [word] : words
    }

    /// Room as a person says it: three figures at most.
    static func room(_ n: Int64) -> String {
        let gb = Double(n) / 1e9
        return gb >= 99.95 ? String(format: "%.0f GB", gb) : bytes(n)
    }

    /// A path under the home folder, written from "~".
    static func short(_ path: String, home: String) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// A refusal without the verb the terminal puts in front of it.
    static func said(_ error: String) -> String {
        for verb in ["home", "clear", "look", "trash", "put-back", "empty"] where error.hasPrefix(verb + ": ") {
            let rest = error.dropFirst(verb.count + 2)
            return rest.prefix(1).uppercased() + rest.dropFirst()
        }
        return error
    }

    /// "uv", "uv and java", "uv, java and 2 more".
    static func list(_ names: [String]) -> String {
        if names.count < 3 { return names.joined(separator: " and ") }
        return "\(names[0]), \(names[1]) and \(names.count - 2) more"
    }

    static func count(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n) \(n == 1 ? one : many ?? one + "s")"
    }
}
