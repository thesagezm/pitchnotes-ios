import Foundation
import GRDB
import EngineCore

// J-404 · The session history (D-4's ruling: the JSON index was the M2
// library's; the M4 history is GRDB, pinned `exact: "7.6.1"` by D-55).
//
// 100% local: the sessions live in one SQLite file under Application
// Support, never synced, never uploaded (the §0 rail). One table, one
// baseline migration; FUTURE schema changes append new migrations — a
// migration never rewrites history it already wrote.
//
// THE ROW IS THE C-18 RESULT, not a re-derivation: every column the list
// needs is denormalized for cheap reads, and the FULL SessionResult rides
// along as JSON (the detail screen, the export and any future re-render
// decode the contract file itself — one semantic, never two). An
// unpublished accuracy number (D-54 §4: "the split says so") is stored as
// SQL NULL, never as a zero that would look like a bad grade.

/// One recorded session — the store's read/write record. `id` is the C-18
/// sessionId (a re-record with the same id UPDATES: recording is idempotent).
public struct SessionHistoryEntry: Codable, Equatable, Sendable,
                                     FetchableRecord, PersistableRecord {
    public static let databaseTableName = "sessionHistory"

    /// The C-18 sessionId (the result's own — the join key everywhere).
    public let id: String
    public let bundleId: String
    /// The song's display title (the result does not carry it; the caller
    /// does — the same title the Library shows).
    public let songTitle: String
    /// The C-1 part rawValue (stable forever — the stored token never changes
    /// meaning when display names evolve).
    public let part: String
    /// The result's ISO-8601 UTC stamp (the fixed-format string sorts
    /// lexicographically — newest-first is an ORDER BY createdAt DESC).
    public let createdAt: String
    /// GradeBand rawValue "A"…"F", nil when the grader published none.
    public let gradeLetter: String?
    /// `accuracy?.overall`, nil when not published (D-54 §4 — never a 0).
    public let overall: Double?
    /// The C-20 environment the session graded under (recorded, never
    /// re-derived — C-18's "the applied value" rule).
    public let transpositionSemitones: Int
    public let tempoScale: Double
    public let latencyOffset_ms: Int
    public let tuningCents: Int
    /// UX §5.5's "tolerance used" on the history row: the recorded C-19
    /// config's tolerance; nil when the result carried no config (the row
    /// renders "—", never a guessed ±50).
    public let toleranceCents: Int?
    /// The full C-18 SessionResult, JSON (compact, sorted keys — byte-stable).
    public let resultJSON: String

    /// The decoded contract file (throws when the stored JSON no longer
    /// decodes — a corrupt row is surfaced, never silently exported).
    public func decodedResult() throws -> SessionResult {
        try JSONDecoder().decode(SessionResult.self, from: Data(resultJSON.utf8))
    }
}

/// The local-only session-history store (GRDB, one SQLite file).
public final class SessionHistoryStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// - Parameter databaseURL: the SQLite file's URL. The parent directory
    ///   is created if missing (Application Support does not exist on a
    ///   fresh install until the app makes it).
    public init(databaseURL: URL) throws {
        let directory = databaseURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        dbQueue = try DatabaseQueue(path: databaseURL.path)
        try Self.migrator.migrate(dbQueue)
    }

    /// The schema's history: `v1` is the M4 baseline; every future change is
    /// a NEW migration appended below (never edit a shipped migration — the
    /// on-disk files already ran it).
    public static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: SessionHistoryEntry.databaseTableName) { t in
                t.primaryKey("id", .text)
                t.column("bundleId", .text).notNull().indexed()
                t.column("songTitle", .text).notNull()
                t.column("part", .text).notNull()
                t.column("createdAt", .text).notNull()
                t.column("gradeLetter", .text)
                t.column("overall", .double)
                t.column("transpositionSemitones", .integer).notNull()
                t.column("tempoScale", .double).notNull()
                t.column("latencyOffset_ms", .integer).notNull()
                t.column("tuningCents", .integer).notNull()
                t.column("toleranceCents", .integer)
                t.column("resultJSON", .text).notNull()
            }
        }
        return migrator
    }

    // MARK: - Writes

    /// Records (or re-records — same sessionId updates) a graded session.
    /// The encoder is sorted-keys/compact: the stored JSON is byte-stable.
    public func record(_ result: SessionResult, songTitle: String) throws {
        let json = try Self.resultEncoder.encode(result)
        let entry = SessionHistoryEntry(
            id: result.sessionId,
            bundleId: result.bundleId,
            songTitle: songTitle,
            part: result.part.rawValue,
            createdAt: result.createdAt,
            gradeLetter: result.grade?.rawValue,
            overall: result.accuracy?.overall,
            transpositionSemitones: result.transpositionSemitones ?? 0,
            tempoScale: result.tempoScale ?? 1.0,
            latencyOffset_ms: result.latencyOffset_ms ?? 0,
            tuningCents: result.tuningCents ?? 0,
            toleranceCents: result.config?.toleranceCents,
            resultJSON: String(data: json, encoding: .utf8) ?? "{}")
        try dbQueue.write { db in
            try entry.save(db)
        }
    }

    public func delete(id: String) throws {
        _ = try dbQueue.write { db in
            try SessionHistoryEntry.deleteOne(db, key: id)
        }
    }

    /// A deleted song's history goes with it (storage hygiene — the rows
    /// reference the bundle's title and ids).
    public func deleteAll(forBundleId bundleId: String) throws {
        _ = try dbQueue.write { db in
            try SessionHistoryEntry.filter(Column("bundleId") == bundleId).deleteAll(db)
        }
    }

    // MARK: - Reads

    /// Sessions newest-first, optionally scoped to one bundle, optionally
    /// limited (the list's page size).
    public func entries(bundleId: String? = nil, limit: Int? = nil) throws -> [SessionHistoryEntry] {
        try dbQueue.read { db in
            var request = SessionHistoryEntry.order(Column("createdAt").desc, Column("id").desc)
            if let bundleId {
                request = request.filter(Column("bundleId") == bundleId)
            }
            if let limit {
                request = request.limit(limit)
            }
            return try request.fetchAll(db)
        }
    }

    /// The songs that HAVE history, newest session first (the history
    /// screen's song list — a song with no sessions does not appear).
    public func songs() throws -> [String: SessionHistoryEntry] {
        // One representative entry per bundleId (the newest — the sort order
        // makes the first row per bundle the newest).
        try dbQueue.read { db in
            let all = try SessionHistoryEntry
                .order(Column("createdAt").desc, Column("id").desc)
                .fetchAll(db)
            var seen: [String: SessionHistoryEntry] = [:]
            for entry in all where seen[entry.bundleId] == nil {
                seen[entry.bundleId] = entry
            }
            return seen
        }
    }

    public func count() throws -> Int {
        try dbQueue.read { db in
            try SessionHistoryEntry.fetchCount(db)
        }
    }

    /// The C-18 JSON encoder (sorted keys — the stored file is deterministic;
    /// key ORDER is not part of the contract's shape, and sorted keys make
    /// byte-comparisons meaningful in tests).
    static let resultEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
}
