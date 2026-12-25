import AppKit
import ClaudeMacKit

extension Store {
    /// Goes to a thing and on into the ones after it, waiting for each folder to be read.
    func go(_ first: String, _ rest: String...) {
        guard let thing = thing(first) else { print("no such thing: \(first)"); return }
        open(thing)
        for id in rest {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            if let next = self.thing(id) { enter(next) }
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
}

/// The window used by keys and clicks, out of sight. With made-up data by default; `--live` reads
/// the real disk and clears nothing.
@MainActor
enum Rehearsal {
    static func run(into dir: String, steps: String, live: Bool, state: String?, home: String? = nil) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let defaults = UserDefaults(suiteName: "dev.mac-reclaim.rehearsal")!
        defaults.removePersistentDomain(forName: "dev.mac-reclaim.rehearsal")
        let look = LookStore(defaults)
        let picked = state.flatMap { name in Pictures.states.first { $0.name.contains(name) } }
        var scenario = picked?.scenario ?? Fixtures.Scenario()
        if picked == nil {
            scenario.scan = [Fixtures.start()] + Fixtures.kinds().map(Fixtures.kindLine) + [Fixtures.result(age: 0)]
            scenario.clear = ["npm": [Fixtures.cleared("npm", done: ["cache"], freed: 11.7)], "go-build": [Fixtures.cleared("go-build", done: ["cache"], freed: 7.8)],
                              "homebrew": [Fixtures.cleared("homebrew", done: ["cache"], freed: 3)],
                              "python-cache": [Fixtures.cleared("python-cache", done: ["a", "b", "c"], freed: 4.2)],
                              "build-output": [Fixtures.cleared("build-output", done: (1...190).map { "~/Code/project-\($0)/dist" }, freed: 2.7)],
                              "ollama": [Fixtures.cleared("ollama", done: ["gemma4:26b", "nomic-embed-text:latest"], freed: 17.3)]]
            scenario.after = [Fixtures.result(Fixtures.kinds().filter { !["npm", "go-build", "homebrew", "python-cache", "build-output"].contains($0["id"] as! String) }, free: 369.4, age: 0)]
        }
        // The real command on a made home, with only the stand-in tools beside it on PATH.
        var made: Zreclaim?
        if let home, let command = Zreclaim.find() {
            guard FileManager.default.fileExists(atPath: home + "/bin/ztrash") else { print("rehearse: \(home) was not made by tests/made-home.py"); return 64 }
            made = Zreclaim(path: command, login: false, environment: [
                "HOME": NSHomeDirectory(), "TMPDIR": NSTemporaryDirectory(), "LANG": "en_US.UTF-8", "PATH": "\(home)/bin:/usr/bin:/bin:/usr/sbin:/sbin",
                "ZRECLAIM_HOME": home + "/home", "ZRECLAIM_STATE": home + "/state", "ZRECLAIM_BIG": "20000000"])
        }
        let runner: Runner = made ?? (live ? Zreclaim(path: Zreclaim.find() ?? "") as Runner : Fixtures.Fake(scenario))
        let store = Store(runner: runner)
        store.readOnly = live
        store.reveal = { print("  -> Finder: \($0.path)") }
        store.find = { print("  -> Finder's search: \($0)") }
        store.preview = { print("  -> Quick Look: \($0.path)") }
        store.copy = { print("  -> copied: \($0.replacingOccurrences(of: "\n", with: " | "))") }
        let window = AppDelegate.makeWindow(store: store, look: look, stage: true)
        KitRehearsal.hide(window)
        window.makeFirstResponder(nil)
        let play = KitRehearsal(into: dir) { window }
        play.onKey = { event in
            KeyMap.handle(event, store: store, look: look, typing: window.firstResponder is NSTextView)
        }
        play.state = {
            var said = ["at \(store.trail.compactMap { store.thing($0)?.name }.joined(separator: " > "))"]
            if let inner = store.thing(store.inner) { said.append("on \(inner.name)") }
            if store.page == .past { said.append("Cleared") }
            if !store.query.isEmpty { said.append("search \"\(store.query)\"") }
            if !store.chosen.isEmpty { said.append("ticked \(store.chosen.count), \(Words.bytes(store.chosenBytes))") }
            if let plan = store.asking { said.append("asks about \(Words.bytes(plan.gives))") }
            if let overlay = store.overlay { said.append("card: \(overlay)") }
            if store.clearing != nil { said.append("clearing") }
            if let receipt = store.receipt { said.append("receipt: \(receipt.went.count) went, \(receipt.stayed.count) stayed, +\(Words.bytes(receipt.freed))") }
            return said.joined(separator: ", ")
        }
        store.open()
        play.wait(live ? 6 : 1)
        func settle() { let end = Date().addingTimeInterval(90); repeat { play.wait(0.2) } while Date() < end && (store.busy || store.reading || !store.checking.isEmpty || store.phase == .loading) }
        if made != nil { settle() }
        // `settle` waits for a scan, a clear or a put-back to end; every other step is the kit's.
        for step in steps.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if step == "settle" { settle(); print("settled  \(play.state())") } else if play.run(step) != 0 { return 1 }
        }
        return 0
    }
}
