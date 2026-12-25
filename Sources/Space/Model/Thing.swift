import Foundation

/// Something a person would name and could let go: a cache, one model, one game, a folder.
/// Built from what the command said, with no rule added about what may go.
struct Thing: Identifiable, Equatable {
    enum Section: String, CaseIterable {
        case safe, call, yours, stays
        var title: String { ["safe": "Safe to clear", "call": "Your call", "yours": "Your folders", "stays": "Stays"][rawValue]! }
        var under: String { ["safe": "Rebuilt when needed", "call": "Can be had again, or holds your data", "yours": "Over 1 GB each"][rawValue] ?? "" }
    }
    /// How it goes, as the command's own words.
    enum Act: Equatable {
        /// `item` nil takes the whole kind.
        case clear(kind: String, item: String?)
        case trash(path: String)
    }

    var id: String
    var section: Section
    var name: String
    /// What comes back when it goes.
    var gives: Int64
    /// What it takes on the disk.
    var disk: Int64
    /// How sure `gives` is: the tool that clears it may keep what it still uses.
    var upTo = false
    /// The command could not tell what it gives, which is never its size on disk: it counts for nothing.
    var unknown = false
    var kids: [Thing] = []
    /// Newest write inside, seconds since 1970.
    var used: Double?
    var act: Act?
    /// Goes to the Trash first, so its room comes back later.
    var trash = false
    var lost = ""
    /// The words the command gave for why it is held, and the programs behind it.
    var held: String?
    var holders: [String] = []
    /// Why it can never go.
    var stays: String?
    var note: String?
    var path: String?
    /// A folder the command can look into.
    var folder = false

    var ready: Bool { act != nil && held == nil && stays == nil }
    /// The things a tick on this one takes.
    var leaves: [Thing] { kids.isEmpty || act != nil && folder ? [self] : kids.flatMap(\.leaves) }
    var takes: [Thing] { leaves.filter(\.ready) }

    func unused(days: Double, now: Date = Date()) -> Bool { used.map { now.timeIntervalSince1970 - $0 > days * 86400 } ?? false }

    /// The whole Mac as things, in the order they are shown.
    static func all(_ report: Contract.Result) -> [Thing] {
        var made: [Thing] = []
        for kind in report.kinds where (kind.bytes ?? 0) > 0 || kind.bytes == nil {
            if kind.id == "other" {
                made += kind.items.filter { $0.bytes != 0 }.map { item in
                    Thing(id: "p:" + (item.path ?? item.id), section: .yours, name: short(item.name), gives: item.givesBack ?? 0,
                          disk: item.bytes ?? 0, used: item.lastUsed, path: item.path, folder: item.path != nil)
                }
            } else {
                made.append(of(kind))
            }
        }
        let used = max(report.diskBytes - report.freeBytes, 0), known = made.reduce(Int64(0)) { $0 + $1.disk }
        if used > known {
            made.append(Thing(id: outside, section: .stays, name: "macOS, apps and smaller folders", gives: 0, disk: used - known,
                              stays: report.unseen.isEmpty ? "macOS, your apps, and folders under 1 GB"
                                  : "\(Words.count(report.unseen.count, "place")) need Full Disk Access to be looked at"))
        }
        let order = Section.allCases
        return made.sorted { a, b in
            a.section != b.section ? order.firstIndex(of: a.section)! < order.firstIndex(of: b.section)! : a.takes.isEmpty == b.takes.isEmpty || a.section == .safe ? max(a.gives, a.act == nil && a.kids.isEmpty ? a.disk : 0) > max(b.gives, b.act == nil && b.kids.isEmpty ? b.disk : 0) : !a.takes.isEmpty
        }
    }
    static let outside = "outside"

