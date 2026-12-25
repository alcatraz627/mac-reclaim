import Foundation

/// One press of a Clear button: the commands it will run, shown before it runs them.
struct Plan: Equatable, Identifiable {
    struct Target: Equatable, Identifiable {
        var id: String, name: String
        var bytes: Int64?
    }

    /// One `zreclaim clear`.
    struct Step: Equatable, Identifiable {
        var kind: String, name: String
        /// Item ids named on the command line. Empty clears the kind's own default.
        var items: [String]
        var targets: [Target]
        /// What the command says this costs, and where it goes: "gone" or "trash".
        var lost: String, to: String
        /// The owning tool's command underneath, when there is one.
        var tool: String?
        /// "part": the tool keeps what is still linked, so less than the size may come back.
        var frees: String
        var bytes: Int64
        /// Items of this kind the command said are in use, which it will refuse.
        var kept: Int
        var id: String { kind }

        /// The arguments, exactly as they run.
        var argv: [String] {
            // An item that starts with a dash goes after "--", or it would be read as an option.
            items.contains { $0.hasPrefix("-") }
                ? ["clear", kind, "-y", "--json", "--"] + items
                : ["clear", kind] + items + ["-y", "--json"]
        }
        /// The same, as a line to paste into a terminal.
        var shown: String { (["zreclaim"] + argv.map(Words.quote)).joined(separator: " ") }
    }

    var title: String
    var steps: [Step]
    var id: String { steps.map(\.shown).joined(separator: "\n") }
    var bytes: Int64 { steps.reduce(0) { $0 + $1.bytes } }
    var count: Int { steps.reduce(0) { $0 + max($1.targets.count, 1) } }
    var shown: String { steps.map(\.shown).joined(separator: "\n") }

    /// A kind: its own default, or the items named. Nil when there is nothing the command would clear.
    static func kind(_ kind: Contract.Kind, items wanted: [String] = []) -> Plan? {
        guard let step = step(kind, items: wanted) else { return nil }
        let one = step.items.count == 1 ? kind.items.first { $0.id == step.items[0] } : nil
        return Plan(title: one.map { "Clear \($0.name)" } ?? "Clear \(kind.name)", steps: [step])
    }

    /// The kinds of a group the command lets go together (`clear.bulk`).
    static func group(_ group: Contract.Group, kinds: [Contract.Kind]) -> Plan? {
        let steps = kinds.filter { $0.group == group.id && $0.clear?.bulk == true && $0.bytesClearable > 0 }
            .compactMap { step($0, items: []) }
        return steps.isEmpty ? nil : Plan(title: "Clear \(group.name)", steps: steps)
    }

    private static func step(_ kind: Contract.Kind, items wanted: [String]) -> Step? {
        guard let clear = kind.clear else { return nil }
        let targets: [Target]
        let bytes: Int64
        let kept: Int
        if wanted.isEmpty {
            guard !clear.pick, kind.bytesClearable > 0 else { return nil }
            let free = kind.items.filter { $0.inUse == nil && $0.command != nil }
            targets = free.map { Target(id: $0.id, name: $0.name, bytes: $0.bytes) }
            bytes = kind.bytesClearable
            kept = kind.items.count - free.count
        } else {
            let named = wanted.compactMap { id in kind.items.first { $0.id == id && $0.command != nil && $0.inUse == nil } }
            guard !named.isEmpty else { return nil }
            targets = named.map { Target(id: $0.id, name: $0.name, bytes: $0.bytes) }
            bytes = named.reduce(0) { $0 + ($1.bytes ?? 0) }
            kept = 0
        }
        return Step(kind: kind.id, name: kind.name, items: wanted.isEmpty ? [] : targets.map(\.id), targets: targets,
                    lost: kind.lost, to: clear.to, tool: clear.tool, frees: clear.frees, bytes: bytes, kept: kept)
    }
}

/// What a clear did, in the command's words.
struct Outcome: Equatable {
    struct Line: Equatable, Identifiable {
        var kind: String, item: String, why: String
        var id: String { kind + "\u{0}" + item }
    }
    var cleared = 0
    var freed: Int64 = 0
    var trashed: Int64 = 0
    var refused: [Line] = []
    var failed: [Line] = []
    /// Refusals of a whole run ("another clear is running") and runs that broke.
    var errors: [String] = []

    mutating func add(_ report: Contract.Cleared, name: String) {
        cleared += report.done.count
        freed += report.freedBytes
        trashed += report.trashedBytes
        refused += report.refused.map { Line(kind: name, item: $0.id, why: $0.why) }
        failed += report.failed.map { Line(kind: name, item: $0.id, why: $0.why) }
    }

    var clean: Bool { refused.isEmpty && failed.isEmpty && errors.isEmpty }

    /// The change in empty room, never the sum of sizes. Under a megabyte of change is no change:
    /// the Mac writes that much on its own.
    var headline: String {
        if cleared == 0 && !clean { return "Nothing cleared" }
        if freed >= 1_000_000 { return "+\(Words.bytes(freed)) free" }
        if trashed > 0 { return "\(Words.bytes(trashed)) in the Trash" }
        return "No change yet"
    }

    var under: String? {
        var parts: [String] = []
        if freed >= 1_000_000 && trashed > 0 { parts.append("\(Words.bytes(trashed)) in the Trash") }
        if !failed.isEmpty { parts.append("\(failed.count) failed") }
        if !refused.isEmpty { parts.append("\(refused.count) kept, in use") }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }
}
