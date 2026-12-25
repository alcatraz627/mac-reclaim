import AppKit
import ClaudeMacKit

/// A picture of every state, dark and light, drawn in windows nobody sees.
@MainActor
enum Pictures {
    struct State {
        let name: String
        var scenario = Fixtures.Scenario()
        var size = NSSize(width: 900, height: 760)
        var after: (Store) -> Void = { _ in }
    }

    static var states: [State] {
        let kinds = Fixtures.kinds()
        let partial = [Fixtures.start()] + kinds.prefix(9).map(Fixtures.kindLine)
        let nothing = [
            Fixtures.kind("trash", "Trash", "dead", 0, "What you threw away, for good", bulk: false, note: "Empty"),
            Fixtures.kind("claude-transcripts", "Claude transcripts", "only_copy", 49.3, "Gone for good", clear: false),
            Fixtures.kind("other", "Largest folders with no rule", "not_known", 120, "Depends on the folder", clear: false),
        ]
        let npm = Fixtures.cleared("npm", done: ["cache"], freed: 11.7)
        let failed = Fixtures.cleared("build-output", done: ["~/Code/project-1/dist"], freed: 0.1,
                                      refused: [["id": "~/Code/project-2/dist", "why": "running node"]],
                                      failed: [["id": "~/Code/project-3/dist", "why": "Permission denied"]])
        return [
            State(name: "01-first-scan", scenario: .init(kept: nil, scan: [Fixtures.start()], scanHangs: true)),
            State(name: "02-scanning", scenario: .init(kept: nil, scan: partial, scanHangs: true)),
            State(name: "03-rescan", scenario: .init(scan: partial, scanHangs: true), after: { $0.scan() }),
            State(name: "04-done"),
            State(name: "05-nothing-to-clear", scenario: .init(kept: [Fixtures.result(nothing, free: 640)])),
            State(name: "06-no-full-disk-access", scenario: .init(kept: [Fixtures.result(Fixtures.kinds(noAccess: true), unseen: 37, by: "terminal")])),
            State(name: "07-open-items", after: { s in s.jump(toKind: "ollama"); s.tickByName("ollama", "gemma4:26b") }),
            State(name: "08-confirm-kind", after: { s in s.ask(Plan.kind(s.kind("npm")!)) }),
            State(name: "09-confirm-group", after: { s in s.ask(Plan.group(s.groups[1], kinds: s.report!.kinds)) }),
            State(name: "10-confirm-ticked", after: { s in s.ask(Plan.kind(s.kind("huggingface")!, items: ["black-forest-labs/FLUX.1-schnell"])) }),
            State(name: "11-clearing", scenario: .init(clearHangs: true), after: { s in s.ask(Plan.group(s.groups[1], kinds: s.report!.kinds)); s.confirm() }),
            State(name: "12-cleared", scenario: .init(clear: ["npm": [npm]], after: [Fixtures.result(kinds.filter { $0["id"] as? String != "npm" }, free: 334.4)]), after: { s in s.ask(Plan.kind(s.kind("npm")!)); s.confirm() }),
            State(name: "13-cleared-to-trash", scenario: .init(clear: ["installers": [Fixtures.cleared("installers", done: ["x.dmg"], freed: 0, trashed: 0.4, to: "trash")]]),
                  after: { s in s.ask(Plan.kind(s.kind("installers")!, items: [s.kind("installers")!.items[0].id])); s.confirm() }),
            State(name: "14-failed-clear", scenario: .init(clear: ["build-output": [failed]]), after: { s in s.ask(Plan.kind(s.kind("build-output")!)); s.confirm() }),
            State(name: "15-refused-lock", scenario: .init(clear: ["npm": [Fixtures.json(["schema": 1, "ok": false, "code": "locked", "error": "another clear is running, nothing cleared"])]]),
                  after: { s in s.ask(Plan.kind(s.kind("npm")!)); s.confirm() }),
            State(name: "16-long-list", after: { s in s.jump(toKind: "build-output") }),
            State(name: "17-long-names", after: { s in s.setOpen("python-cache", true); s.setOpen("installers", true); s.select(Row.kindID("python-cache")) }),
            State(name: "18-search", after: { s in s.query = "code" }),
            State(name: "19-search-none", after: { s in s.query = "zzzz" }),
            State(name: "20-settings", after: { s in s.overlay = .settings }),
            State(name: "21-keys", after: { s in s.overlay = .keys }),
            State(name: "22-not-installed", scenario: .init(missing: true)),
            State(name: "23-scan-failed", scenario: .init(scan: [Fixtures.start()]), after: { $0.scan() }),
            State(name: "24-needs-newer", scenario: .init(kept: [#"{"schema":2,"type":"result"}"#])),
            State(name: "26-first-scan-failed", scenario: .init(kept: nil, scan: [])),
            State(name: "27-search-part", after: { s in s.query = "project-1"; s.select(Row.kindID("build-output")) }),
            State(name: "28-confirm-emulator", after: { s in s.ask(Plan.kind(s.kind("android-emulators")!, items: ["Pixel_9_API_36"])) }),
            State(name: "29-confirm-dead", after: { s in s.ask(Plan.group(s.groups[0], kinds: s.report!.kinds)) }),
            State(name: "25-small-window", size: NSSize(width: 760, height: 560), after: { s in s.setOpen("ollama", true) }),
        ]
    }

    /// `only` picks states by a part of their name. `live` draws the real disk, looking only.
    static func take(into dir: String, only: String? = nil, live: Bool = false) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let defaults = UserDefaults(suiteName: "dev.space.pictures")!
        defaults.removePersistentDomain(forName: "dev.space.pictures")
        let look = LookStore(defaults)
        var list = states
        if live { list = [State(name: "live"), State(name: "live-open", after: { s in s.setOpen("ollama", true); s.setOpen("other", true) })] }
        if let only { list = list.filter { only.split(separator: ",").contains(where: $0.name.contains) } }
        for state in list {
            var sizes: [(SettingsKit.Size, String)] = [(.medium, "")]
            if ["04-done", "07-open-items", "live"].contains(state.name) { sizes += [(.small, "-small"), (.large, "-large")] }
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
