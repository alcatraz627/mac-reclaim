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
        var outcome = Outcome()
    }
    enum Overlay: Equatable { case settings, keys }

    @Published private(set) var phase = Phase.loading
    /// The kept result, or the one being built by a scan.
    @Published private(set) var report: Contract.Result?
    /// Kinds still showing their kept figures while a scan runs.
    @Published private(set) var stale: Set<String> = []
    @Published private(set) var scanStarted: Date?
    @Published private(set) var measured = 0
    @Published var plan: Plan?
    @Published private(set) var clearing: Clearing?
    @Published var outcome: Outcome?
    @Published var expanded: Set<String> = []
    @Published var checked: [String: Set<String>] = [:]
    @Published var cursor: String?
    @Published var query = "" { didSet { if query != oldValue { keepCursor() } } }
    @Published var overlay: Overlay?
    /// The kind under the pointer, on the disk or in the list: both light it.
    @Published var hot: String?
    struct Scroll: Equatable { var id: String; var top = false }
    /// Asks the list to bring a row into view.
    @Published var scrollTo: Scroll?
    @Published private(set) var version = ""

    /// Looking only: nothing is cleared. For pictures and rehearsals of the real disk.
    var readOnly = false
    let runner: Runner
    /// Finder and Quick Look, which a run out of sight must not open.
    var reveal: (URL) -> Void = { _ in }
    var preview: (URL) -> Void = { _ in }
    var copy: (String) -> Void = { _ in }
    var focusSearch: () -> Void = {}

    private var scanJob: Running?
    private var loadJob: Running?
    private var gotResult = false
    private var refusal: Contract.Refusal?
    private var whenCleared: (() -> Void)?

    init(runner: Runner) { self.runner = runner }

    var busy: Bool { scanStarted != nil || clearing != nil }
    var rows: [Row] { report.map { Row.build($0, open: expanded, query: query) } ?? [] }
    var groups: [Contract.Group] { report?.groups ?? [] }
    func kinds(in group: String) -> [Contract.Kind] { report?.kinds.filter { $0.group == group } ?? [] }
    func kind(_ id: String) -> Contract.Kind? { report?.kinds.first { $0.id == id } }

    // MARK: Reading

    /// Opens on the kept result at once; scans only when there is none.
    func open() {
        guard !runner.path.isEmpty else { phase = .missing; return }
        askVersion()
        load()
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
        report = result
        // A tick only stands on an item that is still there and still free.
        for (id, ticked) in checked {
            let kind = result.kinds.first { $0.id == id }
            let left = ticked.intersection(kind?.items.filter { $0.inUse == nil }.map(\.id) ?? [])
            checked[id] = left.isEmpty ? nil : left
        }
        keepCursor()
    }

    func scan() {
        guard scanStarted == nil, clearing == nil, !runner.path.isEmpty else { return }
        plan = nil    // a question asked of the old figures is not answered against new ones
        scanStarted = Date()
        phase = .scanning
        measured = 0
        stale = Set(report?.kinds.map(\.id) ?? [])
        gotResult = false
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
                stale.remove(kind.id)
                merge(kind)
            case .result(let result):
                gotResult = true
                stale = []
                take(result)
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

    /// A kind that has just been measured takes its place, sorted as the command sorts: by size in its group.
    private func merge(_ kind: Contract.Kind) {
        guard var now = report else { return }
        now.kinds.removeAll { $0.id == kind.id }
        now.kinds.append(kind)
        let order = now.groups.map(\.id)
        now.kinds.sort { a, b in
            let x = order.firstIndex(of: a.group) ?? order.count, y = order.firstIndex(of: b.group) ?? order.count
            return x != y ? x < y : (a.bytes ?? 0) > (b.bytes ?? 0)
        }
        for i in now.groups.indices {
            now.groups[i].bytes = now.kinds.filter { $0.group == now.groups[i].id }.reduce(0) { $0 + ($1.bytes ?? 0) }
        }
        report = now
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

    private func askVersion() {
        _ = runner.start(["-V"], line: { [weak self] text in
            MainActor.assumeIsolated { if text.hasPrefix("zreclaim ") { self?.version = String(text.dropFirst(9)) } }
        }, done: { _ in })
    }

    // MARK: Clearing

    func ask(_ plan: Plan?) {
        guard let plan, clearing == nil, scanStarted == nil else { return }
        outcome = nil
        overlay = nil
        self.plan = plan
    }

    /// The one confirmation has been given.
    func confirm() {
        guard let plan, clearing == nil, scanStarted == nil else { return }
        self.plan = nil
        guard !readOnly else { outcome = Outcome(errors: ["Looking only, nothing cleared"]); return }
        clearing = Clearing(plan: plan, started: Date())
        runStep()
    }

    private func runStep() {
        guard let now = clearing else { return }
        guard now.at < now.plan.steps.count else { return finishClear() }
        let step = now.plan.steps[now.at]
        var report: Contract.Cleared?, refused: Contract.Refusal?, fault: Contract.Fault?
        _ = runner.start(step.argv, line: { text in
            MainActor.assumeIsolated {
                do {
                    switch try Contract.parse(text) {
                    case .cleared(let c): report = c
                    case .refusal(let r): refused = r
                    default: break
                    }
                } catch { fault = error as? Contract.Fault }
            }
        }, done: { [weak self] exit in
            MainActor.assumeIsolated {
                guard let self, var now = self.clearing else { return }
                if let report {
                    now.outcome.add(report, name: step.name)
                    self.report?.freeBytes = report.freeBytes
                    self.checked[step.kind] = nil
                } else if let fault {
                    now.outcome.errors.append("\(step.name): \(fault.words)")
                } else {
                    let silent = exit.status == 0 ? "no report" : "ended with status \(exit.status)"
                    now.outcome.errors.append("\(step.name): \(refused?.error ?? (exit.complaint.isEmpty ? silent : exit.complaint))")
                }
                // Another clear holds the lock: the rest would be refused the same way.
                now.at = refused?.code == "locked" ? now.plan.steps.count : now.at + 1
                self.clearing = now
                self.load(after: true)
                self.runStep()
            }
        })
    }

    private func finishClear() {
        guard let done = clearing else { return }
        clearing = nil
        outcome = done.outcome
        load(after: true)
        whenCleared?()
    }

    /// What the app does before it may leave: a clear runs to its end, a scan is stopped.
    /// True when `then` will be called later.
    func leaving(then: @escaping () -> Void) -> Bool {
        if clearing != nil { whenCleared = then; return true }
        if let job = scanJob, scanStarted != nil {
            job.stop()
            scanStarted = nil
            let limit = Date().addingTimeInterval(2)
            while job.isRunning && Date() < limit { Thread.sleep(forTimeInterval: 0.02) }
        }
        return false
    }

    // MARK: The list

    var selectedRow: Row? { rows.first { $0.id == cursor } }

    private func keepCursor() {
        let ids = rows.filter(\.selectable).map(\.id)
        if let cursor, !ids.contains(cursor) { self.cursor = ids.first }
    }

    func select(_ id: String?) { cursor = id; scrollTo = id.map { Scroll(id: $0) } }

    func move(_ by: Int) {
        let ids = rows.filter(\.selectable).map(\.id)
        guard !ids.isEmpty else { return }
        let at = cursor.flatMap(ids.firstIndex(of:))
        select(ids[at.map { min(max($0 + by, 0), ids.count - 1) } ?? (by > 0 ? 0 : ids.count - 1)])
    }

    func setOpen(_ kind: String, _ open: Bool) {
        withAnimation(KitMotion.slow) { if open { expanded.insert(kind) } else { expanded.remove(kind) } }
        // Far enough that the first few items show, and no further.
        if open, let items = self.kind(kind)?.items, !items.isEmpty { scrollTo = Scroll(id: Row.itemID(kind, items[min(items.count, 5) - 1].id)) }
    }

    /// Return: open or shut a kind, show an item.
    func activate() {
        switch selectedRow {
        case .kind(let k, let open): if k.items.isEmpty { show(k) } else { setOpen(k.id, !open) }
        case .item(_, let i): show(i)
        default: break
        }
    }

    func right() {
        switch selectedRow {
        case .kind(let k, false) where !k.items.isEmpty: setOpen(k.id, true)
        case .kind(_, true), .group: move(1)
        default: break
        }
    }

    func left() {
        switch selectedRow {
        case .kind(let k, true): setOpen(k.id, false)
        case .item(let k, _): select(Row.kindID(k.id))
        case .kind(let k, false): select(Row.groupID(k.group))
        default: break
        }
    }

    func checkable(_ kind: Contract.Kind, _ item: Contract.Item) -> Bool {
        kind.clear != nil && item.command != nil && item.inUse == nil
    }

    /// Space: tick an item, or open a kind.
    func toggle() {
        switch selectedRow {
        case .item(let k, let i): tick(k, i)
        case .kind(let k, let open) where !k.items.isEmpty: setOpen(k.id, !open)
        default: break
        }
    }

    func tick(_ kind: Contract.Kind, _ item: Contract.Item) {
        guard checkable(kind, item) else { return }
        var set = checked[kind.id] ?? []
        if set.remove(item.id) == nil { set.insert(item.id) }
        checked[kind.id] = set.isEmpty ? nil : set
    }

    func tickedBytes(_ kind: Contract.Kind) -> Int64 {
        let ids = checked[kind.id] ?? []
        return kind.items.filter { ids.contains($0.id) }.reduce(0) { $0 + ($1.bytes ?? 0) }
    }

    /// The plan the Clear key means for the selected row.
    func planForSelection() -> Plan? {
        switch selectedRow {
        case .group(let g): return query.isEmpty ? Plan.group(g, kinds: report?.kinds ?? []) : nil
        case .kind(let k, let open):
            if let ids = checked[k.id], !ids.isEmpty { return Plan.kind(k, items: ids.sorted()) }
            if Row.partial(k, query: query) { return nil }
            // A kind whose items must be named opens, so they can be.
            if k.clear?.pick == true, !open { setOpen(k.id, true) }
            return Plan.kind(k)
        case .item(let k, let i):
            let ids = checked[k.id] ?? []
            return Plan.kind(k, items: ids.contains(i.id) ? ids.sorted() : [i.id])
        default: return nil
        }
    }

    func url(_ row: Row?) -> URL? {
        switch row {
        case .kind(let k, _): return k.open.map { URL(fileURLWithPath: $0) }
        case .item(_, let i): return i.path.map { URL(fileURLWithPath: $0) }
        default: return nil
        }
    }

    func show(_ kind: Contract.Kind) { if let open = kind.open { reveal(URL(fileURLWithPath: open)) } }
    func show(_ item: Contract.Item) { if let path = item.path { reveal(URL(fileURLWithPath: path)) } }

    /// The command for the selected row, as ⌘C copies it.
    func commandForSelection() -> String? {
        switch selectedRow {
        case .item(let k, let i): return Plan.kind(k, items: [i.id])?.shown
        case .kind(let k, _): return Plan.kind(k)?.shown ?? k.clear.map { "\($0.command) ITEM" }
        case .group(let g): return Plan.group(g, kinds: report?.kinds ?? [])?.shown
        default: return nil
        }
    }

    /// A group's figure jumps the list to it.
    func jump(toGroup index: Int) {
        let shown = rows.compactMap { row -> Contract.Group? in if case .group(let g) = row { return g }; return nil }
        if shown.indices.contains(index) { select(Row.groupID(shown[index].id)) }
    }

    func jump(toKind id: String) {
        query = ""
        setOpen(id, true)
        cursor = Row.kindID(id)
        scrollTo = Scroll(id: Row.kindID(id), top: true)
    }

    // MARK: Pictures and tests

    /// Puts the window in a state without a command behind it.
    func pose(_ change: (Store) -> Void) { change(self) }
    func set(phase: Phase) { self.phase = phase }
    func set(clearing: Clearing?) { self.clearing = clearing }
}
