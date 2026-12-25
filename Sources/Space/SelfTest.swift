import AppKit
import ClaudeMacKit
import Foundation

/// The checks, run by `--self-test`. The command is the installed one. Every clear happens in a
/// home folder made here; the real Mac is only read, through its last kept result.
@MainActor
enum SelfTest {
    private static var failed = 0, passed = 0

    private static func check(_ name: String, _ good: Bool, _ detail: @autoclosure () -> String = "") {
        if good { passed += 1; print("ok    \(name)") }
        else { failed += 1; print("FAIL  \(name)  \(detail())") }
    }

    @discardableResult
    private static func wait(_ limit: Double = 60, until: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(limit)
        while !until() {
            if Date() > end { return false }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return true
    }

    /// Records what the command printed, on the way to the store.
    private final class Recorder: Runner, @unchecked Sendable {
        let inner: Zreclaim
        var lines: [String] = []
        var runs: [[String]] = []
        init(_ inner: Zreclaim) { self.inner = inner }
        var path: String { inner.path }
        func start(_ args: [String], line: @escaping @Sendable (String) -> Void, done: @escaping @Sendable (Exit) -> Void) -> Running {
            runs.append(args)
            if args.contains("--fresh") { lines = [] }
            let keep = args.contains("--fresh")
            return inner.start(args, line: { [weak self] text in if keep { self?.lines.append(text) }; line(text) }, done: done)
        }
    }

    private static func output(_ runner: Runner, _ args: [String]) -> (lines: [String], exit: Exit) {
        var lines: [String] = [], exit: Exit?
        _ = runner.start(args, line: { text in MainActor.assumeIsolated { lines.append(text) } }, done: { e in MainActor.assumeIsolated { exit = e } })
        wait(180) { exit != nil }
        return (lines, exit ?? Exit(status: -1))
    }

    static func run() -> Int32 {
        words()
        parsing()
        fakeStates()
        keys()
        guard let command = Zreclaim.find() else {
            check("zreclaim is installed", false, "not found")
            return finish()
        }
        contract(command)
        madeHome(command)
        realMac(command)
        return finish()
    }

    private static func finish() -> Int32 {
        print("\n\(passed) passed, \(failed) failed")
        print(failed == 0 ? "ALL PASS" : "FAILED")
        return failed == 0 ? 0 : 1
    }

    // MARK: Words, parsing and states

    private static func words() {
        check("sizes count 1000, as Finder and the terminal do", Words.bytes(38_500_000_000) == "38.5 GB"
              && Words.bytes(352_000) == "352.0 KB" && Words.bytes(0) == "0 B" && Words.bytes(nil) == "?")
        check("names are quoted as the command quotes them", Words.quote("~/a b") == "'~/a b'" && Words.quote("gemma4:26b") == "gemma4:26b"
              && Words.quote("o'x") == "'o'\\''x'")
        check("ages are short", Words.ago(0, now: Date(timeIntervalSince1970: 30)) == "just now" && Words.ago(0, now: Date(timeIntervalSince1970: 7300)) == "2h ago")
        var o = Outcome(); o.cleared = 1; o.freed = 2_000_000_000
        check("a clear that freed room says how much", o.headline == "+2.0 GB free", o.headline)
        o.freed = 0; o.trashed = 1_000_000_000
        check("room that went to the Trash says so", o.headline == "1.0 GB in the Trash", o.headline)
        o.trashed = 0; o.freed = -5_000_000
        check("no change says no change", o.headline == "No change yet", o.headline)
        var refused = Outcome(); refused.errors = ["x"]
        check("a refusal says nothing was cleared", refused.headline == "Nothing cleared")
    }

    private static func parsing() {
        func fault(_ text: String) -> Contract.Fault? {
            do { _ = try Contract.parse(text); return nil } catch { return error as? Contract.Fault }
        }
        check("an unknown schema is refused", fault(#"{"schema":2,"type":"result"}"#) == .schema(2))
        check("and says which side is old", Contract.Fault.schema(2).words == "Needs a newer Space" && Contract.Fault.schema(0).words == "Needs a newer zreclaim")
        var kind = Fixtures.kinds()[0]
        kind["lost"] = nil
        check("a missing field is refused, by name", fault(Fixtures.kindLine(kind)) == .missing("lost"), "\(String(describing: fault(Fixtures.kindLine(kind))))")
        check("a cut line is refused", { if case .unreadable = fault(#"{"schema":1,"ty"#) { return true }; return false }())
        check("shell chatter is passed over", (try? Contract.parse("Restoring session")) == .noise && (try? Contract.parse("")) == .noise)
        check("the fixtures read as the command's output does", fault(Fixtures.result()) == nil && fault(Fixtures.start()) == nil
              && fault(Fixtures.cleared("npm", done: ["cache"], freed: 1)) == nil, "\(String(describing: fault(Fixtures.result())))")
    }

    private static func posed(_ scenario: Fixtures.Scenario = .init()) -> Store {
        let store = Store(runner: Fixtures.Fake(scenario))
        store.open()
        wait(5) { store.phase != .loading && (store.report != nil || store.phase != .scanning) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        return store
    }

    private static func fakeStates() {
        let store = posed()
        check("opens on the kept result", store.phase == .ready && store.report?.kinds.count == 15, "\(store.phase)")
        let group = store.groups.first { $0.id == "comes_back" }!
        let plan = Plan.group(group, kinds: store.report!.kinds)
        let bulk = store.kinds(in: "comes_back").filter { $0.clear?.bulk == true && $0.bytesClearable > 0 }.map(\.id)
        check("a group's button takes only the kinds marked to go together", plan?.steps.map(\.kind) == bulk && !bulk.contains("browser-profiles") && !bulk.contains("uv"), "\(bulk)")
        check("the Trash never goes with a group", Plan.group(store.groups[0], kinds: store.report!.kinds)?.steps.map(\.kind) == ["python-cache"])
        check("a kind that wants items named has no plan without them", Plan.kind(store.kind("ollama")!) == nil)
        check("an item in use is never planned", Plan.kind(store.kind("ollama")!, items: ["llama4:8b"]) == nil)
        check("nothing with no clear is planned", Plan.kind(store.kind("claude-transcripts")!) == nil && Plan.kind(store.kind("other")!) == nil)
        check("a name that starts with a dash goes after --", Plan.Step(kind: "installers", name: "", items: ["-a.dmg"], targets: [], lost: "", to: "trash", tool: nil, frees: "all", bytes: 0, kept: 0).argv == ["clear", "installers", "-y", "--json", "--", "-a.dmg"])

        let slices = Platter.slices(store.report!)
        let free = Double(store.report!.freeBytes) / Double(store.report!.diskBytes)
        check("the ring is the disk: slices stop where free room starts", abs((slices.last?.to ?? 0) - (1 - free)) < 0.0001, "\(slices.last?.to ?? 0) \(1 - free)")

        store.ask(Plan.kind(store.kind("npm")!))
        store.readOnly = true
        store.confirm()
        check("looking only clears nothing", store.clearing == nil && store.outcome?.errors == ["Looking only, nothing cleared"])

        let scanning = posed(.init(kept: nil, scan: [Fixtures.start()], scanHangs: true))
        check("with no kept result it scans at once", scanning.scanStarted != nil && scanning.report?.groups.count == 5)
        scanning.ask(Plan(title: "x", steps: []))
        check("nothing is asked while a scan runs", scanning.plan == nil)

        let half = posed(.init(scan: [Fixtures.start(), Fixtures.kindLine(Fixtures.kinds()[2])], scanHangs: true))
        half.scan()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        check("a rescan keeps the other rows, dimmed, until each is measured", half.report?.kinds.count == 15 && !half.stale.contains("uv") && half.stale.contains("npm"))

        let cut = posed(.init(scan: [Fixtures.start()]))
        cut.scan()
        wait(5) { cut.scanStarted == nil }
        check("a scan that ends without its result is a failure", { if case .failed = cut.phase { return true }; return false }(), "\(cut.phase)")

        check("a missing command says so", posed(.init(missing: true)).phase == .missing)
        check("another schema shows no figures", posed(.init(kept: [#"{"schema":2,"type":"result"}"#])).phase == .incompatible("Needs a newer Space"))
    }

    // MARK: Keys

    private static func keys() {
        let store = posed()
        let look = LookStore(UserDefaults(suiteName: "dev.space.selftest")!)
        func press(_ code: UInt16, _ letter: String = "", command: Bool = false) -> Bool {
            let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: command ? .command : [], timestamp: 0, windowNumber: 0,
                                     context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code)!
            return KeyMap.handle(e, store: store, look: look, typing: false)
        }
        _ = press(125); _ = press(125)
        check("arrows walk the list", store.cursor == Row.kindID("trash"), store.cursor ?? "none")
        _ = press(125); _ = press(124)
        check("right opens a kind", store.expanded.contains("python-cache"))
        _ = press(125); _ = press(49, " ")
        check("space ticks an item", store.checked["python-cache"]?.count == 1)
        _ = press(51, command: true)
        check("command delete asks, and clears nothing yet", store.plan?.title.hasPrefix("Clear ") == true && store.clearing == nil, store.plan?.title ?? "none")
        _ = press(53)
        check("escape closes the question", store.plan == nil)
        _ = press(123); _ = press(123)
        check("left goes to the kind, then shuts it", !store.expanded.contains("python-cache") && store.cursor == Row.kindID("python-cache"))
        _ = press(0, "3", command: true)
        check("a digit jumps to that group", store.cursor == Row.groupID("download_again"), store.cursor ?? "none")
        _ = press(0, "=", command: true)
        let bigger = look.size == .large
        _ = press(0, "0", command: true)
        check("size steps and comes back", bigger && look.size == .medium)
        _ = press(0, ",", command: true)
        let opened = store.overlay == .settings
        _ = press(53)
        check("command comma opens Settings and escape shuts it", opened && store.overlay == nil)
        store.query = "ollama"
        check("search keeps what matches", store.rows.compactMap { if case .kind(let k, _) = $0 { return k.id }; return nil } == ["ollama"])
        _ = press(53)
        check("escape clears the search", store.query.isEmpty)
        store.query = "project-1"
        store.select(Row.kindID("build-output"))
        _ = press(51, command: true)
        check("a search that shows part of a kind offers no clear of all of it", store.planForSelection() == nil && store.plan == nil)
        store.select(Row.groupID("comes_back"))
        check("nor of its group", store.planForSelection() == nil)
        store.query = ""
        store.ask(Plan.kind(store.kind("npm")!))
        store.scan()
        check("a scan drops a question asked of the old figures", store.plan == nil)
        let ticks = posed(.init(clear: ["huggingface": [Fixtures.cleared("huggingface", done: ["openai/whisper-large-v3-turbo"], freed: 0, trashed: 1.6, to: "trash")]],
                                after: [Fixtures.result(Fixtures.kinds().filter { $0["id"] as? String != "huggingface" })]))
        ticks.tickByName("huggingface", "black-forest-labs/FLUX.1-schnell")
        ticks.ask(Plan.kind(ticks.kind("huggingface")!, items: ["openai/whisper-large-v3-turbo"]))
        ticks.confirm()
        wait(5) { ticks.kind("huggingface") == nil }
        check("a tick on something that is gone is dropped", ticks.checked.isEmpty, "\(ticks.checked)")
        check("every listed key has words", KeyMap.listed.allSatisfy { !$0.title.isEmpty && !$0.keys.isEmpty })
    }

    // MARK: The contract with the command

    private static func contract(_ command: String) {
        let written = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/scripts/zreclaim/contract.md")
        guard let text = try? String(contentsOf: written, encoding: .utf8),
              let from = text.range(of: "```json\n"), let to = text.range(of: "\n```", range: from.upperBound..<text.endIndex),
              let lists = (try? JSONSerialization.jsonObject(with: Data(text[from.upperBound..<to.lowerBound].utf8))) as? [String: Any]
        else { check("contract.md has its json block", false, written.path); return }
        check("the command's schema is the one this build reads", lists["schema"] as? Int == Contract.schema)
        for (name, fields) in Contract.fields.sorted(by: { $0.key < $1.key }) {
            let promised = Set(lists[name] as? [String] ?? [])
            check("contract.md and the app agree on \(name)", promised == Set(fields), "only in one: \(promised.symmetricDifference(fields).sorted())")
        }
    }

    /// The same numbers, in the app and in the terminal, from the same kept result.
    private static func sameAsTerminal(_ runner: Runner, _ name: String) {
        let data = output(runner, ["home", "--kept", "--json"])
        guard let line = data.lines.last, let parsed = try? Contract.parse(line), case .result(let report) = parsed else {
            check("\(name): the kept result reads", false, data.lines.last ?? data.exit.complaint)
            return
        }
        let shown = output(runner, ["home", "--kept"]).lines
        func terminal(_ n: Int64?) -> String {
            Words.bytes(n).replacingOccurrences(of: " GB", with: "G").replacingOccurrences(of: " MB", with: "M")
                .replacingOccurrences(of: " KB", with: "K").replacingOccurrences(of: " B", with: "B")
        }
        let wrong = report.kinds.filter { kind in
            !shown.contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("\(terminal(kind.bytes))  \(kind.name)") }
        }
        check("\(name): every kind's figure is the terminal's", wrong.isEmpty && !report.kinds.isEmpty, "\(wrong.map { "\($0.name) \(terminal($0.bytes))" })")
        let groups = report.groups.filter { g in report.kinds.contains { $0.group == g.id } }
        check("\(name): every group's figure is the terminal's", groups.allSatisfy { shown.contains("\($0.name)  \(terminal($0.bytes))") },
              "\(groups.map { "\($0.name) \(terminal($0.bytes))" })")
        check("\(name): the disk size is the terminal's", shown.first?.contains("free of \(terminal(report.diskBytes))") == true, shown.first ?? "")
        var odd: [String] = []
        for kind in report.kinds {
            if kind.clear != nil, !kind.clear!.pick, let plan = Plan.kind(kind), plan.steps[0].shown != kind.clear!.command + " -y --json" { odd.append(plan.steps[0].shown) }
            for item in kind.items.prefix(20) {
                guard let command = item.command, item.inUse == nil, let plan = Plan.kind(kind, items: [item.id]), !item.id.hasPrefix("-") else { continue }
                if plan.steps[0].shown != command + " -y --json" { odd.append(plan.steps[0].shown) }
            }
        }
        check("\(name): each button runs the command's own command line", odd.isEmpty, "\(odd.prefix(3))")
    }

    // MARK: A made home folder

    private static func madeHome(_ command: String) {
        let files = FileManager.default
        let made = files.temporaryDirectory.appendingPathComponent("space-test-\(getpid())")
        try? files.createDirectory(at: made, withIntermediateDirectories: true)
        // The command resolves links (/var is one), so the test must hand it the real path.
        var real = [CChar](repeating: 0, count: Int(PATH_MAX))
        let root = realpath(made.path, &real) != nil ? String(cString: real) : made.path
        let home = root + "/home", bin = root + "/bin"
        defer { try? files.trashItem(at: made, resultingItemURL: nil) }

        func put(_ path: String, _ megabytes: Int = 1) {
            let url = URL(fileURLWithPath: path.hasPrefix("/") ? path : home + "/" + path)
            try? files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            files.createFile(atPath: url.path, contents: Data(count: megabytes << 20))
        }
        func tool(_ name: String, _ body: String) {
            try? files.createDirectory(atPath: bin, withIntermediateDirectories: true)
            files.createFile(atPath: "\(bin)/\(name)", contents: Data("#!/bin/sh\n\(body)\n".utf8), attributes: [.posixPermissions: 0o755])
        }
        tool("ollama", """
        case "$1" in
          list) [ -e "\(root)/hang" ] && { sleep 41 & echo $! > "\(root)/hang.pid"; wait; }
                printf 'NAME ID SIZE MODIFIED\\nbig:7b    abc    4.2 GB    3 months ago\\n' ;;
          ps) printf 'NAME ID\\n' ;;
        esac
        """)
        tool("ztrash", #"[ "$1" = --dry-run ] && echo "Trash  2 items, 2.0M""#)
        put("src/live/keep", 1)
        put(".cache/Python\(home)/src/live/a.cpython-312.pyc")
        put(".cache/Python\(home)/src/gone/b.cpython-312.pyc")
        put(".cache/Python\(home)/src/held/c.cpython-312.pyc")
        put(".ollama/models/blobs/x", 2)
        put(".Trash/old", 2)
        put("Videos/clip", 3)
        put("Code/app/dist/x", 2)
        put("Code/app/node_modules/y", 2)

        var env = ["HOME": NSHomeDirectory(), "PATH": "\(bin):/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": NSTemporaryDirectory(),
                   "ZRECLAIM_HOME": home, "ZRECLAIM_STATE": root + "/state", "ZRECLAIM_BIG": "1048576"]
        env["LANG"] = "en_US.UTF-8"
        let runner = Recorder(Zreclaim(path: command, login: false, environment: env))

        // An empty home first: nothing to show, and nothing wrong.
        try? files.createDirectory(atPath: root + "/bare", withIntermediateDirectories: true)
        var bare = env
        bare["ZRECLAIM_HOME"] = root + "/bare"; bare["ZRECLAIM_STATE"] = root + "/bare-state"; bare["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        let empty = Store(runner: Zreclaim(path: command, login: false, environment: bare))
        empty.open()
        wait(90) { empty.phase == .ready }
        check("an empty home opens with nothing and no error", empty.phase == .ready && empty.report?.kinds.allSatisfy { $0.bytesClearable == 0 } == true,
              "\(empty.phase) \(empty.report?.kinds.map(\.id) ?? [])")

        let store = Store(runner: runner)
        store.open()
        wait(90) { store.phase == .ready }
        check("a first open scans, through the installed command", store.phase == .ready, "\(store.phase)")
        check("its first line names the disk and the groups", runner.lines.first.map { if case .start = try? Contract.parse($0) { return true }; return false } == true, runner.lines.first ?? "")
        check("Space is named as the one who scanned", store.report?.by == "Space", store.report?.by ?? "")
        let ids = Set(store.report?.kinds.map(\.id) ?? [])
        check("the made home's kinds arrive", ids.isSuperset(of: ["python-cache", "ollama", "trash", "other", "build-output", "project-packages"]), "\(ids)")
        sameAsTerminal(runner, "made home")

        // A clear, with one folder in use: it is refused, the others go.
        let holder = Process()
        holder.executableURL = URL(fileURLWithPath: "/usr/bin/tail")
        holder.arguments = ["-f", "\(home)/.cache/Python\(home)/src/held/c.cpython-312.pyc"]
        holder.standardOutput = FileHandle.nullDevice
        try? holder.run()
        defer { holder.terminate() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        store.scan()
        wait(90) { store.phase == .ready }
        let held = store.kind("python-cache")?.items.first { $0.inUse != nil }
        check("a folder a program holds is shown in use", held?.name.hasSuffix("/held") == true, "\(store.kind("python-cache")?.items.map(\.inUse) ?? [])")
        // Planned as if it were free, so the command's own refusal is what stops it.
        let everything = store.kind("python-cache")!.items.map(\.id)
        var plan = Plan.kind(store.kind("python-cache")!)!
        plan.steps[0].items = everything
        store.ask(plan)
        store.confirm()
        check("the clear runs the command shown", wait(90) { store.clearing == nil && store.outcome != nil }
              && runner.runs.contains(["clear", "python-cache"] + everything + ["-y", "--json"]), "\(runner.runs.suffix(3))")
        let outcome = store.outcome
        check("the command refuses the folder in use, and says why", outcome?.refused.count == 1 && outcome?.refused[0].why.contains("running tail") == true, "\(String(describing: outcome))")
        check("the dead folder is gone and the held one is not", !files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/gone")
              && files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/held/c.cpython-312.pyc")
              && files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/live/a.cpython-312.pyc"))
        wait(30) { store.kind("python-cache")?.items.count == 1 }
        check("the list is read again after a clear", store.kind("python-cache")?.items.count == 1, "\(store.kind("python-cache")?.items.map(\.name) ?? [])")
        sameAsTerminal(runner, "after the clear")

        // The lock is the command's: a clear while another runs is refused, whoever holds it.
        holder.terminate()
        put(".cache/Python\(home)/src/gone/b.cpython-312.pyc")
        store.scan()
        wait(90) { store.phase == .ready }
        let lock = open(root + "/state/clear.lock", O_CREAT | O_RDWR, 0o600)
        _ = flock(lock, LOCK_EX | LOCK_NB)
        store.ask(Plan.kind(store.kind("python-cache")!))
        store.confirm()
        wait(60) { store.outcome != nil && store.clearing == nil }
        check("a clear during another clear is refused and changes nothing", store.outcome?.errors.first?.contains("another clear is running") == true
              && files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/gone"), "\(String(describing: store.outcome))")
        _ = flock(lock, LOCK_UN); close(lock)

        // Stopping a scan leaves nothing running behind it.
        files.createFile(atPath: root + "/hang", contents: nil)
        try? files.removeItem(atPath: root + "/hang.pid")
        store.scan()
        let started = wait(30) { (try? String(contentsOfFile: root + "/hang.pid", encoding: .utf8))?.isEmpty == false }
        let sleeper = pid_t((try? String(contentsOfFile: root + "/hang.pid", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
        let later = store.leaving(then: {})
        let gone = wait(10) { sleeper > 0 && kill(sleeper, 0) != 0 }
        check("quitting mid-scan stops the scan and what it started", started && !later && gone, "pid \(sleeper)")
        if sleeper > 0, !gone { kill(sleeper, SIGTERM) }
    }

    /// What the command says is free is what macOS's own screens count, asked here the way they ask.
    private static func sameAsFinder(_ report: Contract.Result) {
        let asked = (try? URL(fileURLWithPath: report.home).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        // Room moves while we look, so within half a percent of the disk.
        check("free room is Finder's figure", asked > 0 && abs(asked - report.freeBytes) < report.diskBytes / 200,
              "Finder \(Words.bytes(asked)), zreclaim \(Words.bytes(report.freeBytes))")
    }

    // MARK: This Mac, read only

    private static func realMac(_ command: String) {
        let runner = Zreclaim(path: command)
        let kept = output(runner, ["home", "--kept", "--json"])
        guard kept.exit.status == 0 else {
            print("skip  no kept result on this Mac yet: run `zreclaim home` once to check the real one")
            return
        }
        let lines = kept.lines.filter { $0.hasPrefix("{") }
        var fault = ""
        do { _ = try Contract.parse(lines.last ?? "") } catch { fault = "\(error)" }
        check("this Mac's kept result has every promised field", fault.isEmpty && !lines.isEmpty, fault)
        sameAsTerminal(runner, "this Mac")
        if let line = lines.last, let parsed = try? Contract.parse(line), case .result(let report) = parsed { sameAsFinder(report) }
    }
}
