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
    /// Something in it cannot say what it gives back.
    var unknown: Bool { things.contains(where: \.unknown) }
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
            // Never the kind's name for a list of ticks: the command measures again, and would also take
            // what turned up or was let go of since.
            if whole { items = [] }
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
        let flags = ["-y", "--json"] + (items.count > 1 ? ["--skip-missing"] : [])
        return items.contains { $0.hasPrefix("-") } ? ["clear", kind] + flags + ["--"] + items : ["clear", kind] + items + flags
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
        /// Only some of it went, and the rest is listed as still here.
        var part = false
    }
    var went: [Line] = []
    var stayed: [Line] = []
    /// What the commands measured, each across its own run. What else comes and goes on the Mac is not in it.
    var gain: Int64 = 0
    var stopped = false

    /// The change in empty room, never the sum of sizes. The Mac writes a little on its own, so a
    /// few megabytes are no change.
    var freed: Int64 { abs(gain) < 5_000_000 ? 0 : gain }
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
        gain += report.freedBytes
        // A tool that keeps what is still linked gives less than its size: say what came, not what might have.
        let most = step.things.contains(where: \.upTo) ? max(report.freedBytes, 0) : Int64.max
        let sizes = Dictionary(report.planned.map { ($0.id, $0.givesBack ?? $0.bytes ?? 0) }, uniquingKeysWith: { a, _ in a })
        let names = Dictionary(step.things.compactMap { t -> (String, String)? in
            if case .clear(_, let item?) = t.act { return (item, t.name) }; return nil
        }, uniquingKeysWith: { a, _ in a })
        let trash = Dictionary((report.moved ?? []).map { ($0.id, $0.trashID) }, uniquingKeysWith: { a, _ in a })
        // Hundreds of build folders are one line; a few models are a line each.
        if report.done.count > 8 || names.isEmpty, !report.done.isEmpty, trash.isEmpty {
            went.append(Line(id: step.id, name: step.name, bytes: min(report.givesBack ?? report.done.reduce(0) { $0 + (sizes[$1] ?? 0) }, most)))
        } else {
            went += report.done.map { Line(id: step.id + $0, name: names[$0] ?? $0, bytes: min(sizes[$0] ?? 0, most), trash: trash[$0]) }
        }
        // Moved in part and then refused: what did move can still be put back.
        went += (report.moved ?? []).filter { !report.done.contains($0.id) }.map { Line(id: step.id + $0.id, name: names[$0.id] ?? $0.id, trash: $0.trashID, part: true) }
        stayed += (report.refused + report.failed).map { Line(id: step.id + $0.id, name: names[$0.id] ?? "\(step.name): \($0.id)", why: $0.why) }
    }

    mutating func add(_ step: Plan.Step, _ report: Contract.Moved) {
        func name(_ path: String) -> String { step.things.first { $0.path == path }?.name ?? (path as NSString).lastPathComponent }
        went += report.done.map { Line(id: step.id + $0.path, name: name($0.path), bytes: $0.givesBack ?? $0.bytes ?? 0, trash: $0.id) }
        stayed += (report.refused + report.failed).map { Line(id: step.id + $0.path, name: name($0.path), why: $0.why) }
    }

    /// A step that never ran, or broke before it could say what it did.
    mutating func add(_ step: Plan.Step, broke why: String) {
        stayed += step.things.map { Line(id: "x" + $0.id, name: $0.name, why: why) }
    }
}
