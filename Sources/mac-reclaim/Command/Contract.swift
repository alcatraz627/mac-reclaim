import Foundation

/// What `zreclaim` prints under `--json`, as written down in
/// `~/.claude/scripts/zreclaim/contract.md`. A line with a schema this build does not know, or with
/// a field the contract promises and the line lacks, is refused whole: no half-read figures.
enum Contract {
    static let schema = 1

    struct Group: Decodable, Equatable {
        var id: String, name: String
        var bytes: Int64 = 0
        enum CodingKeys: String, CodingKey, CaseIterable { case id, name, bytes }
    }

    /// A group as the start line names it, before anything has a size.
    struct StartGroup: Decodable, Equatable {
        var id: String, name: String
        enum CodingKeys: String, CodingKey, CaseIterable { case id, name }
    }

    struct Clear: Decodable, Equatable {
        var command: String
        var tool: String?
        var pick: Bool, bulk: Bool
        var to: String, frees: String
        enum CodingKeys: String, CodingKey, CaseIterable { case command, tool, pick, bulk, to, frees }
    }

    struct Item: Decodable, Equatable, Identifiable {
        var id: String, name: String
        var path: String?
        var bytes: Int64?
        var lastUsed: Double?
        var changed: String?
        var inUse: String?
        var command: String?
        var givesBack: Int64?
        var heldBy: [String]?
        enum CodingKeys: String, CodingKey {
            case id, name, path, bytes, changed, command
            case lastUsed = "last_used", inUse = "in_use", givesBack = "gives_back", heldBy = "held_by"
        }
        static let keys: [CodingKeys] = [.id, .name, .path, .bytes, .lastUsed, .changed, .inUse, .command]
        static let added: [CodingKeys] = [.givesBack, .heldBy]
    }

    struct Kind: Decodable, Equatable, Identifiable {
        var id: String, name: String, owner: String, group: String
        var bytes: Int64?
        var bytesClearable: Int64
        var lost: String
        var clear: Clear?
        var open: String?
        var note: String?
        var inUse: String?
        var items: [Item]
        var itemsTotal: Int
        var measuredAt: Double
        var givesBack: Int64?
        var givesBackClearable: Int64?
        enum CodingKeys: String, CodingKey {
            case id, name, owner, group, bytes, lost, clear, open, note, items
            case bytesClearable = "bytes_clearable", inUse = "in_use", itemsTotal = "items_total", measuredAt = "measured_at"
            case givesBack = "gives_back", givesBackClearable = "gives_back_clearable"
        }
        static let keys: [CodingKeys] = [.id, .name, .owner, .group, .bytes, .bytesClearable, .lost, .clear, .open, .note, .inUse,
                                         .items, .itemsTotal, .measuredAt]
        static let added: [CodingKeys] = [.givesBack, .givesBackClearable]
    }

    struct Unseen: Decodable, Equatable { var path: String, folders: Int }
    struct RuleError: Decodable, Equatable { var kind: String, message: String }

    struct Start: Decodable, Equatable {
        var schema: Int, type: String, home: String, by: String
        var scannedAt: Double
        var freeBytes: Int64, diskBytes: Int64
        var groups: [StartGroup]
        enum CodingKeys: String, CodingKey, CaseIterable {
            case schema, type, home, by, groups
            case scannedAt = "scanned_at", freeBytes = "free_bytes", diskBytes = "disk_bytes"
        }
    }

    struct Result: Decodable, Equatable {
        var schema: Int, type: String
        var scannedAt: Double
        var home: String, by: String
        var freeBytes: Int64, diskBytes: Int64
        var groups: [Group]
        var kinds: [Kind]
        var unseen: [Unseen]
        var errors: [RuleError]
        enum CodingKeys: String, CodingKey, CaseIterable {
            case schema, type, home, by, groups, kinds, unseen, errors
            case scannedAt = "scanned_at", freeBytes = "free_bytes", diskBytes = "disk_bytes"
        }
    }

