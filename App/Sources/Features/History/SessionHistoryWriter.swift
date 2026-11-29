import Foundation
import PitchLogic

// The app's shared history writer (J-404): the ONE SessionHistoryStore the
// process uses, opened lazily on Application Support. The store itself is
// PitchLogic's tested type; this facade is only the app-side home of the
// database file and the honest failure answer ("the row did not save") that
// the results screen can show without ever faking a successful save.
enum SessionHistoryWriter {

    /// The database file (Application Support/history/sessions.sqlite —
    /// 100% local, never synced, D-4/D-55).
    static let databaseURL: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory,
                                               in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("history", isDirectory: true)
            .appendingPathComponent("sessions.sqlite")
    }()

    /// Records one graded session; nil = saved, non-nil = the honest failure
    /// reason for the results screen. Never throws across the UI boundary.
    static func record(_ result: SessionResult, songTitle: String) -> String? {
        do {
            let store = try SessionHistoryStore(databaseURL: databaseURL)
            try store.record(result, songTitle: songTitle)
            return nil
        } catch {
            return "This session was not saved to history: \(error.localizedDescription)"
        }
    }
}
