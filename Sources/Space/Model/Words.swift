import Foundation

/// Figures and times as the terminal writes them, so the two never disagree.
enum Words {
    /// The same arithmetic as `zreclaim home`: 1024 to the unit, one decimal. The terminal writes
    /// "38.5G" where this writes "38.5 GB". macOS's own Storage screen counts in 1000s and reads higher.
    static func bytes(_ n: Int64?) -> String {
        guard let n else { return "?" }
        for (unit, size) in [("GB", Int64(1) << 30), ("MB", 1 << 20), ("KB", 1 << 10)] where n >= size {
            return String(format: "%.1f \(unit)", Double(n) / Double(size))
        }
        return "\(n) B"
    }

    /// Short, for where recency matters. The exact time goes in a tooltip.
    static func ago(_ epoch: Double, now: Date = Date()) -> String {
        let age = max(now.timeIntervalSince1970 - epoch, 0)
        if age < 60 { return "just now" }
        if age < 3600 { return "\(Int(age / 60))m ago" }
        if age < 48 * 3600 { return "\(Int(age / 3600))h ago" }
        if age < 60 * 86400 { return "\(Int(age / 86400))d ago" }
        if age < 730 * 86400 { return "\(Int(age / (30 * 86400)))mo ago" }
        return "\(Int(age / (365 * 86400)))y ago"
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

    /// A path under the home folder, written from "~".
    static func short(_ path: String, home: String) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    static func count(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n) \(n == 1 ? one : many ?? one + "s")"
    }
}