    private static func of(_ kind: Contract.Kind) -> Thing {
        let clear = kind.clear
        let section: Section = clear?.bulk == true ? .safe : clear != nil || kind.group == "download_again" ? .call : .stays
        var thing = Thing(id: "k:" + kind.id, section: section, name: kind.name, gives: kind.givesBackClearable ?? 0,
                          disk: kind.bytes ?? 0, upTo: clear?.frees == "part", used: kind.items.compactMap(\.lastUsed).max(),
                          trash: clear?.to == "trash", lost: kind.lost, note: kind.note, path: kind.open)
        if kind.bytes == nil { thing.stays = "macOS would not show its size" }
        else if clear != nil, kind.givesBackClearable == nil, thing.disk > 0 { thing.unknown = true }
        thing.kids = kind.items.map { item in
            Thing(id: "i:\(kind.id)\u{0}\(item.id)", section: section, name: short(item.name), gives: item.givesBack ?? 0,
                  disk: item.bytes ?? 0, upTo: thing.upTo, unknown: item.givesBack == nil && (item.bytes ?? 0) > 0, used: item.lastUsed, act: item.command == nil ? nil : .clear(kind: kind.id, item: item.id),
                  trash: thing.trash, lost: kind.lost, held: item.inUse, holders: item.heldBy ?? [], path: item.path)
        }
        if clear == nil {
            if section == .stays { thing.stays = kind.lost == "Gone for good" ? "The only copy" : kind.lost }
        } else if thing.kids.isEmpty || thing.kids.count == 1 {
            // One thing inside is the thing itself: nothing to choose between.
            let only = thing.kids.first
            thing.kids = []
            thing.held = only?.held ?? kind.inUse
            thing.holders = only?.holders ?? []
            // A tool clears its own store whole. Anything else goes by its item's name, so that what
            // turned up since is not taken along.
            thing.act = only?.act != nil && (clear!.pick || clear!.tool == nil) ? only!.act : clear!.pick ? nil : .clear(kind: kind.id, item: nil)
            if clear!.pick, let only { (thing.gives, thing.unknown) = (only.gives, only.unknown); thing.name = "\(kind.name): \(only.name)" }
        } else {
            // The items' own sizes, so that ticking them all adds up to what is promised.
            thing.held = thing.kids.contains(where: \.ready) ? nil : kind.inUse
            thing.holders = thing.held == nil ? [] : Array(Set(thing.kids.flatMap(\.holders))).sorted()
        }
        return thing
    }

    /// What the command found directly inside a folder.
    static func inside(_ looked: Contract.Looked, _ kinds: [Contract.Kind]) -> [Thing] {
        looked.entries.map { entry in
            var act: Act?
            if let command = entry.command {
                let words = Words.split(command).filter { $0 != "--" }
                if words.count >= 3, words[1] == "clear" { act = .clear(kind: words[2], item: words.count > 3 ? words[3] : nil) }
                if words.count == 3, words[1] == "trash" { act = .trash(path: words[2]) }
            }
            // A clear of an installer or a model moves it to the Trash, as its kind says.
            var trash = entry.verdict == "trash"
            if case .clear(let kind, _) = act { trash = kinds.first { $0.id == kind }?.clear?.to == "trash" }
            let held = entry.code == "in-use" || entry.code == "cannot-tell"
            return Thing(id: "p:" + entry.path, section: .yours, name: entry.name, gives: entry.givesBack ?? 0, disk: entry.bytes ?? 0,
                         unknown: act != nil && entry.givesBack == nil && (entry.bytes ?? 0) > 0, used: entry.lastUsed, act: act, trash: trash, lost: entry.verdict == "clear" ? entry.why ?? "" : "",
                         held: held ? entry.why : nil, holders: entry.heldBy, stays: entry.verdict == "stays" && !held ? entry.why : nil,
                         path: entry.path, folder: entry.type == "folder")
        }
    }

    /// A folder is known by its last word; the whole path is in the details.
    static func short(_ name: String) -> String {
        guard name.hasPrefix("~/") || name.hasPrefix("/") else { return name }
        let parts = name.split(separator: "/").map(String.init).filter { $0 != "~" }
        let plain: Set<String> = ["dist", "build", "target", "node_modules", ".next", "out", "DerivedData", ".build", "cache", ".cache", "_cacache"]
        guard let last = parts.last else { return name }
        return plain.contains(last) && parts.count > 1 ? "\(parts[parts.count - 2])/\(last)" : last
    }
}

/// Which things to tick for "I need 50 GB": everything safe, then what can be downloaded again
/// and has not been touched for two months, oldest first. It stops when there is enough, and falls
/// short rather than take something in use last week or with somebody's data in it.
enum Goal {
    static func pick(_ things: [Thing], bytes: Int64?, kinds: [Contract.Kind], now: Date = Date()) -> [Thing] {
        var picked = things.filter { $0.section == .safe }.flatMap(\.takes)
        guard let bytes else { return picked }
        let again = Set(kinds.filter { $0.group == "download_again" && $0.clear?.to == "gone" }.map { "k:" + $0.id })
        var sum = picked.reduce(Int64(0)) { $0 + $1.gives }
        for thing in things.filter({ again.contains($0.id) }).flatMap(\.takes).filter({ $0.unused(days: 60, now: now) && !$0.unknown }).sorted(by: { ($0.used ?? 0) < ($1.used ?? 0) }) {
            if sum >= bytes { break }
            picked.append(thing)
            sum += thing.gives
        }
        return picked
    }
}
