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
        /// What `look` answers for a folder, by its path. Any other folder is empty.
        var looks: [String: String] = Fixtures.looks
        var lookHangs = false
        var trashed: [[String: Any]] = []
        var history: [[String: Any]] = []
        /// The whole answer of `put-back` or `empty`, when a test wants another one.
        var answers: [String: String] = [:]
        var missing = false
    }

    /// Answers from a scenario instead of running anything.
    final class Fake: Runner, @unchecked Sendable {
        var scenario: Scenario
        private var cleared = false
        /// Jobs asked to stop, by their first word.
        var stopped: [String] = []
        private var moved: [[String: Any]] = []
        var runs: [[String]] = []
        init(_ scenario: Scenario) { self.scenario = scenario }
        var path: String { scenario.missing ? "" : "/Users/sam/.local/bin/zreclaim" }

        private final class Job: Running, @unchecked Sendable {
            var isRunning = false
            var told: () -> Void = {}
            func stop() { isRunning = false; told() }
        }

        func start(_ args: [String], line: @escaping @Sendable (String) -> Void, done: @escaping @Sendable (Exit) -> Void) -> Running {
            runs.append(args)
            let job = Job(), verb = args[0]
            job.told = { [weak self] in self?.stopped.append(verb) }
            var lines: [String] = [], status: Int32 = 0, ends = true
            switch args.first {
            case "-V": lines = ["zreclaim 1.5.0"]
            case "home" where args.contains("--kept"):
                if let kept = cleared ? scenario.after ?? scenario.kept : scenario.kept { lines = kept }
                else { lines = [Fixtures.json(["schema": 1, "ok": false, "code": "no-kept", "error": "home: no kept result"])]; status = 1 }
            case "home": lines = scenario.scan; ends = !scenario.scanHangs
            case "clear": cleared = true; lines = scenario.clear[args[1]] ?? []; ends = !scenario.clearHangs
                status = lines.last?.contains("\"ok\":false") == true ? 1 : 0
            case "look":
                let path = args.last!
                lines = [scenario.looks[path] ?? Fixtures.looked(path, [])]; ends = !scenario.lookHangs
                status = lines[0].contains("\"ok\":false") ? 1 : 0
            case "trash":
                let paths = Array(args.drop { $0 != "--" }.dropFirst())
                for p in paths { moved.append(Fixtures.waiting(p, 5, id: "t\(moved.count + 1)")) }
                lines = [Fixtures.json(["schema": 1, "type": "moved", "ok": true, "dry_run": false, "planned": [Any](), "refused": [Any](), "failed": [Any](),
                                        "done": paths.enumerated().map { ["id": "t\($0 + 1)", "path": $1, "bytes": 5_000_000_000, "gives_back": 5_000_000_000] },
                                        "bytes": 0, "gives_back": 0])]
            case "trashed":
                let all = scenario.trashed + moved
                lines = [Fixtures.json(["schema": 1, "type": "trashed", "items": all, "bytes": 0, "gives_back": 0])]
            case "history": lines = [Fixtures.json(["schema": 1, "type": "history", "entries": scenario.history])]
            case "put-back", "empty":
                let ids = args.dropFirst().filter { !$0.hasPrefix("-") }
                moved.removeAll { ids.contains($0["id"] as! String) }
                lines = [scenario.answers[args[0]] ?? (args[0] == "empty"
                    ? Fixtures.json(["schema": 1, "type": "emptied", "ok": true, "refused": [Any](), "freed_bytes": 5_000_000_000, "free_bytes": Int(327.7 * Fixtures.gb)])
                    : Fixtures.json(["schema": 1, "type": "put-back", "ok": true, "refused": [Any](), "done": ids.map { ["id": $0, "path": "/x"] }]))]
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
                     changed: String? = nil, inUse: String? = nil, held: [String] = [], clear: Bool = true, gives: Double? = nil) -> [String: Any] {
        ["id": id, "name": name ?? id, "path": path == "" ? NSNull() : (path ?? "\(home)/\(id)") as Any, "bytes": Int(gigabytes * gb),
         "last_used": days.map { Date().timeIntervalSince1970 - $0 * 86400 } as Any? ?? NSNull(),
         "changed": changed as Any? ?? NSNull(), "in_use": inUse as Any? ?? NSNull(), "held_by": held, "gives_back": Int((gives ?? gigabytes) * gb),
         "command": clear ? "zreclaim clear \(kind) \(Words.quote(id))" : NSNull()]
    }

    static func kind(_ id: String, _ name: String, _ group: String, _ gigabytes: Double?, _ lost: String, items: [[String: Any]] = [],
                     clear: Bool = true, pick: Bool = false, bulk: Bool? = nil, to: String = "gone", tool: String? = nil, frees: String = "all",
                     note: String? = nil, total: Int? = nil, gives: Double? = nil) -> [String: Any] {
        let inUse = items.compactMap { $0["in_use"] as? String }.first
        let held = items.filter { $0["in_use"] is String }.reduce(0) { $0 + ($1["bytes"] as? Int ?? 0) }
        let bytes = gigabytes.map { Int($0 * gb) }
        let how: Any = clear ? ["command": "zreclaim clear \(id)", "tool": tool as Any? ?? NSNull(), "pick": pick,
                                "bulk": bulk ?? !pick, "to": to, "frees": frees] : NSNull()
        return ["id": id, "name": name, "owner": name, "group": group, "bytes": bytes as Any? ?? NSNull(),
                "bytes_clearable": clear ? max((bytes ?? 0) - held, 0) : 0,
                "gives_back": gives.map { Int($0 * gb) } ?? bytes as Any? ?? NSNull(),
                "gives_back_clearable": clear ? (gives.map { Int($0 * gb) } ?? max((bytes ?? 0) - held, 0)) : 0, "lost": lost, "clear": how,
                "open": "\(home)/\(id)", "note": note as Any? ?? NSNull(), "in_use": inUse as Any? ?? NSNull(),
                "items": items, "items_total": total ?? items.count, "measured_at": Date().timeIntervalSince1970 - 7200]
    }

    static func kinds(noAccess: Bool = false) -> [[String: Any]] {
        let trash = kind("trash", "Trash", "dead", noAccess ? nil : 38.5, "What you threw away, for good", bulk: false, tool: "ztrash -y",
                         note: noAccess ? nil : "1002 items", gives: noAccess ? nil : 3.0)
        let python = kind("python-cache", "Compiled Python, source gone", "dead", 4.2, "Nothing lost", items: [
            item("python-cache", "~/.cache/Python/tmp/agent-7f3a", 2.6, name: "/private/tmp/agent-7f3a/worktrees/payments-service-refactor/tools/codegen", clear: true),
            item("python-cache", "~/.cache/Python/tmp/scratch-91", 1.1, name: "/private/tmp/scratch-91", clear: true),
            item("python-cache", "~/.cache/Python/old-site", 0.5, name: "/Users/sam/Code/old-site", clear: true)])
        let uv = kind("uv", "uv cache", "comes_back", 12.3, "Slower next install", items: [
            item("uv", "cache", 12.3, name: "~/.cache/uv", inUse: "running node, python3.13, uv", held: ["python3.13", "uv"])], tool: "uv cache prune", frees: "part")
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
            item("ollama", "gemma4:26b", 17, path: "", days: 183, changed: "6 months ago"), item("ollama", "qwen3.6:35b", 24, path: "", days: 21, changed: "3 weeks ago"),
            item("ollama", "llama4:8b", 4.9, path: "", days: 2, changed: "2 days ago", inUse: "loaded in Ollama", held: ["Ollama"]),
            item("ollama", "nomic-embed-text:latest", 0.27, path: "", days: 150, changed: "5 months ago")], pick: true, tool: "ollama rm")
        let hf = kind("huggingface", "Hugging Face models", "download_again", 49.8, "Download again", items: [
            item("huggingface", "black-forest-labs/FLUX.1-schnell", 31.2, days: 146, changed: "2026-08-02"),
            item("huggingface", "openai/whisper-large-v3-turbo", 1.6, days: 42, changed: "2026-11-14")], pick: true, to: "trash")
        let steam = kind("steam", "Steam games", "download_again", 28.8, "Download again", items: [
            item("steam", "Baldurs Gate 3", 21.4, days: 140, clear: false), item("steam", "Factorio", 7.4, days: 12, clear: false)], clear: false)
        let emulators = kind("android-emulators", "Android emulators", "download_again", 14.3, "Apps and data on them",
                             items: [item("android-emulators", "Pixel_9_API_36", 9.8, days: 12)], pick: true, to: "trash")
        let installers = kind("installers", "Installers already installed", "download_again", 0.4, "Download again", items: [
            item("installers", "Some-Editor-With-A-Very-Long-Product-Name-arm64-universal-installer-4.12.0-beta.3.dmg", 0.4, days: 90)],
                              pick: true, to: "trash")
        let chats = kind("claude-transcripts", "Claude transcripts", "only_copy", 49.3, "Gone for good",
                         items: [item("claude-transcripts", "-Users-sam-Code-app", 1.9, days: 1, clear: false)], clear: false)
        let other = kind("other", "Largest folders with no rule", "not_known", 120, "Depends on the folder", items: [
            item("other", "~/Movies", 31.5, path: "\(home)/Movies", days: 3, clear: false), item("other", "~/Code/local-models", 17.7, path: "\(home)/Code/local-models", days: 2, clear: false),
            item("other", "~/Library/Application Support/Claude", 12.8, path: "\(home)/Library/Application Support/Claude", days: 0.1, clear: false)], clear: false)
        return [trash, python, uv, npm, go, profiles, brew, build, ollama, hf, steam, emulators, installers, chats, other]
    }

    static let groups: [(String, String)] = [("dead", "Dead"), ("comes_back", "Comes back"), ("download_again", "Download again"),
                                             ("only_copy", "Only copy"), ("not_known", "Not known")]

    static func result(_ kinds: [[String: Any]] = Fixtures.kinds(), unseen: Int = 0, free: Double = 322.7, age: Double = 7200, by: String = "mac-reclaim") -> String {
        let named: [[String: Any]] = groups.map { g in
            ["id": g.0, "name": g.1, "bytes": kinds.filter { $0["group"] as? String == g.0 }.reduce(0) { $0 + ($1["bytes"] as? Int ?? 0) }]
        }
        let places: [[String: Any]] = (0..<unseen).map { ["path": "\(home)/Library/Place\($0)", "folders": 3] }
        return json(["schema": 1, "type": "result", "scanned_at": Date().timeIntervalSince1970 - age, "home": home, "by": by,
                     "free_bytes": Int(free * gb), "disk_bytes": disk, "groups": named, "kinds": kinds, "unseen": places, "errors": [Any]()])
    }

    // MARK: Looking inside, the Trash, and what was cleared

    static func entry(_ path: String, _ gigabytes: Double, folder: Bool = false, days: Double = 100, verdict: String = "trash", code: String? = nil,
                      why: String? = nil, held: [String] = [], command: String? = nil, gives: Double? = nil) -> [String: Any] {
        ["name": (path as NSString).lastPathComponent, "path": path, "type": folder ? "folder" : "file", "bytes": Int(gigabytes * gb),
         "gives_back": Int((gives ?? gigabytes) * gb), "last_used": Date().timeIntervalSince1970 - days * 86400, "verdict": verdict,
         "code": code as Any? ?? NSNull(), "why": why as Any? ?? NSNull(), "held_by": held,
         "command": verdict == "stays" ? NSNull() : (command ?? "zreclaim trash \(Words.quote(path))") as Any]
    }
    static func looked(_ path: String, _ entries: [[String: Any]], more: Int = 0) -> String {
        json(["schema": 1, "type": "looked", "path": path, "bytes": entries.reduce(0) { $0 + ($1["bytes"] as! Int) }, "gives_back": 0, "entries": entries,
              "entries_total": entries.count + more, "unseen": [Any](), "judged_from": NSNull()])
    }
    static let looks: [String: String] = {
        let movies = "\(home)/Movies", takes = movies + "/Screen recordings", models = "\(home)/Code/local-models"
        return [
            movies: looked(movies, [entry(takes, 18.4, folder: true, days: 40), entry(movies + "/TV", 9.8, folder: true, days: 210),
                                    entry(movies + "/OBS", 2.9, folder: true, days: 1, verdict: "stays", code: "in-use", why: "running OBS", held: ["OBS"]),
                                    entry(movies + "/trailer.mov", 0.4, days: 12)]),
            takes: looked(takes, [entry(takes + "/demo-take-1.mov", 8.2, days: 140), entry(takes + "/demo-take-2.mov", 7.9, days: 140, gives: 0.2),
                                  entry(takes + "/walkthrough.mov", 2.3, days: 61)], more: 41),
            models: looked(models, [entry(models + "/runs", 11.2, folder: true, days: 30),
                                    entry(models + "/.venv", 5.1, folder: true, days: 4, verdict: "clear", why: "Slower next build", command: "zreclaim clear project-packages '~/Code/local-models/.venv'"),
                                    entry(models + "/.git", 1.4, folder: true, days: 2, verdict: "stays", code: "records", why: "The project's history")]),
            "\(home)/Library/Application Support/Claude": json(["schema": 1, "ok": false, "code": "no-access", "error": "look: macOS will not show ~/Library/Application Support/Claude"]),
        ]
    }()
    static func waiting(_ path: String, _ gigabytes: Double, id: String, days: Double = 0, state: String = "in-trash") -> [String: Any] {
        let at = Date().timeIntervalSince1970 - days * 86400
        return ["id": id, "name": (path as NSString).lastPathComponent, "from": path, "kind": NSNull(), "bytes": Int(gigabytes * gb),
                "gives_back": Int(gigabytes * gb), "at": at, "until": at + 7 * 86400, "due": days > 7, "state": state]
    }
    static func past(_ verb: String, _ name: String?, _ freed: Double, days: Double, done: [(String, Double, String?)], kept: [[String: String]] = []) -> [String: Any] {
        ["at": Date().timeIntervalSince1970 - days * 86400, "verb": verb, "kind": ["npm cache": "npm", "Compiled Python, source gone": "python-cache"][name ?? ""] as Any? ?? NSNull(), "name": name as Any? ?? NSNull(), "to": verb == "trash" ? "trash" : "gone",
         "promised_bytes": 0, "promised_gives_back": 0, "freed_bytes": Int(freed * gb), "free_before": 0, "free_bytes": 0, "kept": kept,
         "done": done.map { ["id": $0.0, "name": $0.0, "bytes": Int($0.1 * gb), "gives_back": Int($0.1 * gb), "trash_id": NSNull(), "state": $0.2 as Any? ?? NSNull()] }]
    }

    static func start(free: Double = 322.7) -> String {
        json(["schema": 1, "type": "start", "home": home, "by": "mac-reclaim", "scanned_at": Date().timeIntervalSince1970,
              "free_bytes": Int(free * gb), "disk_bytes": disk, "groups": groups.map { ["id": $0.0, "name": $0.1] }])
    }

    static func kindLine(_ kind: [String: Any]) -> String { json(["schema": 1, "type": "kind", "kind": kind]) }

    static func cleared(_ kind: String, done: [String], freed: Double, trashed: Double = 0, to: String = "gone",
                        refused: [[String: String]] = [], failed: [[String: String]] = [], after: Double = 0) -> String {
        json(["schema": 1, "type": "cleared", "ok": refused.isEmpty && failed.isEmpty, "kind": kind, "dry_run": false,
              "command": NSNull(), "to": to, "planned": done.map { ["id": $0, "bytes": Int((freed + trashed) * gb) / max(done.count, 1)] }, "refused": refused, "done": done,
              "failed": failed, "freed_bytes": Int(freed * gb), "trashed_bytes": Int(trashed * gb), "free_before": Int(322.7 * gb),
              "moved": to == "trash" ? done.enumerated().map { ["id": $1, "trash_id": "t\($0 + 1)"] } : [], "free_bytes": Int((322.7 + after + freed) * gb)])
    }
}