    struct Done: Decodable, Equatable {
        var id: String
        var bytes: Int64?
        var givesBack: Int64?
        enum CodingKeys: String, CodingKey { case id, bytes, givesBack = "gives_back" }
    }
    struct Went: Decodable, Equatable {
        var id: String, trashID: String
        enum CodingKeys: String, CodingKey { case id, trashID = "trash_id" }
    }
    struct Why: Decodable, Equatable { var id: String, why: String }

    struct Cleared: Decodable, Equatable {
        var schema: Int, type: String, ok: Bool, kind: String
        var dryRun: Bool
        var command: String?
        var to: String
        var planned: [Done]
        var refused: [Why]
        var done: [String]
        var failed: [Why]
        var freedBytes: Int64, trashedBytes: Int64, freeBefore: Int64, freeBytes: Int64
        var givesBack: Int64?
        /// What went to the Trash, and the name to put it back by.
        var moved: [Went]?
        enum CodingKeys: String, CodingKey {
            case schema, type, ok, kind, command, to, planned, refused, done, failed, moved
            case dryRun = "dry_run", freedBytes = "freed_bytes", trashedBytes = "trashed_bytes"
            case freeBefore = "free_before", freeBytes = "free_bytes", givesBack = "gives_back"
        }
        static let keys: [CodingKeys] = [.schema, .type, .ok, .kind, .dryRun, .command, .to, .planned, .refused, .done, .failed,
                                         .freedBytes, .trashedBytes, .freeBefore, .freeBytes]
        static let added: [CodingKeys] = [.givesBack, .moved]
    }

