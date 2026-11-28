import XCTest
import GRDB
import EngineCore
@testable import PitchLogic

// J-404 · The session-history store and analysis: persistence across a
// reopen (the AC's "persists"), the migrator's idempotence ("migrates"),
// delete (row + whole-bundle), the D-54 null-accuracy honesty, the trend
// points, the best/worst ranking and the JSON export round-trip.
final class SessionHistoryTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("j404-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private var databaseURL: URL { directory.appendingPathComponent("history.sqlite") }

    /// A recorded result: banded, published accuracy, the C-20 environment
    /// carried (C-18 records the applied values).
    private func result(sessionId: String = "session-1",
                        bundleId: String = "bundle-A",
                        part: Part = .bass,
                        createdAt: String = "2026-11-29T00:00:00Z",
                        overall: Double? = 0.82,
                        grade: GradeBand? = .b,
                        perPhrase: [PerPhraseResult]? = nil,
                        config: GradingConfig? = GradingConfig()) -> SessionResult {
        SessionResult(
            sessionId: sessionId,
            bundleId: bundleId,
            part: part,
            createdAt: createdAt,
            gradingReference: GradingReferenceInfo(source: .heuristic),
            config: config,
            perPhrase: perPhrase,
            accuracy: SessionAccuracy(overall: overall, steady: 0.9, transition: 0.7),
            grade: grade,
            latencyOffset_ms: 120,
            tuningCents: 32,
            transpositionSemitones: 2,
            tempoScale: 1.25)
    }

    // MARK: The AC: persists + migrates

    func testRecordPersistsAcrossAReopen() throws {
        let first = try SessionHistoryStore(databaseURL: databaseURL)
        try first.record(result(), songTitle: "Great Hymn")
        // A REOPEN (a fresh store over the same file) sees the row: the
        // migrator ran before, the data outlived the process.
        let reopened = try SessionHistoryStore(databaseURL: databaseURL)
        let entries = try reopened.entries()
        XCTAssertEqual(entries.count, 1)
        let entry = try XCTUnwrap(entries.first)
        XCTAssertEqual(entry.id, "session-1")
        XCTAssertEqual(entry.bundleId, "bundle-A")
        XCTAssertEqual(entry.songTitle, "Great Hymn")
        XCTAssertEqual(entry.part, Part.bass.rawValue)
        XCTAssertEqual(entry.createdAt, "2026-11-29T00:00:00Z")
        XCTAssertEqual(entry.gradeLetter, "B")
        XCTAssertEqual(entry.overall, 0.82)
        // The C-20 environment recorded as applied (C-18) — never re-derived:
        XCTAssertEqual(entry.transpositionSemitones, 2)
        XCTAssertEqual(entry.tempoScale, 1.25)
        XCTAssertEqual(entry.latencyOffset_ms, 120)
        XCTAssertEqual(entry.tuningCents, 32)
        // UX §5.5's "tolerance used" — the recorded config's value:
        XCTAssertEqual(entry.toleranceCents, 50) // GradingConfig()'s default
        // The full contract file rides along and decodes to the SAME result.
        XCTAssertEqual(try entry.decodedResult(), result())
    }

    func testMigratorIsIdempotentOnAnAlreadyMigratedDatabase() throws {
        _ = try SessionHistoryStore(databaseURL: databaseURL)
        // The migration is a no-op on a database it already wrote (GRDB
        // tracks applied migrations) — a reopen never re-creates or wipes.
        XCTAssertNoThrow(try Self.migrator.migrate(at: databaseURL))
        let store = try SessionHistoryStore(databaseURL: databaseURL)
        try store.record(result(), songTitle: "Hymn")
        XCTAssertEqual(try store.count(), 1)
    }

    /// The migrator applied straight to a file path (the store's own — the
    /// same object the init uses).
    private static func migrator(at url: URL) throws {
        let connection = try DatabaseQueue(path: url.path)
        try SessionHistoryStore.migrator.migrate(connection)
    }

    func testRecordIsIdempotentOnTheSameSessionId() throws {
        let store = try SessionHistoryStore(databaseURL: databaseURL)
        try store.record(result(), songTitle: "First title")
        try store.record(result(), songTitle: "Second title")
        XCTAssertEqual(try store.count(), 1)
        XCTAssertEqual(try store.entries().first?.songTitle, "Second title")
    }

    // MARK: Reads: ordering, filtering, limiting

    func testEntriesNewestFirstFilteredAndLimited() throws {
        let store = try SessionHistoryStore(databaseURL: databaseURL)
        try store.record(result(sessionId: "s1", createdAt: "2026-11-27T00:00:00Z"), songTitle: "A")
        try store.record(result(sessionId: "s2", createdAt: "2026-11-29T00:00:00Z",
                                bundleId: "bundle-B"), songTitle: "B")
        try store.record(result(sessionId: "s3", createdAt: "2026-11-28T00:00:00Z"), songTitle: "A")

        let all = try store.entries()
        XCTAssertEqual(all.map(\.id), ["s2", "s3", "s1"]) // newest first
        let bundleA = try store.entries(bundleId: "bundle-A")
        XCTAssertEqual(bundleA.map(\.id), ["s3", "s1"]) // the filter holds the order
        XCTAssertEqual(try store.entries(limit: 1).map(\.id), ["s2"])
        XCTAssertEqual(try store.count(), 3)
        // The songs' newest representatives (the history screen's song list):
        let songs = try store.songs()
        XCTAssertEqual(Set(songs.keys), ["bundle-A", "bundle-B"])
        XCTAssertEqual(songs["bundle-A"]?.id, "s3")
        XCTAssertEqual(songs["bundle-B"]?.id, "s2")
    }

    // MARK: Deletes

    func testDeleteOneRowAndAllRowsOfABundle() throws {
        let store = try SessionHistoryStore(databaseURL: databaseURL)
        try store.record(result(sessionId: "s1", bundleId: "bundle-A"), songTitle: "A")
        try store.record(result(sessionId: "s2", bundleId: "bundle-A"), songTitle: "A")
        try store.record(result(sessionId: "s3", bundleId: "bundle-B"), songTitle: "B")

        try store.delete(id: "s2")
        XCTAssertEqual(try store.entries(bundleId: "bundle-A").map(\.id), ["s1"])

        try store.deleteAll(forBundleId: "bundle-A")
        XCTAssertEqual(try store.entries().map(\.id), ["s3"]) // the other bundle survives
    }

    // MARK: The D-54 honesty: an unpublished accuracy is NULL, never 0

    func testUnpublishedAccuracyIsStoredAsNullNotZero() throws {
        let store = try SessionHistoryStore(databaseURL: databaseURL)
        try store.record(result(overall: nil, grade: nil), songTitle: "Hymn")
        let entry = try XCTUnwrap(try store.entries().first)
        XCTAssertNil(entry.overall)   // "we could not assess it" stays absent
        XCTAssertNil(entry.gradeLetter)
        // …and the trend never invents a point for it:
        XCTAssertTrue(SessionHistoryAnalysis.trendPoints(entries: [entry]).isEmpty)
    }

    // MARK: Trends

    func testTrendPointsExcludeUnpublishedAndSortOldestFirst() {
        let entries = [
            SessionHistoryEntry(id: "s1", bundleId: "b", songTitle: "T", part: "BASS",
                                createdAt: "2026-11-29T00:00:00Z", gradeLetter: "C",
                                overall: 0.61, transpositionSemitones: 0, tempoScale: 1.0,
                                latencyOffset_ms: 0, tuningCents: 0,
                                toleranceCents: nil,
                                resultJSON: "{}"),
            SessionHistoryEntry(id: "s2", bundleId: "b", songTitle: "T", part: "BASS",
                                createdAt: "2026-11-27T00:00:00Z", gradeLetter: nil,
                                overall: nil, transpositionSemitones: 0, tempoScale: 1.0,
                                latencyOffset_ms: 0, tuningCents: 0,
                                toleranceCents: nil,
                                resultJSON: "{}"),
            SessionHistoryEntry(id: "s3", bundleId: "b", songTitle: "T", part: "BASS",
                                createdAt:  "2026-11-28T00:00:00Z", gradeLetter: "B",
                                overall: 0.80, transpositionSemitones: 0, tempoScale: 1.0,
                                latencyOffset_ms: 0, tuningCents: 0,
                                toleranceCents: nil,
                                resultJSON: "{}"),
        ]
        let points = SessionHistoryAnalysis.trendPoints(entries: entries)
        XCTAssertEqual(points.map(\.sessionId), ["s3", "s1"]) // s3 (older) then s1; s2 excluded
        XCTAssertEqual(points.map(\.overall), [0.80, 0.61])
    }

    // MARK: Best / worst phrases

    func testBestAndWorstPhrasesRankPerPhraseAndRespectTheLimit() {
        let ranked = result(perPhrase: [
            PerPhraseResult(phraseIndex: 0, score: 0.55),
            PerPhraseResult(phraseIndex: 1, score: 0.91),
            PerPhraseResult(phraseIndex: 2, score: 0.12),
            PerPhraseResult(phraseIndex: 3, score: 0.77),
            PerPhraseResult(phraseIndex: 4, score: 0.33),
        ])
        XCTAssertEqual(SessionHistoryAnalysis.bestPhrases(in: ranked).map(\.phraseIndex), [1, 3, 0])
        XCTAssertEqual(SessionHistoryAnalysis.worstPhrases(in: ranked).map(\.phraseIndex), [2, 4, 0])
        // No phrase list → nothing ranked (an all-not-assessable session):
        XCTAssertTrue(SessionHistoryAnalysis.bestPhrases(in: result()).isEmpty)
        XCTAssertTrue(SessionHistoryAnalysis.worstPhrases(in: result()).isEmpty)
    }

    // MARK: Export

    func testExportPayloadRoundTripsAndIsPrettyPrinted() throws {
        let store = try SessionHistoryStore(databaseURL: databaseURL)
        try store.record(result(), songTitle: "Hymn")
        let entry = try XCTUnwrap(try store.entries().first)
        let payload = try SessionHistoryAnalysis.exportPayload(for: entry)
        let text = String(data: payload, encoding: .utf8) ?? ""
        // Pretty (readable) and sorted-keys (deterministic):
        XCTAssertTrue(text.contains("\n"))
        XCTAssertTrue(text.hasPrefix("{\n  \"accuracy\""))
        // The payload IS the C-18 file — it decodes to the same result:
        let decoded = try JSONDecoder().decode(SessionResult.self, from: payload)
        XCTAssertEqual(decoded, result())
    }

    func testCorruptStoredJSONSurfacesInsteadOfExportingALie() throws {
        // A hand-corrupted row (the file edited outside the app): the export
        // REFUSES (throws) — it never silently exports "{}" as a session.
        let entry = SessionHistoryEntry(id: "x", bundleId: "b", songTitle: "T",
                                        part: "BASS", createdAt: "2026-11-29T00:00:00Z",
                                        gradeLetter: nil, overall: nil,
                                        transpositionSemitones: 0, tempoScale: 1.0,
                                        latencyOffset_ms: 0, tuningCents: 0,
                                        toleranceCents: nil,
                                        resultJSON: "{ not json")
        XCTAssertThrowsError(try SessionHistoryAnalysis.exportPayload(for: entry))
    }
}
