import Foundation

/// A made-up Mac, printed the way the command prints it, for pictures and tests. No real folder is in it.
enum Fixtures {
    static let home = "/Users/sam"
    static let gb: Double = 1_000_000_000
    static let disk = 994_662_584_320

    struct Scenario {
        /// What `home --kept` answers, or nil for "no kept result".
        var kept: [String]? = [Fixtures.result()]
        var scan: [String] = []
        /// The scan never ends.
        var scanHangs = false
        var clear: [String: [String]] = [:]
        var clearHangs = false
        /// What `home --kept` answers once something has been cleared.
        var after: [String]?
        var missing = false
    }

    /// Answers from a scenario instead of running anything.
    final class Fake: Runner, @unchecked Sendable {
        let scenario: Scenario
        private var cleared = false
        init(_ scenario: Scenario) { self.scenario = scenario }
        var path: String { scenario.missing ? "" : "/Users/sam/.local/bin/zreclaim" }

        private final class Job: Running, @unchecked Sendable {
            var isRunning = false
            func stop() { isRunning = false }
        }

        func start(_ args: [String], line: @escaping @Sendable (String) -> Void, done: @escaping @Sendable (Exit) -> Void) -> Running {
            let job = Job()
            var lines: [String] = [], status: Int32 = 0, ends = true
            switch args.first {
            case "-V": lines = ["zreclaim 1.3.0"]
            case "home" where args.contains("--kept"):
                if let kept = cleared ? scenario.after ?? scenario.kept : scenario.kept { lines = kept }
                else { lines = [Fixtures.json(["schema": 1, "ok": false, "code": "no-kept", "error": "home: no kept result"])]; status = 1 }
            case "home": lines = scenario.scan; ends = !scenario.scanHangs
            case "clear": cleared = true; lines = scenario.clear[args[1]] ?? []; ends = !scenario.clearHangs
                status = lines.last?.contains("\"ok\":false") == true ? 1 : 0
            default: status = 2
            }
            job.isRunning = !ends
            DispatchQueue.main.async {
                lines.forEach(line)
                if ends { done(Exit(status: status)) }
            }
            return job
        }
    }

    static func json(_ object: [String: Any]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }

    static func item(_ kind: String, _ id: String, _ gigabytes: Double, name: String? = nil, path: String? = nil, days: Double? = nil,
                     changed: String? = nil, inUse: String? = nil, clear: Bool = true) -> [String: Any] {
        ["id": id, "name": name ?? id, "path": path == "" ? NSNull() : (path ?? "\(home)/\(id)") as Any, "bytes": Int(gigabytes * gb),
         "last_used": days.map { Date().timeIntervalSince1970 - $0 * 86400 } as Any? ?? NSNull(),
         "changed": changed as Any? ?? NSNull(), "in_use": inUse as Any? ?? NSNull(),
         "command": clear ? "zreclaim clear \(kind) \(Words.quote(id))" : NSNull()]
    }

    static func kind(_ id: String, _ name: String, _ group: String, _ gigabytes: Double?, _ lost: String, items: [[String: Any]] = [],
                     clear: Bool = true, pick: Bool = false, bulk: Bool? = nil, to: String = "gone", tool: String? = nil, frees: String = "all",
                     note: String? = nil, total: Int? = nil) -> [String: Any] {
        let inUse = items.compactMap { $0["in_use"] as? String }.first
        let held = items.filter { $0["in_use"] is String }.reduce(0) { $0 + ($1["bytes"] as? Int ?? 0) }
        let bytes = gigabytes.map { Int($0 * gb) }
        let how: Any = clear ? ["command": "zreclaim clear \(id)", "tool": tool as Any? ?? NSNull(), "pick": pick,
                                "bulk": bulk ?? !pick, "to": to, "frees": frees] : NSNull()
        return ["id": id, "name": name, "owner": name, "group": group, "bytes": bytes as Any? ?? NSNull(),
                "bytes_clearable": clear ? max((bytes ?? 0) - held, 0) : 0, "lost": lost, "clear": how,
                "open": "\(home)/\(id)", "note": note as Any? ?? NSNull(), "in_use": inUse as Any? ?? NSNull(),
                "items": items, "items_total": total ?? items.count, "measured_at": Date().timeIntervalSince1970 - 7200]
    }

