import ClaudeMacKit
import Foundation
import SwiftUI

/// Everything the window shows, and the only place that runs the command.
@MainActor
final class Store: ObservableObject {
    enum Phase: Equatable {
        /// Reading the kept result.
        case loading
        case ready
        case scanning
        /// `zreclaim` is not installed.
        case missing
        /// The command and this build do not speak the same JSON.
        case incompatible(String)
        case failed(String)
    }
    struct Clearing: Equatable {
        var plan: Plan
        var at = 0
        var started: Date
        var stopping = false
        var receipt = Receipt()
    }
    enum Overlay: Equatable { case settings, keys }
    enum Page: Equatable { case now, past }
    enum Tick { case off, none, some, all }
    /// What a folder holds, asked for when it is opened.
    enum Look: Equatable { case reading, read([Thing], hidden: Int), refused(String) }

    @Published private(set) var phase = Phase.loading
    /// The kept result, or the one being built by a scan.
    @Published private(set) var report: Contract.Result? {
        didSet {
            things = report.map(Thing.all) ?? []
            // On a first scan the rest of the disk is unknown until every kind has answered.
            if firstScan, let at = things.firstIndex(where: { $0.id == Thing.outside }) { things[at].name = "Not measured yet"; things[at].stays = "Still scanning" }
            reindex()
        }
    }
    private var firstScan = false
    @Published private(set) var things: [Thing] = []
    @Published private(set) var looks: [String: Look] = [:] { didSet { reindex() } }
    /// Folders macOS keeps closed until it is told otherwise.
    @Published private(set) var closed: Set<String> = []
    /// Kinds still showing their kept figures while a scan runs.
    @Published private(set) var stale: Set<String> = []
    @Published private(set) var scanStarted: Date?
    @Published private(set) var measured = 0

    /// What goes, by id. The thing is kept with it, so a folder can be closed with its ticks standing.
    @Published private(set) var ticked: [String: Thing] = [:]
    /// The room asked for: nil when nothing is, 0 for "safe only".
    @Published private(set) var goal: Int64?
    @Published var asking: Plan?
    @Published private(set) var clearing: Clearing?
    @Published var receipt: Receipt?

    @Published var page = Page.now { didSet { if page == .past && oldValue != .past { loadPast() } } }
    @Published private(set) var past: [Contract.Past]?
    @Published private(set) var trashed: [Contract.TrashedItem] = []
    /// A put-back or an empty on its way, by the ids it takes.
    @Published private(set) var settling: Set<String> = []
    @Published var trouble: String?

    /// Where the right side is: the row picked on the left, then each folder gone into.
    @Published private(set) var trail: [String] = []
    /// The row of the right side the keyboard is on.
    @Published var inner: String?
    @Published var query = "" { didSet { if query != oldValue, let top = trail.first, !rows.contains(where: { $0.id == top }) { trail = []; inner = nil } } }
    @Published var overlay: Overlay?
    @Published private(set) var version = ""

    /// Looking only: nothing is cleared. For pictures and rehearsals of the real disk.
    var readOnly = false
    let runner: Runner
    /// Finder and Quick Look, which a run out of sight must not open.
    var reveal: (URL) -> Void = { _ in }
    var preview: (URL) -> Void = { _ in }
    var copy: (String) -> Void = { _ in }
    var focusSearch: () -> Void = {}

    private var index: [String: Thing] = [:]
    private var scanJob: Running?
    private var loadJob: Running?
    private var lookJobs: [String: Running] = [:]
    private var gotResult = false
    private var refusal: Contract.Refusal?
    private var whenCleared: (() -> Void)?

    init(runner: Runner) { self.runner = runner }

    var busy: Bool { scanStarted != nil || clearing != nil || !settling.isEmpty }
    var kinds: [Contract.Kind] { report?.kinds ?? [] }
    var free: Int64 { report?.freeBytes ?? 0 }
    var disk: Int64 { max(report?.diskBytes ?? 0, 1) }

    // MARK: Things

