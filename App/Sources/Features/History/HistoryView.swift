import SwiftUI
import Charts
import PitchLogic
import EngineCore

// HistoryView (J-404, UX §5.5) — the graded sessions' history, 100% local
// (D-4/D-55; "no social features, all local"). The screen is the UX's two
// layers:
//   · per-song: the trend sparkline (score per session) and that song's
//     session rows — date · part · grade chip (A–F) · score · tolerance;
//   · per-session: swipe-to-delete (the AC) and the JSON export (the C-18
//     file, shared as text).
//
// HONESTY: an unpublished accuracy renders "not assessable" — never 0%
// (D-54 §4); the demo path never records (LearnSessionModel skips it), so
// every number here is a real graded session of this device's owner.

@MainActor
final class HistoryModel: ObservableObject {

    @Published private(set) var entries: [SessionHistoryEntry] = []
    @Published private(set) var loadError: String?
    /// L-618: the ONE progress state. Reading the local database and
    /// deleting a row are disk operations — they show an indicator, and the
    /// delete action is disabled while one runs.
    @Published private(set) var operation: LongOperationProgress?

    /// True while an operation runs (the screen disables the delete).
    var isBusy: Bool { operation?.isRunning == true }

    func load() {
        guard !isBusy else { return }
        var progress = LongOperationProgress()
        progress.begin(title: LongOperationCopy.loadingHistory)
        operation = progress
        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> ([SessionHistoryEntry]?, String?) in
                do {
                    let store = try SessionHistoryStore(databaseURL: SessionHistoryWriter.databaseURL)
                    return (try store.entries(), nil)
                } catch {
                    return (nil, "The history could not be read: \(error.localizedDescription)")
                }
            }.value
            if let loaded = outcome.0 {
                entries = loaded
                loadError = nil
            } else {
                loadError = outcome.1
            }
            operation = nil
        }
    }

    func delete(_ entry: SessionHistoryEntry) {
        guard !isBusy else { return }
        var progress = LongOperationProgress()
        progress.begin(title: LongOperationCopy.deletingSession)
        operation = progress
        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> String? in
                do {
                    let store = try SessionHistoryStore(databaseURL: SessionHistoryWriter.databaseURL)
                    try store.delete(id: entry.id)
                    return nil
                } catch {
                    return "The session could not be deleted: \(error.localizedDescription)"
                }
            }.value
            operation = nil
            if let message = outcome {
                loadError = message
            }
            load()
        }
    }

    /// The bundle ids that have history, newest session first (the screen's
    /// song sections).
    var bundleIds: [String] {
        var seen: [String] = []
        for entry in entries where !seen.contains(entry.bundleId) {
            seen.append(entry.bundleId)
        }
        return seen
    }

    func sessions(for bundleId: String) -> [SessionHistoryEntry] {
        entries.filter { $0.bundleId == bundleId }
    }

    /// The song's trend (the sparkline's points — oldest → newest;
    /// not-assessable sessions never plotted, D-54).
    func trendPoints(for bundleId: String) -> [SessionHistoryAnalysis.TrendPoint] {
        SessionHistoryAnalysis.trendPoints(entries: sessions(for: bundleId))
    }

    private func decodedResult(for entry: SessionHistoryEntry) -> SessionResult? {
        try? entry.decodedResult()
    }

    func bestPhrases(for entry: SessionHistoryEntry) -> [PerPhraseResult] {
        guard let result = decodedResult(for: entry) else { return [] }
        return SessionHistoryAnalysis.bestPhrases(in: result)
    }

    func worstPhrases(for entry: SessionHistoryEntry) -> [PerPhraseResult] {
        guard let result = decodedResult(for: entry) else { return [] }
        return SessionHistoryAnalysis.worstPhrases(in: result)
    }

    /// The session's JSON export payload (the C-18 file, pretty) — nil for a
    /// corrupt row, which then exports NOTHING rather than a lie.
    func exportPayload(for entry: SessionHistoryEntry) -> String? {
        guard let data = try? SessionHistoryAnalysis.exportPayload(for: entry) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}

struct HistoryView: View {
    @StateObject private var model = HistoryModel()

