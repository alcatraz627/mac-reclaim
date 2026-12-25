import Foundation

/// One press of Clear: the commands it will run, in order, and what each of them takes.
/// What is gone at once goes first, so a stop half way leaves the undoable part for last.
struct Plan: Equatable {
    struct Step: Equatable, Identifiable {
        var name: String
        var argv: [String]
        var things: [Thing]
        var trash: Bool
        /// The kind cleared, or nil for a move to the Trash.
        var kind: String?
        var id: String { argv.joined(separator: "\u{0}") }
        /// The same, as a line to paste into a terminal.
        var shown: String { (["zreclaim"] + argv.map(Words.quote)).joined(separator: " ") }
        var gives: Int64 { things.reduce(0) { $0 + $1.gives } }
    }
    var steps: [Step]
    var things: [Thing] { steps.flatMap(\.things) }
    var gives: Int64 { steps.reduce(0) { $0 + $1.gives } }
    var shown: String { steps.map(\.shown).joined(separator: "\n") }

    /// Nil when nothing in the list can go.
    init?(_ things: [Thing], kinds: [Contract.Kind]) {
        var byKind: [String: [Thing]] = [:], order: [String] = [], paths: [Thing] = []
        for thing in things where thing.ready {
            switch thing.act! {
            case .clear(let kind, _):
                if byKind[kind] == nil { order.append(kind) }
                byKind[kind, default: []].append(thing)
            case .trash: paths.append(thing)
            }
        }
        steps = order.map { id in
            let taken = byKind[id]!, kind = kinds.first { $0.id == id }
            var items: [String] = []
            for case .clear(_, let item?) in taken.compactMap(\.act) where !items.contains(item) { items.append(item) }
            let whole = taken.contains { $0.act == .clear(kind: id, item: nil) }
            let free = Set(kind?.items.filter { $0.command != nil && $0.inUse == nil }.map(\.id) ?? [])
            // All of a kind is asked for by its name: shorter, and right when one more turned up since.
            if whole || (kind?.clear?.pick == false && !free.isEmpty && free.isSubset(of: items) && kind?.itemsTotal == kind?.items.count) { items = [] }
            return Step(name: kind?.name ?? id, argv: Plan.clear(id, items), things: taken, trash: taken[0].trash, kind: id)
        }
        if !paths.isEmpty {
            steps.append(Step(name: "To the Trash", argv: ["trash", "--json", "--"] + paths.compactMap(\.path), things: paths, trash: true, kind: nil))
        }
        steps = steps.filter { !$0.trash } + steps.filter(\.trash)
        if steps.isEmpty { return nil }
    }

    static func clear(_ kind: String, _ items: [String]) -> [String] {
        // An item that starts with a dash goes after "--", or it would be read as an option.
        items.contains { $0.hasPrefix("-") } ? ["clear", kind, "-y", "--json", "--"] + items : ["clear", kind] + items + ["-y", "--json"]
    }
}

/// What a clear did, thing by thing, as the command reported it.
struct Receipt: Equatable {
    struct Line: Equatable, Identifiable {
        var id: String, name: String
        var bytes: Int64 = 0
        /// The name to put it back by, for what went to the Trash.
        var trash: String?
        /// Why it is still here, for what did not go.
        var why: String?
        /// `Put back` or `Emptied`, once that has been done.
        var after: String?
    }
    var went: [Line] = []
    var stayed: [Line] = []
    /// Empty room before the first command and after the last one.
    var before: Int64?
    var now: Int64?
    var stopped = false

    /// The change in empty room, never the sum of sizes. The Mac writes a little on its own, so a
    /// few megabytes are no change.
    var freed: Int64 { let d = (now ?? 0) - (before ?? 0); return abs(d) < 5_000_000 ? 0 : d }
    /// What did not go, by the reason, so one reason for forty things is said once.
    var kept: [(why: String, names: [String])] {
        var out: [(why: String, names: [String])] = []
        for line in stayed {
            let raw = line.why ?? "", why = raw.prefix(1).uppercased() + raw.dropFirst()
            if let at = out.firstIndex(where: { $0.why == why }) { out[at].names.append(line.name) } else { out.append((why, [line.name])) }
        }
        return out
    }
    var waiting: [Line] { went.filter { $0.trash != nil && $0.after == nil } }
    var promised: Int64 { went.filter { $0.trash == nil }.reduce(0) { $0 + $1.bytes } }

    mutating func add(_ step: Plan.Step, _ report: Contract.Cleared) {
        before = before ?? report.freeBefore
        now = report.freeBytes
        let sizes = Dictionary(report.planned.map { ($0.id, $0.givesBack ?? $0.bytes ?? 0) }, uniquingKeysWith: { a, _ in a })
        let names = Dictionary(step.things.compactMap { t -> (String, String)? in
            if case .clear(_, let item?) = t.act { return (item, t.name) }; return nil
        }, uniquingKeysWith: { a, _ in a })
        let trash = Dictionary((report.moved ?? []).map { ($0.id, $0.trashID) }, uniquingKeysWith: { a, _ in a })
        // Hundreds of build folders are one line; a few models are a line each.
        if report.done.count > 8 || names.isEmpty, !report.done.isEmpty, trash.isEmpty {
            went.append(Line(id: step.id, name: step.name, bytes: report.givesBack ?? report.done.reduce(0) { $0 + (sizes[$1] ?? 0) }))
        } else {
            went += report.done.map { Line(id: step.id + $0, name: names[$0] ?? $0, bytes: sizes[$0] ?? 0, trash: trash[$0]) }
        }
        stayed += (report.refused + report.failed).map { Line(id: step.id + $0.id, name: names[$0.id] ?? "\(step.name): \($0.id)", why: $0.why) }
    }

    mutating func add(_ step: Plan.Step, _ report: Contract.Moved, free: Int64?) {
        before = before ?? free
        now = now ?? free
        func name(_ path: String) -> String { step.things.first { $0.path == path }?.name ?? (path as NSString).lastPathComponent }
        went += report.done.map { Line(id: step.id + $0.path, name: name($0.path), bytes: $0.givesBack ?? $0.bytes ?? 0, trash: $0.id) }
        stayed += (report.refused + report.failed).map { Line(id: step.id + $0.path, name: name($0.path), why: $0.why) }
    }

    /// A step that never ran, or broke before it could say what it did.
    mutating func add(_ step: Plan.Step, broke why: String) {
        stayed += step.things.map { Line(id: "x" + $0.id, name: $0.name, why: why) }
    }
}
