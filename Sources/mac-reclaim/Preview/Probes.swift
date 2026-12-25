import AppKit
import ClaudeMacKit

@MainActor
enum Probes {
    /// What the window costs, shown out of sight on the real disk, looking only. `idle` leaves it
    /// alone; `scan` runs a fresh scan and counts the app's own processor time through it.
    static func cost(seconds: Double, scan: Bool) -> Int32 {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let defaults = UserDefaults(suiteName: "dev.mac-reclaim.probe")!
        let look = LookStore(defaults)
        let store = Store(runner: Zreclaim(path: Zreclaim.find() ?? ""))
        store.readOnly = true
        let window = AppDelegate.makeWindow(store: store, look: look, stage: true)
        KitRehearsal.hide(window)
        window.makeFirstResponder(nil)
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        store.open()
        wait(8)
        func used() -> Double {
            var u = rusage()
            getrusage(RUSAGE_SELF, &u)
            return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
        }
        let from = used(), began = Date()
        if scan {
            store.scan()
            while store.scanStarted != nil && Date().timeIntervalSince(began) < seconds { wait(0.25) }
        } else {
            wait(seconds)
        }
        let took = Date().timeIntervalSince(began)
        print(String(format: "%@: %.2f%% of a core over %.0f s, %.2f s of processor", scan ? "scanning" : "open and idle",
                     (used() - from) / took * 100, took, used() - from))
        var info = task_vm_info_data_t()
        var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
        }
        print("memory \(info.phys_footprint / 1_048_576) MB, phase \(store.phase), kinds \(store.report?.kinds.count ?? 0)")
        return 0
    }

    /// What the window would show of the last result, as text.
    static func dump() -> Int32 {
        let store = Store(runner: Zreclaim(path: Zreclaim.find() ?? ""))
        store.readOnly = true
        store.open()
        let limit = Date().addingTimeInterval(180)
        while (store.phase == .loading || store.scanStarted != nil || store.version.isEmpty) && store.phase != .missing && Date() < limit {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        print("command  \(store.runner.path) \(store.version)")
        guard let report = store.report else { print("state    \(store.phase)"); return 1 }
        print("disk     \(Words.bytes(report.freeBytes)) free of \(Words.bytes(report.diskBytes)), scanned \(Words.ago(report.scannedAt)) by \(report.by)")
        for section in Thing.Section.allCases where !store.rows(section).isEmpty {
            print("\n\(section.title)")
            for thing in store.rows(section) {
                let can = thing.takes.isEmpty ? thing.held != nil ? "in use" : thing.folder ? "look inside" : "stays" : "gives \(Words.bytes(thing.takes.reduce(0) { $0 + $1.gives }))"
                print("  \(Words.bytes(thing.disk).padding(toLength: 10, withPad: " ", startingAt: 0)) \(thing.name.padding(toLength: 34, withPad: " ", startingAt: 0)) [\(can)]")
            }
        }
        for goal in Theme.goals {
            store.want(goal.1)
            print("\n\(goal.0): \(Words.count(store.chosen.count, "thing")), \(Words.bytes(store.chosenBytes))")
            store.untickAll()
        }
        if !report.unseen.isEmpty { print("\nNot looked at: \(Words.count(report.unseen.count, "place"))") }
        return 0
    }
}