    static func kinds(noAccess: Bool = false) -> [[String: Any]] {
        let trash = kind("trash", "Trash", "dead", noAccess ? nil : 38.5, "What you threw away, for good", bulk: false, tool: "ztrash -y",
                         note: noAccess ? nil : "1002 items")
        let python = kind("python-cache", "Compiled Python, source gone", "dead", 4.2, "Nothing lost", items: [
            item("python-cache", "~/.cache/Python/tmp/agent-7f3a", 2.6, name: "/private/tmp/agent-7f3a/worktrees/payments-service-refactor/tools/codegen", clear: true),
            item("python-cache", "~/.cache/Python/tmp/scratch-91", 1.1, name: "/private/tmp/scratch-91", clear: true),
            item("python-cache", "~/.cache/Python/old-site", 0.5, name: "/Users/sam/Code/old-site", clear: true)])
        let uv = kind("uv", "uv cache", "comes_back", 12.3, "Slower next install", items: [
            item("uv", "cache", 12.3, name: "~/.cache/uv", inUse: "running node, python3.13, uv")], tool: "uv cache prune", frees: "part")
        let npm = kind("npm", "npm cache", "comes_back", 11.7, "Slower next install",
                       items: [item("npm", "cache", 11.7, name: "~/.npm/_cacache")], tool: "npm cache clean --force")
        let go = kind("go-build", "Go build cache", "comes_back", 7.8, "Slower next build",
                      items: [item("go-build", "cache", 7.8, name: "~/Library/Caches/go-build")], tool: "go clean -cache")
        let profiles = kind("browser-profiles", "Browser test profiles", "comes_back", 7.6, "Saved sign-ins",
                            items: (1...9).map { item("browser-profiles", "mcp-chrome-\($0)", Double(10 - $0) * 0.17, days: Double($0) * 3) }, pick: true, to: "trash")
        let brew = kind("homebrew", "Homebrew downloads", "comes_back", 3.0, "Old installed versions go too",
                        items: [item("homebrew", "cache", 3.0, name: "~/Library/Caches/Homebrew")], tool: "brew cleanup --prune=all")
        let build = kind("build-output", "Build folders", "comes_back", 2.7, "Slower next build", items: (1...190).map { i in
            item("build-output", "~/Code/project-\(i)/dist", Double(200 - i) / 9000, days: Double(i))
        }, total: 286)
        let ollama = kind("ollama", "Ollama models", "download_again", 67.2, "Download again", items: [
            item("ollama", "gemma4:26b", 17, path: "", changed: "6 months ago"), item("ollama", "qwen3.6:35b", 24, path: "", changed: "3 weeks ago"),
            item("ollama", "llama4:8b", 4.9, path: "", changed: "2 days ago", inUse: "loaded in Ollama"),
            item("ollama", "nomic-embed-text:latest", 0.27, path: "", changed: "5 months ago")], pick: true, tool: "ollama rm")
        let hf = kind("huggingface", "Hugging Face models", "download_again", 49.8, "Download again", items: [
            item("huggingface", "black-forest-labs/FLUX.1-schnell", 31.2, changed: "2026-08-02"),
            item("huggingface", "openai/whisper-large-v3-turbo", 1.6, changed: "2026-11-14")], pick: true, to: "trash")
        let steam = kind("steam", "Steam games", "download_again", 28.8, "Download again",
                         items: [item("steam", "Baldurs Gate 3", 21.4, days: 40, clear: false)], clear: false)
        let emulators = kind("android-emulators", "Android emulators", "download_again", 14.3, "Apps and data on them",
                             items: [item("android-emulators", "Pixel_9_API_36", 9.8, days: 12)], pick: true, to: "trash")
        let installers = kind("installers", "Installers already installed", "download_again", 0.4, "Download again", items: [
            item("installers", "Some-Editor-With-A-Very-Long-Product-Name-arm64-universal-installer-4.12.0-beta.3.dmg", 0.4, days: 90)],
                              pick: true, to: "trash")
        let chats = kind("claude-transcripts", "Claude transcripts", "only_copy", 49.3, "Gone for good",
                         items: [item("claude-transcripts", "-Users-sam-Code-app", 1.9, days: 1, clear: false)], clear: false)
        let other = kind("other", "Largest folders with no rule", "not_known", 120, "Depends on the folder", items: [
            item("other", "~/Movies", 31.5, clear: false), item("other", "~/Code/local-models", 17.7, clear: false),
            item("other", "~/Library/Application Support/Claude", 12.8, clear: false)], clear: false)
        return [trash, python, uv, npm, go, profiles, brew, build, ollama, hf, steam, emulators, installers, chats, other]
    }

    static let groups: [(String, String)] = [("dead", "Dead"), ("comes_back", "Comes back"), ("download_again", "Download again"),
                                             ("only_copy", "Only copy"), ("not_known", "Not known")]

    static func result(_ kinds: [[String: Any]] = Fixtures.kinds(), unseen: Int = 0, free: Double = 322.7, age: Double = 7200, by: String = "Space") -> String {
        let named: [[String: Any]] = groups.map { g in
            ["id": g.0, "name": g.1, "bytes": kinds.filter { $0["group"] as? String == g.0 }.reduce(0) { $0 + ($1["bytes"] as? Int ?? 0) }]
        }
        let places: [[String: Any]] = (0..<unseen).map { ["path": "\(home)/Library/Place\($0)", "folders": 3] }
        return json(["schema": 1, "type": "result", "scanned_at": Date().timeIntervalSince1970 - age, "home": home, "by": by,
                     "free_bytes": Int(free * gb), "disk_bytes": disk, "groups": named, "kinds": kinds, "unseen": places, "errors": [Any]()])
    }

    static func start(free: Double = 322.7) -> String {
        json(["schema": 1, "type": "start", "home": home, "by": "Space", "scanned_at": Date().timeIntervalSince1970,
              "free_bytes": Int(free * gb), "disk_bytes": disk, "groups": groups.map { ["id": $0.0, "name": $0.1] }])
    }

    static func kindLine(_ kind: [String: Any]) -> String { json(["schema": 1, "type": "kind", "kind": kind]) }

    static func cleared(_ kind: String, done: [String], freed: Double, trashed: Double = 0, to: String = "gone",
                        refused: [[String: String]] = [], failed: [[String: String]] = []) -> String {
        json(["schema": 1, "type": "cleared", "ok": refused.isEmpty && failed.isEmpty, "kind": kind, "dry_run": false,
              "command": NSNull(), "to": to, "planned": done.map { ["id": $0, "bytes": 1] }, "refused": refused, "done": done,
              "failed": failed, "freed_bytes": Int(freed * gb), "trashed_bytes": Int(trashed * gb), "free_before": Int(322.7 * gb),
              "free_bytes": Int((322.7 + freed) * gb)])
    }
}
