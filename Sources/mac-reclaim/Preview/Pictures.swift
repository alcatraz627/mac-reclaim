import AppKit
import ClaudeMacKit

/// A picture of every state, dark and light, drawn in windows nobody sees.
@MainActor
enum Pictures {
    struct State {
        let name: String
        var scenario = Fixtures.Scenario()
        var size = NSSize(width: 1060, height: 720)
        var after: (Store) -> Void = { _ in }
    }

    static var states: [State] {
        let kinds = Fixtures.kinds()
        let partial = [Fixtures.start()] + kinds.prefix(9).map(Fixtures.kindLine)
        let nothing = [Fixtures.kind("claude-transcripts", "Claude transcripts", "only_copy", 49.3, "Gone for good", clear: false)]
        let go = Fixtures.cleared("go-build", done: ["cache"], freed: 7.8, after: 11.7), npm = Fixtures.cleared("npm", done: ["cache"], freed: 11.7)
        let hf = Fixtures.cleared("huggingface", done: ["black-forest-labs/FLUX.1-schnell"], freed: 0, trashed: 31.2, to: "trash", after: 19.5)
        let python = Fixtures.cleared("python-cache", done: ["~/.cache/Python/tmp/agent-7f3a"], freed: 2.6,
                                      refused: [["id": "~/.cache/Python/tmp/scratch-91", "why": "running tail"]],
                                      failed: [["id": "~/.cache/Python/old-site", "why": "Permission denied"]])
        let locked = Fixtures.json(["schema": 1, "ok": false, "code": "locked", "error": "another clear is running, nothing cleared"])
        let past = [Fixtures.past("clear", "npm cache", 11.7, days: 0.1, done: [("~/.npm/_cacache", 11.7, nil)]),
                    Fixtures.past("trash", nil, 0, days: 2, done: [("Screen recordings", 18.4, "in-trash"), ("TV", 9.8, "put-back")]),
                    Fixtures.past("clear", "Compiled Python, source gone", 2.6, days: 9, done: [("agent-7f3a", 2.6, nil)], kept: [["id": "scratch-91", "why": "running tail"]])]
        let waiting = [Fixtures.waiting("\(Fixtures.home)/Movies/Screen recordings", 18.4, id: "a", days: 2), Fixtures.waiting("\(Fixtures.home)/old-export.zip", 3.1, id: "b", days: 8)]
        let less = [Fixtures.result(kinds.filter { !["npm", "go-build"].contains($0["id"] as! String) }.map { kind in
            guard kind["id"] as! String == "huggingface" else { return kind }
            return Fixtures.kind("huggingface", "Hugging Face models", "download_again", 18.6, "Download again",
                                 items: Array((kind["items"] as! [[String: Any]]).dropFirst()), pick: true, to: "trash")
        }, free: 342.2)]
        // Sizes the command could not tell, and a move that broke half way.
        let blind = kinds.map { kind -> [String: Any] in
            var kind = kind
            if kind["id"] as! String == "trash" { kind["gives_back"] = NSNull(); kind["gives_back_clearable"] = NSNull() }
            if kind["id"] as! String == "ollama" { kind["items"] = (kind["items"] as! [[String: Any]]).enumerated().map { at, item in at == 0 ? item.merging(["gives_back": NSNull()]) { $1 } : item } }
            return kind
        }
        let half = Fixtures.json(["schema": 1, "type": "cleared", "ok": false, "kind": "android-emulators", "dry_run": false, "command": NSNull(), "to": "trash",
                                  "planned": [["id": "Pixel_9_API_36", "bytes": 9_800_000_000]], "refused": [Any](), "done": [Any](),
                                  "failed": [["id": "Pixel_9_API_36", "why": "Permission denied"]], "freed_bytes": 0, "trashed_bytes": 0, "free_before": 322_700_000_000,
                                  "moved": [["id": "Pixel_9_API_36", "trash_id": "t9"]], "free_bytes": 322_700_000_000] as [String: Any])
        return [
            State(name: "01-open"),
            State(name: "02-goal-50", after: { $0.want(50_000_000_000) }),
            State(name: "03-goal-100-short", after: { $0.want(100_000_000_000) }),
            State(name: "04-models", after: { $0.go("k:ollama") }),
            State(name: "05-folder", after: { $0.go("p:/Users/sam/Movies") }),
            State(name: "06-folder-deeper", after: { s in s.go("p:/Users/sam/Movies", "p:/Users/sam/Movies/Screen recordings"); s.toggle(s.thing("p:/Users/sam/Movies/Screen recordings/demo-take-1.mov")!) }),
            State(name: "07-in-use", after: { $0.go("k:uv") }),
            State(name: "08-trash-less-back", after: { $0.go("k:trash") }),
            State(name: "09-stays", scenario: .init(kept: [Fixtures.result(unseen: 37, by: "terminal")]), after: { $0.go(Thing.outside) }),
            State(name: "10-ask", after: { s in s.want(50_000_000_000); s.toggle(s.thing("i:huggingface\u{0}black-forest-labs/FLUX.1-schnell")!); s.ask() }),
            State(name: "11-clearing", scenario: .init(clearHangs: true), after: { s in s.want(0); s.ask(); s.confirm() }),
            State(name: "12-receipt", scenario: .init(clear: ["npm": [npm], "go-build": [go], "huggingface": [hf]], after: less),
                  after: { s in ["k:npm", "k:go-build", "i:huggingface\u{0}black-forest-labs/FLUX.1-schnell"].forEach { s.toggle(s.thing($0)!) }; s.ask(); s.confirm() }),
            State(name: "13-receipt-kept", scenario: .init(clear: ["python-cache": [python], "npm": [locked]]),
                  after: { s in s.toggle(s.thing("k:python-cache")!); s.toggle(s.thing("k:npm")!); s.ask(); s.confirm() }),
            State(name: "14-cleared", scenario: .init(trashed: waiting, history: past), after: { $0.page = .past }),
            State(name: "15-cleared-none", after: { $0.page = .past }),
            State(name: "16-long-list", after: { $0.go("k:build-output") }),
            State(name: "17-search", after: { $0.query = "gemma" }),
            State(name: "18-search-none", after: { $0.query = "zzzz" }),
            State(name: "19-folder-refused", after: { $0.go("p:/Users/sam/Library/Application Support/Claude") }),
            State(name: "20-folder-reading", scenario: .init(lookHangs: true), after: { $0.go("p:/Users/sam/Movies") }),
            State(name: "21-settings", after: { $0.overlay = .settings }),
            State(name: "22-keys", after: { $0.overlay = .keys }),
            State(name: "35-access", scenario: .init(kept: [Fixtures.result(unseen: 37, by: "terminal")]), after: { $0.overlay = .settings }),
            State(name: "37-about", after: { SettingsRoom.start = "about"; $0.overlay = .settings }),
            State(name: "23-first-scan", scenario: .init(kept: nil, scan: [Fixtures.start()], scanHangs: true)),
            State(name: "24-scanning", scenario: .init(kept: nil, scan: partial, scanHangs: true)),
            State(name: "25-rescan", scenario: .init(scan: partial, scanHangs: true), after: { $0.scan() }),
            State(name: "26-scan-failed", scenario: .init(scan: [Fixtures.start()]), after: { $0.scan() }),
            State(name: "27-first-scan-failed", scenario: .init(kept: nil, scan: [])),
            State(name: "28-nothing-to-clear", scenario: .init(kept: [Fixtures.result(nothing, free: 640)])),
            State(name: "29-not-installed", scenario: .init(missing: true)),
            State(name: "30-needs-newer", scenario: .init(kept: [#"{"schema":2,"type":"result"}"#])),
            State(name: "32-ask-unknown", scenario: .init(kept: [Fixtures.result(blind)]), after: { s in s.toggle(s.thing("k:trash")!); s.toggle(s.thing("i:ollama\u{0}gemma4:26b")!); s.go("k:ollama"); s.ask() }),
            State(name: "33-unknown-row", scenario: .init(kept: [Fixtures.result(blind)]), after: { s in s.toggle(s.thing("i:ollama\u{0}gemma4:26b")!); s.go("k:ollama") }),
            State(name: "34-receipt-part", scenario: .init(clear: ["android-emulators": [half]]), after: { s in s.toggle(s.thing("k:android-emulators")!); s.ask(); s.confirm() }),
            State(name: "31-small-window", size: NSSize(width: 860, height: 560), after: { $0.go("k:ollama") }),
        ]
    }

    /// `only` picks states by a part of their name. `live` draws the real disk, looking only.
    static func take(into dir: String, only: String? = nil, live: Bool = false) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let defaults = UserDefaults(suiteName: "dev.mac-reclaim.pictures")!
        defaults.removePersistentDomain(forName: "dev.mac-reclaim.pictures")
        let look = LookStore(defaults)
        var list = states
        if live { list = [State(name: "live"), State(name: "live-50", after: { $0.want(50_000_000_000) }), State(name: "live-models", after: { $0.go("k:ollama") })] }
        if let only { list = list.filter { only.split(separator: ",").contains(where: $0.name.contains) } }
        for state in list {
            var sizes: [(SettingsKit.Size, String)] = [(.medium, "")]
            if ["01-open", "04-models", "14-cleared", "21-settings", "live"].contains(state.name) { sizes += [(.smallest, "-small"), (.largest, "-large")] }
            for (size, mark) in sizes {
                for scheme in [SettingsKit.Look.dark, .light] {
                    autoreleasepool {
                        look.size = size
                        look.look = scheme
                        let store = Store(runner: live ? Zreclaim(path: Zreclaim.find() ?? "") : Fixtures.Fake(state.scenario))
                        store.readOnly = live
                        let window = AppDelegate.makeWindow(store: store, look: look, size: state.size, stage: true)
                        KitRehearsal.hide(window)
                        window.makeFirstResponder(nil)
                        let play = KitRehearsal(into: dir) { window }
                        store.open()
                        play.wait(live ? 6 : 0.4)
                        state.after(store)
                        play.wait(0.9)
                        _ = play.run("shot \(state.name)\(mark)-\(scheme.rawValue)")
                        window.orderOut(nil)
                        window.close()
                    }
                }
            }
        }
        return 0
    }
}
