import Foundation

/// What `zreclaim home --json` and `zreclaim clear --json` print, as written down in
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
        enum CodingKeys: String, CodingKey, CaseIterable {
            case id, name, path, bytes, changed, command
            case lastUsed = "last_used", inUse = "in_use"
        }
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
        enum CodingKeys: String, CodingKey, CaseIterable {
            case id, name, owner, group, bytes, lost, clear, open, note, items
            case bytesClearable = "bytes_clearable", inUse = "in_use", itemsTotal = "items_total", measuredAt = "measured_at"
        }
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

    struct Done: Decodable, Equatable { var id: String; var bytes: Int64? }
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
        enum CodingKeys: String, CodingKey, CaseIterable {
            case schema, type, ok, kind, command, to, planned, refused, done, failed
            case dryRun = "dry_run", freedBytes = "freed_bytes", trashedBytes = "trashed_bytes"
            case freeBefore = "free_before", freeBytes = "free_bytes"
        }
    }

    struct Refusal: Decodable, Equatable {
        var schema: Int, ok: Bool, code: String, error: String
        enum CodingKeys: String, CodingKey, CaseIterable { case schema, ok, code, error }
    }

    enum Line: Equatable {
        case start(Start), kind(Kind), result(Result), cleared(Cleared), refusal(Refusal)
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
            case .schema(let n): return n > Contract.schema ? "Needs a newer Space" : "Needs a newer zreclaim"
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
            try require(object, Cleared.CodingKeys.allCases)
            return .cleared(try decode(Cleared.self, data))
        default:
            throw Fault.missing("type")
        }
    }

    private struct Wrapped: Decodable { var kind: Kind }

    private static func requireKind(_ kind: [String: Any]) throws {
        try require(kind, Kind.CodingKeys.allCases)
        if let clear = kind["clear"] as? [String: Any] { try require(clear, Clear.CodingKeys.allCases) }
        for item in kind["items"] as? [[String: Any]] ?? [] { try require(item, Item.CodingKeys.allCases) }
    }

    private static func require<K: CodingKey>(_ object: [String: Any], _ keys: [K]) throws {
        if let gone = keys.first(where: { object[$0.stringValue] == nil }) { throw Fault.missing(gone.stringValue) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw Fault.unreadable(String(describing: error)) }
    }

    /// The field names this build reads, by the name contract.md gives each list.
    static var fields: [String: [String]] {
        func names<K: CodingKey & CaseIterable>(_ keys: K.Type) -> [String] { K.allCases.map(\.stringValue) }
        return ["start": names(Start.CodingKeys.self), "start_group": names(StartGroup.CodingKeys.self),
                "result": names(Result.CodingKeys.self), "group": names(Group.CodingKeys.self),
                "kind": names(Kind.CodingKeys.self), "clear": names(Clear.CodingKeys.self),
                "item": names(Item.CodingKeys.self), "cleared": names(Cleared.CodingKeys.self),
                "refusal": names(Refusal.CodingKeys.self)]
    }
}
