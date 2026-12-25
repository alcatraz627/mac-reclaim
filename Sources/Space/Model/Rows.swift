import Foundation

/// The list as one flat run of rows, which is what the keyboard moves through.
enum Row: Identifiable, Equatable {
    case group(Contract.Group)
    case kind(Contract.Kind, open: Bool)
    case item(Contract.Kind, Contract.Item)
    /// The command lists at most 500 items; this says how many more there are.
    case more(Contract.Kind, hidden: Int)

    var id: String {
        switch self {
        case .group(let g): return Row.groupID(g.id)
        case .kind(let k, _): return Row.kindID(k.id)
        case .item(let k, let i): return Row.itemID(k.id, i.id)
        case .more(let k, _): return "m:" + k.id
        }
    }
    /// Rows the cursor stops on.
    var selectable: Bool { if case .more = self { return false }; return true }

    private static func words(_ query: String) -> [String] { query.lowercased().split(separator: " ").map(String.init) }
    private static func matches(_ words: [String], _ texts: [String]) -> Bool {
        let all = texts.joined(separator: " ").lowercased()
        return words.allSatisfy(all.contains)
    }
    /// True when a search shows only some of a kind's items, so its own Clear would take more than is shown.
    static func partial(_ kind: Contract.Kind, query: String) -> Bool {
        let words = words(query)
        guard !words.isEmpty, !matches(words, [kind.name, kind.owner, kind.lost]) else { return false }
        return kind.items.contains { !matches(words, [kind.name, $0.name, $0.id]) }
    }

    static func groupID(_ g: String) -> String { "g:" + g }
    static func kindID(_ k: String) -> String { "k:" + k }
    static func itemID(_ k: String, _ i: String) -> String { "i:\(k)\u{0}\(i)" }

    /// Groups in the command's order, kinds as the command sorted them, items inside an open kind.
    /// With a search, a kind shows when it matches, or with only the items that do.
    static func build(_ report: Contract.Result, open: Set<String>, query: String) -> [Row] {
        let words = words(query)
        var rows: [Row] = []
        for group in report.groups {
            var under: [Row] = []
            for kind in report.kinds where kind.group == group.id {
                var items = kind.items
                var isOpen = open.contains(kind.id)
                if !words.isEmpty, !matches(words, [kind.name, kind.owner, kind.lost]) {
                    items = items.filter { matches(words, [kind.name, $0.name, $0.id]) }
                    if items.isEmpty { continue }
                    isOpen = true
                }
                under.append(.kind(kind, open: isOpen))
                guard isOpen else { continue }
                under += items.map { .item(kind, $0) }
                if kind.itemsTotal > kind.items.count, words.isEmpty { under.append(.more(kind, hidden: kind.itemsTotal - kind.items.count)) }
            }
            if !under.isEmpty { rows += [.group(group)] + under }
        }
        return rows
    }
}
