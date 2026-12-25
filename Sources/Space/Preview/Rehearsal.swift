import AppKit
import ClaudeMacKit

extension Store {
    /// Ticks an item by its name, for a picture or a rehearsal step.
    func tickByName(_ kind: String, _ name: String) {
        if let k = self.kind(kind), let item = k.items.first(where: { $0.name == name }) { tick(k, item) }
    }
}

/// The window used by keys and clicks, out of sight. With made-up data by default; `--live` reads
/// the real disk and clears nothing.
@MainActor
enum Rehearsal {
    static func run(into dir: String, steps: String, live: Bool, state: String?) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let defaults = UserDefaults(suiteName: "dev.space.rehearsal")!
        defaults.removePersistentDomain(forName: "dev.space.rehearsal")
        let look = LookStore(defaults)
        let picked = state.flatMap { name in Pictures.states.first { $0.name.contains(name) } }
        var scenario = picked?.scenario ?? Fixtures.Scenario()
        if picked == nil {
            scenario.scan = [Fixtures.start()] + Fixtures.kinds().map(Fixtures.kindLine) + [Fixtures.result(age: 0)]
            scenario.clear = ["npm": [Fixtures.cleared("npm", done: ["cache"], freed: 11.7)]]
        }
        let store = Store(runner: live ? Zreclaim(path: Zreclaim.find() ?? "") : Fixtures.Fake(scenario))
        store.readOnly = live
        store.reveal = { print("  -> Finder: \($0.path)") }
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
            var said = ["cursor \(store.cursor?.replacingOccurrences(of: "\u{0}", with: " / ") ?? "none")"]
            if !store.query.isEmpty { said.append("search \"\(store.query)\"") }
            if let plan = store.plan { said.append("asks: \(plan.title)") }
            if let overlay = store.overlay { said.append("card: \(overlay)") }
            if store.clearing != nil { said.append("clearing") }
            if let outcome = store.outcome { said.append("outcome: \(outcome.headline)") }
            return said.joined(separator: ", ")
        }
        store.open()
        play.wait(live ? 6 : 1)
        return play.run(steps)
    }
}