    /// One thing directly inside a folder, and what may be done with it.
    struct Entry: Decodable, Equatable, Identifiable {
        var name: String, path: String, type: String
        var bytes: Int64?, givesBack: Int64?
        var lastUsed: Double?
        /// `clear`, `trash` or `stays`.
        var verdict: String
        var code: String?, why: String?
        var heldBy: [String]
        var command: String?
        var id: String { path }
        enum CodingKeys: String, CodingKey, CaseIterable {
            case name, path, type, bytes, verdict, code, why, command
            case givesBack = "gives_back", lastUsed = "last_used", heldBy = "held_by"
        }
    }
    struct Looked: Decodable, Equatable {
        var schema: Int, type: String, path: String
        var bytes: Int64?, givesBack: Int64?
        var entries: [Entry]
        var entriesTotal: Int
        var unseen: [Unseen]
        var judgedFrom: Double?
        enum CodingKeys: String, CodingKey, CaseIterable {
            case schema, type, path, bytes, entries, unseen
            case givesBack = "gives_back", entriesTotal = "entries_total", judgedFrom = "judged_from"
        }
    }
    struct MovedOne: Decodable, Equatable {
        var id: String, path: String
        var bytes: Int64?, givesBack: Int64?
        enum CodingKeys: String, CodingKey { case id, path, bytes, givesBack = "gives_back" }
    }
    struct MovedNot: Decodable, Equatable { var path: String, why: String }
    struct Moved: Decodable, Equatable {
        var schema: Int, type: String, ok: Bool, dryRun: Bool
        var done: [MovedOne]
        var refused: [MovedNot], failed: [MovedNot]
        var bytes: Int64?, givesBack: Int64?
        enum CodingKeys: String, CodingKey { case schema, type, ok, done, refused, failed, bytes, dryRun = "dry_run", givesBack = "gives_back" }
        static let fields = ["schema", "type", "ok", "dry_run", "planned", "done", "refused", "failed", "bytes", "gives_back"]
    }
    /// Something zreclaim put in the Trash and still remembers.
    struct TrashedItem: Decodable, Equatable, Identifiable {
        var id: String, name: String, from: String
        var kind: String?
        var bytes: Int64?, givesBack: Int64?
        var at: Double, until: Double, due: Bool
        /// `in-trash`, `gone` or `unknown`.
        var state: String
        enum CodingKeys: String, CodingKey, CaseIterable { case id, name, from, kind, bytes, at, until, due, state, givesBack = "gives_back" }
    }
    struct Trashed: Decodable, Equatable {
        var schema: Int, type: String
        var items: [TrashedItem]
        var bytes: Int64?, givesBack: Int64?
        enum CodingKeys: String, CodingKey, CaseIterable { case schema, type, items, bytes, givesBack = "gives_back" }
    }
    /// `missing` is what of it was no longer in the Trash.
    struct Back: Decodable, Equatable { var id: String, path: String, missing: [String]? }
    struct PutBack: Decodable, Equatable {
        var schema: Int, type: String, ok: Bool
        var done: [Back], refused: [Why]
        enum CodingKeys: String, CodingKey, CaseIterable { case schema, type, ok, done, refused }
    }
    struct Emptied: Decodable, Equatable {
        var schema: Int, type: String, ok: Bool
        var refused: [Why]
        /// Ids that were no longer in the Trash.
        var gone: [String]?
        var freedBytes: Int64, freeBytes: Int64
        enum CodingKeys: String, CodingKey { case schema, type, ok, refused, gone, freedBytes = "freed_bytes", freeBytes = "free_bytes" }
        static let fields = ["schema", "type", "ok", "dry_run", "done", "gone", "refused", "bytes", "gives_back", "freed_bytes",
                             "free_before", "free_bytes"]
    }
    struct PastItem: Decodable, Equatable, Identifiable {
        var id: String, name: String
        var bytes: Int64?, givesBack: Int64?
        var trashID: String?, state: String?
        enum CodingKeys: String, CodingKey { case id, name, bytes, state, givesBack = "gives_back", trashID = "trash_id" }
    }
    /// One clear, move or empty, as it was kept.
    struct Past: Decodable, Equatable {
        var at: Double, verb: String
        var kind: String?, name: String?, to: String
        var promisedGivesBack: Int64?
        var freedBytes: Int64
        var done: [PastItem], kept: [Why]
        enum CodingKeys: String, CodingKey {
            case at, verb, kind, name, to, done, kept, promisedGivesBack = "promised_gives_back", freedBytes = "freed_bytes"
        }
        static let fields = ["at", "verb", "kind", "name", "to", "promised_bytes", "promised_gives_back", "freed_bytes",
                             "free_before", "free_bytes", "done", "kept"]
    }
    struct History: Decodable, Equatable {
        var schema: Int, type: String
        var entries: [Past]
        enum CodingKeys: String, CodingKey, CaseIterable { case schema, type, entries }
    }

    struct Refusal: Decodable, Equatable {
        var schema: Int, ok: Bool, code: String, error: String
        enum CodingKeys: String, CodingKey, CaseIterable { case schema, ok, code, error }
    }

    enum Line: Equatable {
        case start(Start), kind(Kind), result(Result), cleared(Cleared), refusal(Refusal)
        case looked(Looked), moved(Moved), trashed(Trashed), putBack(PutBack), emptied(Emptied), history(History)
        /// Not JSON: something a shell printed on the way.
        case noise
    }

    enum Fault: Error, Equatable {
        /// The command speaks a number this build does not know.
        case schema(Int)
        case missing(String)
        case unreadable(String)

        var words: String {
            switch self {
            case .schema(let n): return n > Contract.schema ? "Needs a newer mac-reclaim" : "Needs a newer zreclaim"
            case .missing(let field): return "zreclaim sent no \u{201C}\(field)\u{201D}"
            case .unreadable: return "Could not read zreclaim"
            }
        }
    }

