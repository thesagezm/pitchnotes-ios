import Foundation

// J-404 · The history's PURE analysis — the trend points, the best/worst
// phrases and the session JSON export. No GRDB here (the store hands over
// decoded types); everything is deterministic and unit-tested.
//
// THE HONESTY RAILS (D-54): a trend point exists ONLY where an accuracy
// number was actually published — a not-assessable session is never plotted
// as a 0 (that would invent a bad grade out of "we could not assess it").
// "Best"/"worst" phrase lists come from `perPhrase` — phrases with no graded
// members are not in that list at all (the grader's own visibility rule),
// so nothing is silently ranked.

public enum SessionHistoryAnalysis {

    // MARK: - Trends (the song page's sparkline, UX §5.5)

    /// One trend point: when the session ran, and the accuracy that was
    /// published for it.
    public struct TrendPoint: Equatable, Sendable {
        public let sessionId: String
        public let createdAt: String
        public let overall: Double
    }

    /// The song's trend, OLDEST → newest (a sparkline reads left→right in
    /// time). Sessions whose accuracy was never published are EXCLUDED, not
    /// plotted at 0.
    public static func trendPoints(entries: [SessionHistoryEntry]) -> [TrendPoint] {
        entries
            .compactMap { entry -> TrendPoint? in
                guard let overall = entry.overall else { return nil }
                return TrendPoint(sessionId: entry.id,
                                  createdAt: entry.createdAt,
                                  overall: overall)
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: - Best / worst phrases

    /// The highest-scoring phrases of a result (best first). The phrase list
    /// is the grader's own `perPhrase` — a phrase absent from it (all its
    /// notes not assessable) is never ranked.
    public static func bestPhrases(in result: SessionResult, limit: Int = 3) -> [PerPhraseResult] {
        rankedPhrases(in: result, limit: limit, ascending: false)
    }

    /// The lowest-scoring phrases of a result (worst first). Same rule.
    public static func worstPhrases(in result: SessionResult, limit: Int = 3) -> [PerPhraseResult] {
        rankedPhrases(in: result, limit: limit, ascending: true)
    }

    private static func rankedPhrases(in result: SessionResult, limit: Int,
                                      ascending: Bool) -> [PerPhraseResult] {
        let phrases = result.perPhrase ?? []
        let sorted = ascending
            ? phrases.sorted { $0.score < $1.score }
            : phrases.sorted { $0.score > $1.score }
        return Array(sorted.prefix(limit))
    }

    // MARK: - The session JSON export (the C-18 file, pretty)

    /// The export payload for one entry: the stored C-18 result decoded and
    /// re-encoded PRETTY (sorted keys) — the exact contract shape, ready for
    /// a file share. Throws when the stored JSON no longer decodes: a corrupt
    /// row is surfaced to the user, never silently exported as "{}".
    public static func exportPayload(for entry: SessionHistoryEntry) throws -> Data {
        let result = try entry.decodedResult()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(result)
    }
}