    var body: some View {
        NavigationStack {
            Group {
                // L-618: the history load is a database read — the screen
                // shows its indicator instead of flashing the empty state.
                if model.isBusy {
                    ProgressView(model.operation?.title ?? LongOperationCopy.loadingHistory)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = model.loadError {
                    simpleState("History unavailable", systemImage: "externaldrive.badge.exclamationmark",
                                detail: error)
                } else if model.entries.isEmpty {
                    simpleState("No sessions yet", systemImage: "music.mic",
                                detail: "Graded sessions appear here — sing a part from the Library or the Learn tab.")
                } else {
                    songSections
                }
            }
            .background(Color.pnBackground)
            .navigationTitle("History")
            .onAppear { model.load() }
        }
    }

    /// iOS 16's honest empty/error state (ContentUnavailableView is 17+).
    private func simpleState(_ title: String, systemImage: String, detail: String) -> some View {
        VStack(spacing: Token.Spacing.s2) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(Color.pnTextSecondary)
                .accessibilityHidden(true)
            Text(title)
                .font(Token.Fonts.body)
                .fontWeight(.semibold)
            Text(detail)
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Token.Spacing.s4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var songSections: some View {
        List {
            ForEach(model.bundleIds, id: \.self) { bundleId in
                Section {
                    songSection(bundleId)
                } header: {
                    Text(model.sessions(for: bundleId).first?.songTitle ?? bundleId)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func songSection(_ bundleId: String) -> some View {
        let sessions = model.sessions(for: bundleId)
        let points = model.trendPoints(for: bundleId)

        // THE TREND (UX §5.5: "trend sparkline — score per session"). Empty
        // when no session published an accuracy number (the honest absence).
        if !points.isEmpty {
            Chart(points, id: \.sessionId) { point in
                LineMark(x: .value("Date", Self.date(point.createdAt) ?? .distantPast),
                         y: .value("Score", point.overall))
                PointMark(x: .value("Date", Self.date(point.createdAt) ?? .distantPast),
                          y: .value("Score", point.overall))
            }
            .chartYScale(domain: 0...1)
            .frame(height: 90)
            .accessibilityLabel("Score trend over \(points.count) sessions, latest \(Int(((points.last?.overall ?? 0) * 100).rounded())) percent")
        }

        ForEach(sessions, id: \.id) { entry in
            sessionRow(entry)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        model.delete(entry)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    // L-618: disabled while an operation runs.
                    .disabled(model.isBusy)
                    .accessibilityLabel("Delete the \(entry.songTitle) session from \(Self.rowDate(entry.createdAt))")
                }
        }
    }

    @ViewBuilder
    private func sessionRow(_ entry: SessionHistoryEntry) -> some View {
        // The part resolves from the C-1 rawValue (stable forever).
        let part = Part(rawValue: entry.part)
        // The phrase lists decode from the stored C-18 file (best/worst of
        // THE session — the honest per-session ranking, §5.5's lists).
        let best = model.bestPhrases(for: entry)
        let worst = model.worstPhrases(for: entry)

        VStack(alignment: .leading, spacing: Token.Spacing.s1) {
            HStack {
                // The grade chip (UX §5.5) — "—" when the grader published none.
                Text(entry.gradeLetter ?? "—")
                    .font(Token.Fonts.heading)
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, Token.Spacing.s2)
                    .padding(.vertical, 2)
                    .background(gradeColor(entry.gradeLetter), in: Capsule())
                    .accessibilityLabel("Grade \(entry.gradeLetter ?? "not available")")

                Text(part?.displayName ?? entry.part)
                    .font(Token.Fonts.body)
                    .fontWeight(.semibold)
                Spacer()
                Text(scoreLabel(entry))
                    .font(Token.Fonts.body)
                    .fontWeight(.semibold)
            }
            Text(Self.rowDate(entry.createdAt))
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
            // UX §5.5's row: "date · song/part · grade · score · tolerance used"
            Text("tolerance ±\(entry.toleranceCents.map(String.init) ?? "—") · key \(entry.transpositionSemitones >= 0 ? "+" : "")\(entry.transpositionSemitones) · tempo ×\(String(format: "%.2f", entry.tempoScale))")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)

            // Best/worst phrase chips (the row detail; the session's own
            // honest ranking — a phrase with no graded members is never
            // ranked, the grader's visibility rule).
            if let top = best.first, let bottom = worst.first {
                HStack(spacing: Token.Spacing.s2) {
                    Text("best phrase #\(top.phraseIndex + 1) \(Int((top.score * 100).rounded()))%")
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.inTune)
                    Text("worst phrase #\(bottom.phraseIndex + 1) \(Int((bottom.score * 100).rounded()))%")
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.octaveWarn)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Best phrase \(top.phraseIndex + 1) scored \(Int((top.score * 100).rounded())) percent; worst phrase \(bottom.phraseIndex + 1) scored \(Int((bottom.score * 100).rounded())) percent")
            }

            // The JSON export (the C-18 file, shared as text — iOS 16's
            // ShareLink; the app adds nothing to the system hop).
            if let payload = model.exportPayload(for: entry) {
                ShareLink(item: payload) {
                    Label("Export session JSON", systemImage: "square.and.arrow.up")
                        .font(Token.Fonts.caption)
                }
                .accessibilityHint("Shares the session's contract file as JSON")
            }
        }
        .padding(.vertical, Token.Spacing.s1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.songTitle), \(part?.displayName ?? entry.part), grade \(entry.gradeLetter ?? "not available"), \(scoreLabel(entry)), \(Self.rowDate(entry.createdAt))")
    }

    /// "82%" when published; "not assessable" when the accuracy was never
    /// published (D-54 §4 — never 0%).
    private func scoreLabel(_ entry: SessionHistoryEntry) -> String {
        entry.overall.map { "\(Int(($0 * 100).rounded()))%" } ?? "not assessable"
    }

    private func gradeColor(_ letter: String?) -> Color {
        switch letter {
        case "A": return .inTune
        case "B": return .pnAccent
        case "C": return .octaveWarn
        case "D", "F": return .flat
        default: return .pnTextSecondary
        }
    }

    /// The row's date line (the stored ISO stamp, shown in the user's format).
    private static func rowDate(_ iso: String) -> String {
        guard let date = date(iso) else { return iso }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private static func date(_ iso: String) -> Date? {
        ISO8601DateFormatter().date(from: iso)
    }
}