    private func reindex() {
        index = [:]
        func add(_ thing: Thing) { index[thing.id] = thing; thing.kids.forEach(add) }
        things.forEach(add)
        for case .read(let found, _) in looks.values { found.forEach { if index[$0.id] == nil { index[$0.id] = $0 } } }
    }
    func thing(_ id: String?) -> Thing? { id.flatMap { index[$0] } }
    /// The thing whose details are on the right.
    var shown: Thing? { thing(trail.last) }
    func look(_ thing: Thing) -> Look? { thing.folder ? thing.path.flatMap { looks[$0] } : nil }
    func kids(_ thing: Thing) -> [Thing] {
        if case .read(let found, _) = look(thing) { return found }
        // What has waited longest first, where age is the reason to let it go.
        return thing.section == .call ? thing.kids.sorted { ($0.used ?? .infinity, -$0.gives) < ($1.used ?? .infinity, -$1.gives) } : thing.kids
    }

    /// The rows on the left. With a search, a thing shows when it matches, else the parts of it that do.
    var rows: [Thing] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return things }
        func hit(_ text: String) -> Bool { let t = text.lowercased(); return words.allSatisfy(t.contains) }
        return things.flatMap { thing in hit(thing.name) ? [thing] : thing.kids.filter { hit("\(thing.name) \($0.name) \($0.path ?? "")") } }
    }
    func rows(_ section: Thing.Section) -> [Thing] { rows.filter { $0.section == section } }

    // MARK: Ticks

    /// The folder above this one that is ticked, which takes it along.
    private func above(_ thing: Thing) -> Thing? {
        guard let path = thing.path, case .trash = thing.act else { return nil }
        return ticked.values.first { t in if case .trash(let p) = t.act { return path.hasPrefix(p + "/") }; return false }
    }
    private func below(_ thing: Thing) -> [Thing] {
        guard thing.folder, let path = thing.path else { return [] }
        return ticked.values.filter { $0.path?.hasPrefix(path + "/") == true && $0.id.hasPrefix("p:") }
    }
    /// What is ticked in this thing.
    func ticks(in thing: Thing) -> [Thing] {
        if let own = ticked[thing.id] { return [own] }
        return thing.kids.compactMap { ticked[$0.id] } + below(thing)
    }
    func tick(_ thing: Thing) -> Tick {
        if ticked[thing.id] != nil || above(thing) != nil { return .all }
        let takes = thing.takes
        if takes.isEmpty { return below(thing).isEmpty ? .off : .some }
        let on = takes.filter { ticked[$0.id] != nil }.count
        return on == takes.count ? .all : on > 0 || !below(thing).isEmpty ? .some : .none
    }
    func toggle(_ thing: Thing) {
        guard clearing == nil else { return }
        goal = nil
        receipt = nil
        if let over = above(thing) { ticked[over.id] = nil; return }
        let takes = thing.takes
        if takes.isEmpty { open(thing); return }
        if tick(thing) == .all { takes.forEach { ticked[$0.id] = nil } } else { put(takes) }
    }
    private func put(_ list: [Thing]) {
        for thing in list { below(thing).forEach { ticked[$0.id] = nil }; ticked[thing.id] = thing }
    }
    func toggle(_ section: Thing.Section) {
        guard clearing == nil else { return }
        let all = things.filter { $0.section == section }.flatMap(\.takes)
        goal = nil
        receipt = nil
        if all.allSatisfy({ ticked[$0.id] != nil }) { all.forEach { ticked[$0.id] = nil } } else { put(all) }
    }
    func tickUnused(_ thing: Thing) { goal = nil; put(unused(thing)) }
    func unused(_ thing: Thing) -> [Thing] { (kids(thing).isEmpty ? [thing] : kids(thing)).flatMap(\.takes).filter { $0.unused(days: 90) } }
    func untickAll() { ticked = [:]; goal = nil }
    /// The same thing can be ticked as a cache and as the folder it lives in. It counts once.
    var chosen: [Thing] {
        var seen: Set<String> = []
        return ticked.values.sorted { $0.gives != $1.gives ? $0.gives > $1.gives : $0.id < $1.id }.filter { thing in
            switch thing.act {
            case .clear(let kind, let item): return seen.insert("\(kind)\u{0}\(item ?? "")").inserted
            case .trash(let path): return seen.insert(path).inserted
            case nil: return false
            }
        }
    }
    var chosenBytes: Int64 { chosen.reduce(0) { $0 + $1.gives } }
    /// The part of it that is only free once the Trash is emptied.
    var chosenLater: Int64 { chosen.filter(\.trash).reduce(0) { $0 + $1.gives } }

    /// "I need 50 GB". Pressed again, it lets go.
    func want(_ bytes: Int64) {
        guard clearing == nil else { return }
        receipt = nil
        if goal == bytes { untickAll(); return }
        ticked = [:]
        put(Goal.pick(things, bytes: bytes == 0 ? nil : bytes, kinds: kinds))
        goal = bytes
    }

    // MARK: Going in and out

    func open(_ thing: Thing) {
        if clearing != nil { return }
        page = .now
        receipt = nil
        inner = nil
        trail = [thing.id]
        lookInto(thing)
    }
    func enter(_ thing: Thing) {
        guard clearing == nil else { return }
        receipt = nil
        inner = nil
        trail.append(thing.id)
        lookInto(thing)
    }
    /// Back to one of the names above the details; -1 is the whole disk.
    func up(to at: Int) { inner = nil; trail = Array(trail.prefix(at + 1)) }
    func canEnter(_ thing: Thing) -> Bool { thing.folder || !thing.kids.isEmpty }

    /// Asks what is in a folder, once.
    func lookInto(_ thing: Thing, again: Bool = false) {
        guard thing.folder, let path = thing.path, again || looks[path] == nil || looks[path] == .reading && lookJobs[path] == nil else { return }
        looks[path] = .reading
        var answer: Look?
        lookJobs[path] = runner.start(["look", "--json", "--", path], line: { [weak self] text in
            MainActor.assumeIsolated {
                guard let self else { return }
                do {
                    switch try Contract.parse(text) {
                    case .looked(let l): answer = .read(Thing.inside(l), hidden: max(l.entriesTotal - l.entries.count, 0))
                    case .refusal(let r): if r.code == "no-access" { self.closed.insert(path); answer = .refused("macOS keeps this folder closed") } else { answer = .refused(Words.said(r.error)) }
                    default: break
                    }
                } catch { answer = .refused((error as? Contract.Fault)?.words ?? "Could not read zreclaim") }
            }
        }, done: { [weak self] exit in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.lookJobs[path] = nil
                self.looks[path] = answer ?? .refused(exit.status == 2 ? "Needs a newer zreclaim" : exit.complaint.isEmpty ? "Could not look inside" : exit.complaint)
            }
        })
    }

    /// Asks again whether a program still holds this.
    func lookAgain(_ thing: Thing) {
        if thing.id.hasPrefix("p:"), trail.count > 1, let over = self.thing(trail[trail.count - 2]) { lookInto(over, again: true) } else { scan() }
    }

    // MARK: Reading

    /// Opens on the kept result at once; scans only when there is none.
    func open() {
        guard !runner.path.isEmpty else { phase = .missing; return }
        _ = runner.start(["-V"], line: { [weak self] text in
            MainActor.assumeIsolated { if text.hasPrefix("zreclaim ") { self?.version = String(text.dropFirst(9)) } }
        }, done: { _ in })
        load()
        loadPast()
    }

    /// Reads the kept result, which never scans.
    func load(after clear: Bool = false) {
        guard loadJob == nil || clear else { return }
        var seen = false, refused: Contract.Refusal?, fault: Contract.Fault?
        loadJob = runner.start(["home", "--json", "--kept"], line: { [weak self] text in
            MainActor.assumeIsolated {
                guard let self else { return }
                do {
                    switch try Contract.parse(text) {
                    case .result(let result): seen = true; self.take(result)
                    case .refusal(let r): refused = r
                    default: break
                    }
                } catch { fault = error as? Contract.Fault }
            }
        }, done: { [weak self] exit in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.loadJob = nil
                if let fault { self.phase = .incompatible(fault.words) }
                else if seen { if self.scanStarted == nil { self.phase = .ready } }
                else if refused?.code == "no-kept" { self.scan() }
                else { self.phase = self.broken(exit, refused) }
            }
        })
    }

    private func broken(_ exit: Exit, _ refused: Contract.Refusal?) -> Phase {
        if exit.status == 127 { return .missing }
        // Status 2 is "typed wrong": this zreclaim does not know the words we used.
        if exit.status == 2 { return .incompatible("Needs a newer zreclaim") }
        return .failed(refused?.error ?? (exit.complaint.isEmpty ? "zreclaim ended with status \(exit.status)" : exit.complaint))
    }

    private func take(_ result: Contract.Result) {
        firstScan = false
        report = result
        // A tick stands only on something that is still there and still free, at its size of now.
        for id in ticked.keys where !id.hasPrefix("p:") {
            let now = index[id]
            ticked[id] = now?.ready == true ? now : nil
        }
        trail = Array(trail.prefix { index[$0] != nil })
    }

    func scan() {
        guard scanStarted == nil, clearing == nil, !runner.path.isEmpty else { return }
        asking = nil    // a question asked of the old figures is not answered against new ones
        scanStarted = Date()
        phase = .scanning
        measured = 0
        stale = Set(kinds.map { "k:" + $0.id })
        gotResult = false
        firstScan = report == nil
        refusal = nil
        scanJob = runner.start(["home", "--json", "--fresh"], line: { [weak self] text in
            MainActor.assumeIsolated { self?.scanned(text) }
        }, done: { [weak self] exit in
            MainActor.assumeIsolated { self?.scanEnded(exit) }
        })
    }

    private func scanned(_ text: String) {
        guard scanStarted != nil else { return }
        do {
            switch try Contract.parse(text) {
            case .start(let start):
                if report == nil {
                    report = Contract.Result(schema: start.schema, type: "result", scannedAt: start.scannedAt, home: start.home, by: start.by,
                                             freeBytes: start.freeBytes, diskBytes: start.diskBytes,
                                             groups: start.groups.map { Contract.Group(id: $0.id, name: $0.name) },
                                             kinds: [], unseen: [], errors: [])
                } else {
                    report?.freeBytes = start.freeBytes
                    report?.diskBytes = start.diskBytes
                }
            case .kind(let kind):
                measured += 1
                stale.remove("k:" + kind.id)
                report?.kinds.removeAll { $0.id == kind.id }
                report?.kinds.append(kind)
            case .result(let result):
                gotResult = true
                stale = []
                looks = [:]
                take(result)
                if let shown { lookInto(shown) }
            case .refusal(let r):
                refusal = r
            default:
                break
            }
        } catch {
            let words = (error as? Contract.Fault)?.words ?? "Could not read zreclaim"
            stopScan()
            phase = .incompatible(words)
        }
    }

    private func scanEnded(_ exit: Exit) {
        guard scanStarted != nil else { return }
        scanStarted = nil
        scanJob = nil
        stale = []
        if gotResult { phase = .ready }
        else if let refusal { phase = broken(exit, refusal) }
        else { phase = .failed(exit.complaint.isEmpty ? "The scan stopped early" : exit.complaint) }
    }

    /// Stops a scan. The rows already measured stay.
    func stopScan() {
        guard scanStarted != nil else { return }
        scanJob?.stop()
        scanStarted = nil
        stale = []
        phase = .ready
        load(after: true)    // back to the whole of the last result
    }

    // MARK: Clearing

    func ask() {
        guard !busy, let plan = Plan(chosen, kinds: kinds) else { return }
        overlay = nil
        asking = plan
    }

    /// The one confirmation has been given.
    func confirm() {
        guard let plan = asking, !busy else { return }
        asking = nil
        page = .now
        guard !readOnly else {
            var said = Receipt()
            plan.steps.forEach { said.add($0, broke: "Looking only") }
            receipt = said
            return
        }
        clearing = Clearing(plan: plan, started: Date())
        runStep()
    }

    /// Stops between two things, never inside one.
    func stopClearing() { clearing?.stopping = true }

    private func runStep() {
        guard let now = clearing else { return }
        guard now.at < now.plan.steps.count, !now.stopping else { return finishClear() }
        let step = now.plan.steps[now.at]
        var report: Contract.Cleared?, moved: Contract.Moved?, refused: Contract.Refusal?, fault: Contract.Fault?
        _ = runner.start(step.argv, line: { text in
            MainActor.assumeIsolated {
                do {
                    switch try Contract.parse(text) {
                    case .cleared(let c): report = c
                    case .moved(let m): moved = m
                    case .refusal(let r): refused = r
                    default: break
                    }
                } catch { fault = error as? Contract.Fault }
            }
        }, done: { [weak self] exit in
            MainActor.assumeIsolated {
                guard let self, var now = self.clearing else { return }
                if let report {
                    now.receipt.add(step, report)
                    self.report?.freeBytes = report.freeBytes
                } else if let moved {
                    now.receipt.add(step, moved, free: self.report?.freeBytes)
                } else {
                    let silent = exit.status == 0 ? "No report from zreclaim" : "zreclaim ended with status \(exit.status)"
                    now.receipt.add(step, broke: fault?.words ?? refused?.error ?? (exit.complaint.isEmpty ? silent : exit.complaint))
                }
                // What another clear held up is still here and still wanted.
                if refused?.code != "locked" { step.things.forEach { self.ticked[$0.id] = nil } }
                now.at += 1
                // Another clear holds the lock: the rest would be refused the same way.
                if refused?.code == "locked" { now.plan.steps[now.at...].forEach { now.receipt.add($0, broke: refused!.error) }; now.at = now.plan.steps.count }
                self.clearing = now
                self.load(after: true)
                self.runStep()
            }
        })
    }

    private func finishClear() {
        guard var done = clearing else { return }
        if done.at < done.plan.steps.count {
            done.receipt.stopped = true
            done.plan.steps[done.at...].forEach { done.receipt.add($0, broke: "Stopped, still here") }
        }
        clearing = nil
        goal = nil
        trail = []
        looks = [:]
        receipt = done.receipt
        load(after: true)
        loadPast()
        whenCleared?()
    }

    /// The largest thing left that nobody has touched for two months: what to look at next.
    var next: Thing? {
        things.filter { $0.section == .call }.flatMap(\.takes).filter { $0.unused(days: 60) && ticked[$0.id] == nil }.max { $0.gives < $1.gives }
    }
    /// What to look at when a goal falls short: the unused thing, unless it is a drop in what is missing.
    func nextToFill(_ short: Int64) -> Thing? {
        if let next, next.gives * 4 >= short { return next }
        return things.filter { $0.section == .call }.flatMap(\.takes).filter { ticked[$0.id] == nil }.max { $0.gives < $1.gives }
    }
    func look(at thing: Thing) { open(home(of: thing)); inner = kids(home(of: thing)).contains { $0.id == thing.id } ? thing.id : nil }
    /// The row a thing is under on the left.
    func home(of thing: Thing) -> Thing { things.first { $0.id == thing.id || $0.kids.contains { $0.id == thing.id } } ?? thing }

    // MARK: What was cleared

    func loadPast() {
        _ = runner.start(["trashed", "--json"], line: { [weak self] text in
            MainActor.assumeIsolated { if case .trashed(let t)? = try? Contract.parse(text) { self?.trashed = t.items.filter { $0.state != "gone" } } }
        }, done: { _ in })
        _ = runner.start(["history", "--json"], line: { [weak self] text in
            MainActor.assumeIsolated { if case .history(let h)? = try? Contract.parse(text) { self?.past = h.entries } }
        }, done: { [weak self] _ in MainActor.assumeIsolated { if self?.past == nil { self?.past = [] } } })
    }

    func putBack(_ ids: [String]) { settle(["put-back"] + ids + ["--json"], ids, "Put back") }
    /// Deletes for good, and only what Space itself put in the Trash.
    func empty(_ ids: [String]) { settle(["empty"] + ids + ["-y", "--json"], ids, "Emptied") }

    private func settle(_ argv: [String], _ ids: [String], _ word: String) {
        guard !busy, !ids.isEmpty else { return }
        guard !readOnly else { trouble = "Looking only"; return }
        settling = Set(ids)
        trouble = nil
        var stayed: [Contract.Why] = [], said = false, why: String?
        _ = runner.start(argv, line: { [weak self] text in
            MainActor.assumeIsolated {
                switch try? Contract.parse(text) {
                case .putBack(let p)?: said = true; stayed = p.refused
                case .emptied(let e)?: said = true; stayed = e.refused; self?.report?.freeBytes = e.freeBytes; if self?.receipt != nil { self?.receipt?.now = e.freeBytes }
                case .refusal(let r)?: why = r.error
                default: break
                }
            }
        }, done: { [weak self] exit in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.settling = []
                if said {
                    let not = Set(stayed.map(\.id))
                    if var receipt = self.receipt {
                        for i in receipt.went.indices where receipt.went[i].trash.map({ ids.contains($0) && !not.contains($0) }) == true { receipt.went[i].after = word }
                        self.receipt = receipt
                    }
                    self.trouble = stayed.first?.why
                } else {
                    self.trouble = why ?? (exit.complaint.isEmpty ? "zreclaim ended with status \(exit.status)" : exit.complaint)
                }
                self.looks = [:]
                self.load(after: true)
                self.loadPast()
            }
        })
    }

    /// What the app does before it may leave: a clear runs to its end, a scan is stopped.
    /// True when `then` will be called later.
    func leaving(then: @escaping () -> Void) -> Bool {
        lookJobs.values.forEach { $0.stop() }
        if clearing != nil { whenCleared = then; stopClearing(); return true }
        if let job = scanJob, scanStarted != nil {
            job.stop()
            scanStarted = nil
            let limit = Date().addingTimeInterval(2)
            while job.isRunning && Date() < limit { Thread.sleep(forTimeInterval: 0.02) }
        }
        return false
    }

    // MARK: Keys

    /// Up and down: the rows on the left, or the ones on the right once it was gone into.
    func move(_ by: Int) {
        guard clearing == nil, page == .now else { return }
        func step(_ ids: [String], from id: String?) -> String? {
            guard !ids.isEmpty else { return nil }
            guard let id, let at = ids.firstIndex(of: id) else { return by > 0 ? ids.first : ids.last }
            return ids[min(max(at + by, 0), ids.count - 1)]
        }
        if inner != nil, let shown { inner = step(kids(shown).map(\.id), from: inner) }
        else if let to = thing(step(rows.map(\.id), from: trail.first)) { open(to) }
    }
    func right() {
        if let inner = thing(inner) { if canEnter(inner) { enter(inner); self.inner = kids(inner).first?.id } }
        else if let shown { inner = kids(shown).first?.id }
        else { move(1) }
    }
    /// True when there was somewhere to go back to.
    @discardableResult func left() -> Bool {
        if trail.count > 1 { let from = trail.last; up(to: trail.count - 2); inner = from; return true }
        if inner != nil { inner = nil; return true }
        if !trail.isEmpty { trail = []; return true }
        return false
    }
    /// The row the keyboard is on.
    var current: Thing? { thing(inner) ?? shown }
    func toggleCurrent() { if let current { toggle(current) } }

    func command(_ thing: Thing) -> String? {
        Plan(thing.takes, kinds: kinds).map { $0.steps.map { "zreclaim " + $0.argv.filter { $0 != "--json" && $0 != "-y" }.map(Words.quote).joined(separator: " ") }.joined(separator: "\n") }
    }
    func show(_ thing: Thing) { if let path = thing.path { reveal(URL(fileURLWithPath: path)) } }

    // MARK: Pictures and tests

    func set(phase: Phase) { self.phase = phase }
}