    static func parse(_ text: String) throws -> Line {
        let line = text.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("{") else { return .noise }
        let data = Data(line.utf8)
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw Fault.unreadable(String(line.prefix(80))) }
        // A refusal from zreclaim's own shell half carries no schema, so it is read before the number is checked.
        if object["ok"] as? Bool == false, let error = object["error"] as? String {
            return .refusal(Refusal(schema: object["schema"] as? Int ?? schema, ok: false, code: object["code"] as? String ?? "failed", error: error))
        }
        guard let number = object["schema"] as? Int else { throw Fault.missing("schema") }
        guard number == schema else { throw Fault.schema(number) }
        switch object["type"] as? String {
        case "start":
            try require(object, Start.CodingKeys.allCases)
            for group in object["groups"] as? [[String: Any]] ?? [] { try require(group, StartGroup.CodingKeys.allCases) }
            return .start(try decode(Start.self, data))
        case "kind":
            guard let kind = object["kind"] as? [String: Any] else { throw Fault.missing("kind") }
            try requireKind(kind)
            return .kind(try decode(Wrapped.self, data).kind)
        case "result":
            try require(object, Result.CodingKeys.allCases)
            for group in object["groups"] as? [[String: Any]] ?? [] { try require(group, Group.CodingKeys.allCases) }
            for kind in object["kinds"] as? [[String: Any]] ?? [] { try requireKind(kind) }
            return .result(try decode(Result.self, data))
        case "cleared":
            try require(object, Cleared.keys)
            return .cleared(try decode(Cleared.self, data))
        case "looked":
            try require(object, Looked.CodingKeys.allCases)
            for entry in object["entries"] as? [[String: Any]] ?? [] { try require(entry, Entry.CodingKeys.allCases) }
            return .looked(try decode(Looked.self, data))
        case "moved": return .moved(try decode(Moved.self, data))
        case "trashed": return .trashed(try decode(Trashed.self, data))
        case "put-back": return .putBack(try decode(PutBack.self, data))
        case "emptied": return .emptied(try decode(Emptied.self, data))
        case "history": return .history(try decode(History.self, data))
        default:
            throw Fault.missing("type")
        }
    }

    private struct Wrapped: Decodable { var kind: Kind }

    private static func requireKind(_ kind: [String: Any]) throws {
        try require(kind, Kind.keys)
        if let clear = kind["clear"] as? [String: Any] { try require(clear, Clear.CodingKeys.allCases) }
        for item in kind["items"] as? [[String: Any]] ?? [] { try require(item, Item.keys) }
    }

    private static func require<K: CodingKey>(_ object: [String: Any], _ keys: [K]) throws {
        if let gone = keys.first(where: { object[$0.stringValue] == nil }) { throw Fault.missing(gone.stringValue) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw Fault.unreadable(String(describing: error)) }
    }

    /// The field names this build knows, by the name contract.md gives each list.
    static var fields: [String: [String]] {
        func names<K: CodingKey & CaseIterable>(_ keys: K.Type) -> [String] { K.allCases.map(\.stringValue) }
        return ["start": names(Start.CodingKeys.self), "start_group": names(StartGroup.CodingKeys.self),
                "result": names(Result.CodingKeys.self), "group": names(Group.CodingKeys.self),
                "kind": Kind.keys.map(\.stringValue), "clear": names(Clear.CodingKeys.self),
                "item": Item.keys.map(\.stringValue), "cleared": Cleared.keys.map(\.stringValue),
                "refusal": names(Refusal.CodingKeys.self), "looked": names(Looked.CodingKeys.self),
                "entry": names(Entry.CodingKeys.self), "moved": Moved.fields, "trashed": names(Trashed.CodingKeys.self),
                "trashed_item": names(TrashedItem.CodingKeys.self), "put-back": names(PutBack.CodingKeys.self),
                "emptied": Emptied.fields, "history": names(History.CodingKeys.self), "history_entry": Past.fields]
    }
    /// The same, for fields added to a list that was there before.
    static let added: [String: [String]] = ["kind": Kind.added.map(\.stringValue), "item": Item.added.map(\.stringValue),
                                            "cleared": Cleared.added.map(\.stringValue)]
}
