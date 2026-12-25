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
        check("ages are short", Words.ago(0, now: Date(timeIntervalSince1970: 30)) == "just now" && Words.ago(0, now: Date(timeIntervalSince1970: 7300)) == "2 hours ago" && Words.span(86400) == "24 hours" && Words.span(95 * 86400) == "3 months")
        check("a command line is split as the shell would", Words.split("zreclaim trash '/a b/it'\\''s'") == ["zreclaim", "trash", "/a b/it's"]
              && Words.split("zreclaim clear x ''") == ["zreclaim", "clear", "x", ""], "\(Words.split("zreclaim trash '/a b/it'\\''s'"))")
        for name in ["plain", "a b", "it's", "$HOME;x", "-dash", "new\nline"] {
            check("quoting and splitting undo each other: \(name.debugDescription)", Words.split(Words.quote(name)) == [name])
        }
    }

    private static func parsing() {
        func fault(_ text: String) -> Contract.Fault? {
            do { _ = try Contract.parse(text); return nil } catch { return error as? Contract.Fault }
        }
        check("an unknown schema is refused", fault(#"{"schema":2,"type":"result"}"#) == .schema(2))
        check("and says which side is old", Contract.Fault.schema(2).words == "Needs a newer mac-reclaim" && Contract.Fault.schema(0).words == "Needs a newer zreclaim")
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
        func ids(_ s: Thing.Section) -> [String] { store.rows(s).map(\.id) }
        check("only what may go in bulk is called safe", ids(.safe).allSatisfy { id in store.kinds.first { "k:" + $0.id == id }?.clear?.bulk == true } && !ids(.safe).contains("k:trash"), "\(ids(.safe))")
        check("the only copy stays, and cannot be ticked", ids(.stays).contains("k:claude-transcripts") && store.tick(store.thing("k:claude-transcripts")!) == .off)
        check("the map is the whole used disk", store.things.reduce(0) { $0 + $1.disk } >= store.disk - store.free)

        // S1: "I need 50 GB"
        store.want(50_000_000_000)
        let picked = store.chosen
        check("50 GB ticks everything safe first", store.rows(.safe).flatMap(\.takes).allSatisfy { t in picked.contains { $0.id == t.id } })
        check("then only downloads untouched for two months", picked.filter { $0.section == .call }.allSatisfy { $0.unused(days: 60) && !$0.trash }
              && picked.contains { $0.name == "gemma4:26b" } && !picked.contains { $0.name == "qwen3.6:35b" }, "\(picked.map(\.name))")
        check("nothing in use is ever ticked", !picked.contains { $0.held != nil })
        check("falling short is left short", store.chosenBytes < 50_000_000_000 && store.goal == 50_000_000_000)
        let missing = store.short ?? 0, offered = store.nextToFill(missing)
        check("what is offered to fill it makes room at once", offered.map { !$0.trash && $0.gives >= missing } == true, "\(offered?.name ?? "nothing")")
        if let later = store.things.filter({ $0.section == .call }).flatMap(\.takes).first(where: { $0.trash && $0.gives >= missing }) {
            store.fill(with: later)
            check("what waits in the Trash does not reach the goal", store.short == missing, "\(later.name)")
            store.want(50_000_000_000); store.want(50_000_000_000)
        }
        if let offered { store.fill(with: offered); check("and adding it reaches the goal", store.short == nil && store.goal == 50_000_000_000) }
        store.want(50_000_000_000); store.want(50_000_000_000)
        let plan = Plan(picked, kinds: store.kinds)
        check("the total on the button is what the plan gives back", plan?.gives == store.chosenBytes)
        check("a kind taken whole is asked for by its name", plan?.steps.contains { $0.argv == ["clear", "npm", "-y", "--json"] } == true)
        check("one that lists only part of its items is never asked for whole", plan?.steps.first { $0.kind == "build-output" }?.argv.count == 195,
              "\(plan?.steps.first { $0.kind == "build-output" }?.argv.count ?? 0)")
        check("one that wants names gets names", plan?.steps.first { $0.kind == "ollama" }?.argv == ["clear", "ollama", "nomic-embed-text:latest", "gemma4:26b", "-y", "--json", "--skip-missing"]
              || plan?.steps.first { $0.kind == "ollama" }?.argv == ["clear", "ollama", "gemma4:26b", "nomic-embed-text:latest", "-y", "--json", "--skip-missing"], "\(plan?.steps.first { $0.kind == "ollama" }?.argv ?? [])")
        store.want(50_000_000_000)
        check("pressed again it lets go", store.chosen.isEmpty && store.goal == nil)
        check("a name that starts with a dash goes after --", Plan.clear("installers", ["-a.dmg"]) == ["clear", "installers", "-y", "--json", "--", "-a.dmg"])
        check("the Trash says what it gives, not what it holds", store.thing("k:trash")!.gives == 3_000_000_000 && store.thing("k:trash")!.disk == 38_500_000_000)
        if var report = store.report, let at = report.kinds.firstIndex(where: { $0.id == "trash" }) {
            (report.kinds[at].givesBack, report.kinds[at].givesBackClearable) = (nil, nil)
            let trash = Thing.all(report).first { $0.id == "k:trash" }
            check("and promises nothing when the command cannot tell", trash?.unknown == true && trash?.gives == 0 && trash?.disk == 38_500_000_000)
        }

        // S5: into a folder, and what a tick on it takes
        let movies = "p:/Users/sam/Movies", takes = movies + "/Screen recordings"
        store.go(movies, takes)
        check("a folder opens to what is in it", store.shown?.name == "Screen recordings" && store.kids(store.shown!).count == 3, "\(store.trail)")
        let clip = store.thing(takes + "/demo-take-1.mov")!
        store.toggle(clip)
        check("a file inside is ticked, and its folders show it", store.tick(clip) == .all && store.tick(store.thing(takes)!) == .some && store.tick(store.thing(movies)!) == .some)
        store.toggle(store.thing(takes)!)
        check("a ticked folder takes what is in it, once", store.chosen.map(\.id) == [takes] && store.tick(clip) == .all, "\(store.chosen.map(\.id))")
        store.toggle(clip)
        check("unticking a file in it lets the folder go", store.chosen.isEmpty)
        store.query = "take-1"
        check("a file seen in a folder is found by its name", store.rows.map(\.id) == [clip.id], "\(store.rows.map(\.id))")
        store.query = ""
        let recorder = store.thing(movies + "/OBS")!
        store.toggle(recorder)
        check("a folder a program holds cannot be ticked, and names the program", store.chosen.isEmpty && recorder.holders == ["OBS"])
        store.go("p:/Users/sam/Code/local-models")
        store.toggle(store.thing("p:/Users/sam/Code/local-models/.venv")!)
        check("what a clear knows is cleared, not moved to the Trash", Plan(store.chosen, kinds: store.kinds)?.steps.map(\.argv) == [["clear", "project-packages", "~/Code/local-models/.venv", "-y", "--json"]])
        store.untickAll()
        store.go("p:/Users/sam/Library/Application Support/Claude")
        check("a folder macOS will not show says so", store.look(store.shown!) == .refused("macOS keeps this folder closed") && store.closed.count == 1)

        store.toggle(store.thing("k:npm")!)
        store.ask()
        store.readOnly = true
        store.confirm()
        check("looking only clears nothing", store.clearing == nil && store.receipt?.went.isEmpty == true && store.receipt?.stayed.first?.why == "Looking only")

        clearing()
        changing()
        reporting()

        let scanning = posed(.init(kept: nil, scan: [Fixtures.start()], scanHangs: true))
        check("with no kept result it scans at once", scanning.scanStarted != nil && scanning.report?.groups.count == 5)
        check("and the rest is not called macOS before it is measured", scanning.things.first?.name == "Not measured yet", scanning.things.first?.name ?? "")

        let half = posed(.init(scan: [Fixtures.start(), Fixtures.kindLine(Fixtures.kinds()[2])], scanHangs: true))
        half.scan()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        check("a rescan keeps the other rows, dimmed, until each is measured", half.kinds.count == 15 && !half.stale.contains("k:uv") && half.stale.contains("k:npm"))
        half.toggle(half.thing("k:npm")!)
        half.ask()
        check("nothing is asked while a scan runs", half.asking == nil)

        let cut = posed(.init(scan: [Fixtures.start()]))
        cut.scan()
        wait(5) { cut.scanStarted == nil }
        check("a scan that ends without its result is a failure", { if case .failed = cut.phase { return true }; return false }(), "\(cut.phase)")

        check("a missing command says so", posed(.init(missing: true)).phase == .missing)
        check("another schema shows no figures", posed(.init(kept: [#"{"schema":2,"type":"result"}"#])).phase == .incompatible("Needs a newer mac-reclaim"))
    }

    /// S3 and S6: the receipt, stopping, and changing one's mind.
    private static func clearing() {
        let npm = Fixtures.cleared("npm", done: ["cache"], freed: 11.7)
        let hf = Fixtures.cleared("huggingface", done: ["openai/whisper-large-v3-turbo"], freed: 0, trashed: 1.6, to: "trash", after: 11.7)
        let store = posed(.init(clear: ["npm": [npm], "huggingface": [hf]], after: [Fixtures.result(Fixtures.kinds().filter { $0["id"] as? String != "npm" }, free: 334.4)]))
        store.toggle(store.thing("k:npm")!)
        store.toggle(store.thing("i:huggingface\u{0}openai/whisper-large-v3-turbo")!)
        store.go("p:/Users/sam/Movies")
        store.toggle(store.thing("p:/Users/sam/Movies/TV")!)
        store.ask()
        check("what is gone at once goes before what can be put back", store.asking?.steps.map(\.trash) == [false, true, true])
        store.confirm()
        wait(5) { store.receipt != nil }
        wait(1) { store.report?.kinds.count == 14 }
        let receipt = store.receipt
        check("the receipt names each thing", receipt?.went.map(\.name) == ["npm cache", "openai/whisper-large-v3-turbo", "TV"], "\(receipt?.went.map(\.name) ?? [])")
        check("and says the change in free room, not the sum of sizes", receipt?.freed == 11_700_000_000, "\(receipt?.freed ?? 0)")
        check("what is in the Trash is counted apart", receipt?.waiting.count == 2 && receipt?.promised == 11_700_000_000)
        check("the ticks are gone with it", store.chosen.isEmpty)
        store.putBack(["t1"])
        wait(5) { store.settling.isEmpty }
        check("put back is said on the receipt", store.receipt?.went.contains { $0.trash == "t1" && $0.after == "Put back" } == true)

        var few = Receipt(); few.gain = 2_000_000
        check("a few megabytes are no change", few.freed == 0)

        let held = posed(.init(clear: ["npm": [npm]], clearHangs: true))
        held.want(0); held.ask(); held.confirm()
        held.stopClearing()
        check("a stop waits for the thing it is on", held.clearing?.stopping == true && held.receipt == nil)
        let stopped = posed(.init(clear: ["npm": [npm], "go-build": [Fixtures.cleared("go-build", done: ["cache"], freed: 7.8)]]))
        stopped.toggle(stopped.thing("k:npm")!); stopped.toggle(stopped.thing("k:go-build")!)
        stopped.ask(); stopped.confirm(); stopped.stopClearing()
        wait(5) { stopped.receipt != nil }
        check("then the rest is still here, and said to be", stopped.receipt?.went.count == 1 && stopped.receipt?.stayed.map(\.why) == ["Stopped, still here"] && stopped.receipt?.stopped == true, "\(String(describing: stopped.receipt))")

        let locked = Fixtures.json(["schema": 1, "ok": false, "code": "locked", "error": "another clear is running, nothing cleared"])
        let busy = posed(.init(clear: ["npm": [locked], "go-build": [locked]]))
        busy.toggle(busy.thing("k:npm")!); busy.toggle(busy.thing("k:go-build")!)
        busy.ask(); busy.confirm()
        wait(5) { busy.receipt != nil }
        check("a clear refused by another is told for every thing", busy.receipt?.went.isEmpty == true && busy.receipt?.stayed.count == 2)
        check("one reason for several things is said once", busy.receipt?.kept.count == 1 && busy.receipt?.kept.first?.names.count == 2)
        check("and its ticks stand, to try again", busy.chosen.count == 2)

        let past = posed(.init(trashed: [Fixtures.waiting("/Users/sam/x", 1, id: "a", days: 8), Fixtures.waiting("/Users/sam/y", 1, id: "b", state: "gone")],
                               history: [Fixtures.past("clear", "npm cache", 11.7, days: 1, done: [("cache", 11.7, nil)])]))
        past.page = .past
        wait(5) { past.past?.isEmpty == false }
        check("Cleared lists what was cleared, and what still waits", past.past?.count == 1 && past.trashed.map(\.id) == ["a"] && past.trashed[0].due)
    }

    private static func edited(_ line: String, _ change: (inout [String: Any]) -> Void) -> String {
        var object = (try! JSONSerialization.jsonObject(with: Data(line.utf8))) as! [String: Any]
        change(&object)
        return Fixtures.json(object)
    }

    /// The Mac changes between a tick and a clear. Nothing goes that was not ticked, or not any more.
    private static func changing() {
        func fake(_ store: Store) -> Fixtures.Fake { store.runner as! Fixtures.Fake }
        func model(_ id: String, _ days: Double, inUse: String? = nil) -> [String: Any] {
            Fixtures.kind("ollama", "Ollama models", "download_again", 17, "Download again", items: [Fixtures.item("ollama", id, 17, path: "", days: days, inUse: inUse)], pick: true)
        }
        func others(_ kind: [String: Any]) -> [[String: Any]] { Fixtures.kinds().filter { $0["id"] as? String != kind["id"] as? String } + [kind] }

        let all = posed()
        all.toggle(all.thing("k:python-cache")!)
        let argv = Plan(all.chosen, kinds: all.kinds)?.steps.first?.argv ?? []
        check("every folder of a kind is still asked for by name, and one that vanished holds up none", argv.count == 8 && argv.contains("--skip-missing") && argv.contains("~/.cache/Python/old-site"), "\(argv)")

        let one = posed(.init(kept: [Fixtures.result(others(model("old:7b", 183)))], scan: [Fixtures.result(others(model("new:7b", 0)))]))
        one.toggle(one.thing("k:ollama")!)
        let had = one.chosen.count
        one.scan()
        wait(5) { one.scanStarted == nil }
        check("a new model does not take over the tick of the one it replaced", had == 1 && one.chosen.isEmpty, "\(one.chosen.map(\.name))")

        let movies = "\(Fixtures.home)/Movies", folder = posed(.init(scan: [Fixtures.result()]))
        folder.go("p:" + movies)
        folder.toggle(folder.thing("p:\(movies)/trailer.mov")!)
        folder.toggle(folder.thing("p:\(movies)/TV")!)
        fake(folder).scenario.looks[movies] = Fixtures.looked(movies, [
            Fixtures.entry(movies + "/trailer.mov", 5, verdict: "stays", code: "in-use", why: "running IINA", held: ["IINA"]), Fixtures.entry(movies + "/TV", 4, folder: true)])
        folder.scan()
        wait(5) { folder.scanStarted == nil && folder.checking.isEmpty }
        check("what is ticked in a folder is looked at again after a scan", folder.chosen.map(\.name) == ["TV"] && folder.chosenBytes == 4_000_000_000, "\(folder.chosen.map(\.name))")

        let held = Fixtures.result(others(Fixtures.kind("npm", "npm cache", "comes_back", 11.7, "Slower next install", items: [Fixtures.item("npm", "cache", 11.7, inUse: "running npm")], tool: "npm")))
        let open = posed()
        open.toggle(open.thing("k:npm")!); open.toggle(open.thing("k:go-build")!)
        open.ask()
        fake(open).scenario.kept = [held]
        open.load(after: true)
        wait(5) { open.asking?.steps.count == 1 }
        check("an open question loses what is in use by now", open.asking?.steps.map(\.kind) == ["go-build"], "\(open.asking?.steps.map(\.name) ?? [])")

        let late = posed(.init(clear: ["homebrew": [Fixtures.cleared("homebrew", done: ["cache"], freed: 3)], "go-build": [Fixtures.cleared("go-build", done: ["cache"], freed: 7.8)],
                                       "npm": [Fixtures.cleared("npm", done: ["cache"], freed: 11.7)]], after: [held]))
        ["k:npm", "k:go-build", "k:homebrew"].forEach { late.toggle(late.thing($0)!) }
        late.ask()
        if var plan = late.asking { plan.steps.sort { $0.gives < $1.gives }; late.asking = plan }
        late.confirm()
        wait(5) { late.receipt != nil }
        check("a step whose thing came into use since the first is not run", !fake(late).runs.contains { $0.starts(with: ["clear", "npm"]) } && late.receipt?.went.count == 2 && late.receipt?.stayed.first?.why == "running npm", "\(String(describing: late.receipt))")

        let cut = posed(.init(kept: [Fixtures.result(others(model("big:7b", 90)))], scan: [Fixtures.start(), Fixtures.kindLine(model("big:7b", 90, inUse: "loaded in Ollama"))]))
        cut.toggle(cut.thing("k:ollama")!)
        cut.scan()
        wait(5) { cut.scanStarted == nil }
        check("a scan that broke off still lets go of what it found in use", cut.chosen.isEmpty, "\(cut.chosen.map(\.name))")

        let goal = posed(.init(scan: [Fixtures.result(Fixtures.kinds().filter { $0["id"] as? String != "npm" })]))
        goal.want(0)
        goal.scan()
        wait(5) { goal.scanStarted == nil }
        check("a goal is asked again of the new figures", goal.goal == 0 && !goal.chosen.isEmpty && !goal.chosen.contains { $0.id == "k:npm" })

        let stop = posed(.init(clearHangs: true))
        stop.toggle(stop.thing("i:ollama\u{0}gemma4:26b")!); stop.toggle(stop.thing("i:ollama\u{0}nomic-embed-text:latest")!)
        stop.ask(); stop.confirm()
        let offered = stop.canStop
        stop.stopClearing()
        check("a stop reaches a command that has several models left", offered && fake(stop).stopped == ["clear"], "\(offered) \(fake(stop).stopped)")

        let leave = posed(.init(clear: ["npm": [Fixtures.cleared("npm", done: ["cache"], freed: 11.7)], "go-build": [Fixtures.cleared("go-build", done: ["cache"], freed: 7.8)]]))
        leave.toggle(leave.thing("k:npm")!); leave.toggle(leave.thing("k:go-build")!)
        leave.ask(); leave.confirm()
        var left = false
        let waits = leave.leaving { left = true }
        wait(5) { left }
        check("closing the window lets a confirmed clear finish", waits && left && leave.receipt?.went.count == 2 && leave.receipt?.stopped == false, "\(String(describing: leave.receipt))")
    }

    /// What is promised and what is reported, where the command knows less or did less than all.
    private static func reporting() {
        let downloads = "\(Fixtures.home)/Movies", dmg = "Some-Editor-With-A-Very-Long-Product-Name-arm64-universal-installer-4.12.0-beta.3.dmg"
        var looks = Fixtures.looks
        looks[downloads] = Fixtures.looked(downloads, [Fixtures.entry(downloads + "/" + dmg, 0.4, verdict: "clear", why: "Download again", command: "zreclaim clear installers " + dmg)])
        let twice = posed(.init(clear: ["installers": [Fixtures.cleared("installers", done: [dmg], freed: 0, trashed: 0.4, to: "trash")]], looks: looks))
        twice.toggle(twice.thing("k:installers")!)
        twice.go("p:" + downloads)
        let alias = twice.thing("p:\(downloads)/\(dmg)")!
        twice.toggle(alias)
        check("an installer ticked in its folder goes to the Trash too, and counts once", alias.trash && twice.chosen.count == 1 && twice.chosenLater == 400_000_000)
        twice.ask(); twice.confirm()
        wait(5) { twice.receipt != nil }
        check("and no row of it stays ticked", twice.ticked.isEmpty, "\(twice.ticked.keys)")

        var ollama = Fixtures.kinds().first { $0["id"] as? String == "ollama" }!, items = ollama["items"] as! [[String: Any]]
        items[0]["gives_back"] = NSNull()
        ollama["items"] = items
        let blind = posed(.init(kept: [Fixtures.result([ollama])]))
        blind.toggle(blind.thing("i:ollama\u{0}gemma4:26b")!)
        check("a size that is not known promises nothing", blind.chosen.first?.unknown == true && blind.chosenBytes == 0 && blind.chosen[0].disk == 17_000_000_000)

        let uv = Fixtures.kind("uv", "uv cache", "comes_back", 12.3, "Slower next install", items: [Fixtures.item("uv", "cache", 12.3)], tool: "uv cache prune", frees: "part")
        let pruned = edited(Fixtures.cleared("uv", done: ["cache"], freed: 1)) { $0["gives_back"] = 12_300_000_000 }
        let part = posed(.init(kept: [Fixtures.result([uv])], clear: ["uv": [pruned]]))
        part.toggle(part.thing("k:uv")!); part.ask(); part.confirm()
        wait(5) { part.receipt != nil }
        check("a tool that keeps what is linked is said to have cleared what came back", part.receipt?.promised == 1_000_000_000 && part.receipt?.freed == 1_000_000_000, "\(String(describing: part.receipt))")

        let broke = edited(Fixtures.cleared("android-emulators", done: [], freed: 0, to: "trash", failed: [["id": "Pixel_9_API_36", "why": "Permission denied"]])) {
            $0["moved"] = [["id": "Pixel_9_API_36", "trash_id": "t9"]]
        }
        let half = posed(.init(clear: ["android-emulators": [broke]],
                               answers: ["put-back": Fixtures.json(["schema": 1, "type": "put-back", "ok": true, "refused": [Any](), "done": [["id": "t9", "path": "/x", "missing": ["/a/Pixel.avd"]]]])]))
        half.toggle(half.thing("k:android-emulators")!); half.ask(); half.confirm()
        wait(5) { half.receipt != nil }
        check("what moved in part can be put back, and is said to be in part", half.receipt?.waiting.map(\.trash) == ["t9"] && half.receipt?.went.first?.part == true && half.receipt?.stayed.count == 1, "\(String(describing: half.receipt))")
        half.putBack(["t9"])
        wait(5) { half.settling.isEmpty }
        check("a put-back that lacked something says what", half.receipt?.went.first?.after == "Put back in part" && half.trouble?.contains("Pixel.avd") == true, half.trouble ?? "")

        let emptied = Fixtures.json(["schema": 1, "type": "emptied", "ok": true, "refused": [Any](), "gone": ["t1"], "freed_bytes": 2_000_000_000, "free_bytes": 400_000_000_000])
        let away = posed(.init(clear: ["huggingface": [Fixtures.cleared("huggingface", done: ["openai/whisper-large-v3-turbo"], freed: 0, trashed: 1.6, to: "trash")]], answers: ["empty": emptied]))
        away.toggle(away.thing("i:huggingface\u{0}openai/whisper-large-v3-turbo")!); away.ask(); away.confirm()
        wait(5) { away.receipt != nil }
        away.empty(["other"])
        wait(5) { away.settling.isEmpty }
        check("emptying something else leaves this receipt's figure alone", away.receipt?.freed == 0 && away.receipt?.waiting.count == 1)
        away.empty(["t1"])
        wait(5) { away.settling.isEmpty }
        check("what Finder had already removed is not called emptied, and the gain is the measured one", away.receipt?.went.first?.after == "Gone already" && away.receipt?.freed == 2_000_000_000, "\(String(describing: away.receipt))")
    }

    // MARK: Keys

    private static func keys() {
        let store = posed()
        let look = LookStore(UserDefaults(suiteName: "dev.mac-reclaim.selftest")!)
        func press(_ code: UInt16, _ letter: String = "", command: Bool = false, held: Bool = false) {
            let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: command ? .command : [], timestamp: 0, windowNumber: 0,
                                     context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: held, keyCode: code)!
            _ = KeyMap.handle(e, store: store, look: look, typing: false)
        }
        press(125); press(125)
        check("arrows walk the list", store.trail == [store.rows[1].id], "\(store.trail)")
        store.go("k:ollama")
        press(124); press(125); press(49, " ")
        check("right goes in, down moves there, space ticks", store.chosen.count == 1 && store.chosen[0].id.hasPrefix("i:ollama"), "\(store.chosen.map(\.name)) \(store.inner ?? "")")
        press(36, "\r", command: true)
        check("command return asks, and clears nothing yet", store.asking != nil && store.clearing == nil)
        press(36, "\r", command: true, held: true)
        check("and a key held down does not answer its own question", store.asking != nil && store.clearing == nil)
        press(53)
        check("escape closes the question", store.asking == nil && !store.trail.isEmpty)
        press(53); press(53)
        check("escape comes back out, a step at a time", store.trail.isEmpty && store.inner == nil)
        press(0, "2", command: true)
        check("command 2 asks for 50 GB", store.goal == 50_000_000_000)
        press(0, "=", command: true)
        let bigger = look.size == .large
        press(0, "0", command: true)
        check("size steps and comes back", bigger && look.size == .medium)
        press(0, ",", command: true)
        let opened = store.overlay == .settings
        press(53)
        check("command comma opens Settings and escape shuts it", opened && store.overlay == nil)
        store.query = "gemma"
        check("search finds a thing inside another", store.rows.map(\.name) == ["gemma4:26b"], "\(store.rows.map(\.name))")
        press(53)
        check("escape clears the search", store.query.isEmpty)
        store.ask()
        store.scan()
        check("a scan drops a question asked of the old figures", store.asking == nil)
        check("every listed key has words", KeyMap.listed.allSatisfy { !$0.title.isEmpty && !$0.keys.isEmpty })

        let boxes = TreeMap.lay([6, 6, 4, 3, 2, 2, 1], in: CGRect(x: 0, y: 0, width: 600, height: 400))
        let apart = boxes.indices.allSatisfy { i in boxes.indices.allSatisfy { j in i == j || boxes[i].insetBy(dx: 0.01, dy: 0.01).intersection(boxes[j]).isEmpty } }
        check("the blocks fill the map, by size, and none covers another", abs(boxes.reduce(0) { $0 + $1.width * $1.height } - 240_000) < 1
              && abs(boxes[0].width * boxes[0].height - 60_000) < 1 && apart)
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
        let added = lists["added"] as? [String: [String]] ?? [:]
        check("and on the fields added since", Contract.added.allSatisfy { Set(added[$0.key] ?? []) == Set($0.value) }, "\(added)")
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
            for item in kind.items.prefix(20) {
                guard let command = item.command, !item.id.hasPrefix("-") else { continue }
                let argv = ["zreclaim"] + Plan.clear(kind.id, [item.id])
                if argv.map(Words.quote).joined(separator: " ") != command + " -y --json" { odd.append(command) }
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
        check("an empty home opens with nothing and no error", empty.phase == .ready && empty.things.allSatisfy { $0.takes.isEmpty },
              "\(empty.phase) \(empty.report?.kinds.map(\.id) ?? [])")

        let store = Store(runner: runner)
        store.open()
        wait(90) { store.phase == .ready }
        check("a first open scans, through the installed command", store.phase == .ready, "\(store.phase)")
        check("its first line names the disk and the groups", runner.lines.first.map { if case .start = try? Contract.parse($0) { return true }; return false } == true, runner.lines.first ?? "")
        check("mac-reclaim is named as the one who scanned", store.report?.by == "mac-reclaim", store.report?.by ?? "")
        let ids = Set(store.report?.kinds.map(\.id) ?? [])
        check("the made home's kinds arrive", ids.isSuperset(of: ["python-cache", "ollama", "trash", "other", "build-output", "project-packages"]), "\(ids)")
        sameAsTerminal(runner, "made home")

        func kind(_ id: String) -> Contract.Kind? { store.kinds.first { $0.id == id } }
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
        let held = kind("python-cache")?.items.first { $0.inUse != nil }
        check("a folder a program holds is shown in use", held?.name.hasSuffix("/held") == true, "\(kind("python-cache")?.items.map(\.inUse) ?? [])")
        // Planned as if it were free, so the command's own refusal is what stops it.
        let everything = kind("python-cache")!.items.map(\.id)
        var plan = Plan([Thing(id: "k:python-cache", section: .safe, name: "Python", gives: 0, disk: 0, act: .clear(kind: "python-cache", item: nil))], kinds: store.kinds)!
        plan.steps[0].argv = Plan.clear("python-cache", everything)
        store.asking = plan
        store.confirm()
        check("the clear runs the command shown", wait(90) { store.clearing == nil && store.receipt != nil }
              && runner.runs.contains(plan.steps[0].argv), "\(runner.runs.suffix(3))")
        let receipt = store.receipt
        check("the command refuses the folder in use, and says why", receipt?.stayed.count == 1 && receipt?.stayed[0].why?.contains("running tail") == true, "\(String(describing: receipt))")
        check("the dead folder is gone and the held one is not", !files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/gone")
              && files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/held/c.cpython-312.pyc")
              && files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/live/a.cpython-312.pyc"))
        wait(30) { kind("python-cache")?.items.count == 1 }
        check("the list is read again after a clear", kind("python-cache")?.items.count == 1, "\(kind("python-cache")?.items.map(\.name) ?? [])")
        sameAsTerminal(runner, "after the clear")

        // The lock is the command's: a clear while another runs is refused, whoever holds it.
        holder.terminate()
        put(".cache/Python\(home)/src/gone/b.cpython-312.pyc")
        store.scan()
        wait(90) { store.phase == .ready }
        let lock = open(root + "/state/clear.lock", O_CREAT | O_RDWR, 0o600)
        _ = flock(lock, LOCK_EX | LOCK_NB)
        store.untickAll()
        store.want(0)
        store.ask()
        store.confirm()
        wait(60) { store.receipt != nil && store.clearing == nil }
        check("a clear during another clear is refused and changes nothing", store.receipt?.stayed.first?.why?.contains("another clear is running") == true
              && files.fileExists(atPath: "\(home)/.cache/Python\(home)/src/gone"), "\(String(describing: store.receipt))")
        _ = flock(lock, LOCK_UN); close(lock)

        // Into a folder, a file to the Trash, and back again, all through the real command.
        store.scan()
        wait(90) { store.phase == .ready }
        let videos = "p:\(home)/Videos"
        if store.thing(videos) == nil { check("the made home's largest folder is a row", false, "\(store.things.map(\.id))") }
        else {
            store.go(videos)
            wait(30) { store.look(store.thing(videos)!) != .reading }
            guard let clip = store.thing(videos + "/clip") else { check("the command looks inside it", false, "\(String(describing: store.look(store.thing(videos)!)))"); return }
            check("the command looks inside it", clip.disk > 0)
            store.untickAll()
            store.toggle(clip)
            store.ask()
            store.confirm()
            wait(60) { store.receipt != nil && store.clearing == nil }
            let id = store.receipt?.went.first?.trash
            check("a ticked file goes to the Trash", id != nil && !files.fileExists(atPath: "\(home)/Videos/clip"), "\(String(describing: store.receipt))")
            wait(30) { store.trashed.contains { $0.id == id } }
            check("and is listed there", store.trashed.contains { $0.id == id })
            if let id { store.putBack([id]) }
            wait(60) { store.settling.isEmpty && files.fileExists(atPath: "\(home)/Videos/clip") }
            check("and comes back to where it was", files.fileExists(atPath: "\(home)/Videos/clip"), store.trouble ?? "")
        }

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
