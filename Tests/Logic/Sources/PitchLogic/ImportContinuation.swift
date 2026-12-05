import Foundation

// L-630 (D-64 ruling 3 — its premise corrected and its scope fixed by D-65) —
// the PURE decisions behind an import that keeps running while the human uses
// the rest of the app, and ASKS iOS for time when they leave it.
//
// D-64 RULED THAT THE IMPORT "ALREADY CONTINUES WHILE THE USER MOVES AROUND
// THE APP (an async task, not a modal)". IT DID NOT: the sheet could not be
// put away while the import ran, and a dismissal cancelled the Task. The
// decisions here are what make it true, and what keep the app's WORDS true:
//
//   - putting the sheet away is not cancelling: with an import alive a
//     dismissal only hides the sheet; with nothing alive it is a reset;
//   - the Library banner stands in for the sheet, and an outcome that arrived
//     out of sight (finished, failed) STAYS on the banner until the human has
//     seen it — it is never dropped silently;
//   - background time is asked for when the app leaves the foreground with an
//     import alive, and handed back the moment the app returns; nothing is
//     asked while no import runs;
//   - a processing-task wake is HELD only while an import is alive in this
//     process; otherwise the time goes straight back — the app never pretends
//     there is work;
//   - the copy names no duration and promises no resumption. iOS decides how
//     long a background task runs, and nothing resumes an import once the
//     process is gone (a resumable import is a follow-up row, D-65).
public enum ImportContinuation {

    // MARK: - Putting the sheet away

    /// What a dismissal of the import sheet means.
    public enum SheetDismissal: Equatable {
        /// An import is alive: the sheet goes away and the import KEEPS
        /// RUNNING (the Library banner is the way back).
        case keepRunning
        /// Nothing is in flight: the dismissal is a plain reset.
        case reset
    }

    public static func sheetDismissal(inFlight: Bool) -> SheetDismissal {
        inFlight ? .keepRunning : .reset
    }

    // MARK: - Leaving the app

    /// The scene's activity, platform-neutral. The app maps SwiftUI's
    /// `ScenePhase` onto it; `.inactive` is the transient state of a
    /// notification pull-down or the app switcher — never a reason to act.
    public enum SceneActivity: Equatable {
        case active
        case inactive
        case background
    }

    public enum BackgroundTime: Equatable {
        /// The app left the foreground with an import alive: ask iOS for time.
        case request
        /// The app is back in the foreground, still holding a request: hand it
        /// back.
        case release
        /// Nothing to do.
        case leave
    }

    /// - Parameter requestHeld: the app is holding a background-time request
    ///   right now. The END of an import hands its request back by itself, so
    ///   a scene event for a state the app has already left behind must not
    ///   ask again.
    public static func backgroundTime(
        scene: SceneActivity, inFlight: Bool, requestHeld: Bool
    ) -> BackgroundTime {
        switch scene {
        case .background:
            return inFlight ? .request : .leave
        case .active:
            return requestHeld ? .release : .leave
        case .inactive:
            return .leave
        }
    }

    // MARK: - A processing-task wake

    public enum ProcessingTaskPlan: Equatable {
        /// An import is alive in this process: keep the task open until the
        /// import ends — that is the time the import gets.
        case hold
        /// Nothing is alive in this process: hand the time straight back.
        case complete
    }

    public static func processingTaskPlan(inFlight: Bool) -> ProcessingTaskPlan {
        inFlight ? .hold : .complete
    }

    // MARK: - The Library banner

    /// Where the import stands, in the banner's terms.
    public enum Outcome: Equatable {
        /// Running, or cancelling while the engine unwinds.
        case running
        case finished
        case failed
        /// Idle, or the setup screen — nothing to report.
        case gone
    }

    public enum Banner: Equatable {
        case none
        case running(title: String)
        case finished(title: String)
        case failed(title: String)

        public var isShown: Bool { self != .none }
    }

    /// What the Library says while the import sheet is put away.
    ///
    /// With the sheet up there is never a banner — the sheet IS the import's
    /// face. Put away, an alive import shows its progress and an outcome that
    /// arrived out of sight stays until the human opens it.
    public static func banner(outcome: Outcome, title: String, hidden: Bool) -> Banner {
        guard hidden else { return .none }
        switch outcome {
        case .running: return .running(title: title)
        case .finished: return .finished(title: title)
        case .failed: return .failed(title: title)
        case .gone: return .none
        }
    }
}

/// The WORDS of L-630 — every line in one place, so nothing the app says about
/// the background is written twice (and the honesty tests read them all).
///
/// NO LINE NAMES A DURATION, and NONE promises that an import resumes or that
/// it runs for as long as it needs: iOS decides how long a background task
/// runs, and nothing in this app resumes an import once the process is gone
/// (D-12 honesty; D-65). "Resumes from its last completed stage" was the
/// ruling's suggested sentence and is NOT the app's: until a resumable import
/// exists, it would be a claim.
public enum ImportContinuationCopy {

    /// Under the progress bar for the WHOLE import. (Until L-630 a background
    /// line was shown only while the app was in the background — where nobody
    /// could read it.)
    public static let runningCaption = "The import keeps running while you use other parts of PitchNotes. Once you leave the app, iOS decides how long it continues — if PitchNotes is closed, this import is lost and nothing partial is saved."

    /// The setup screen's Start button.
    public static let startHint = "Separation runs on this device. You can put the import screen away and keep using PitchNotes while it runs."

    /// The import sheet's control while an import runs (there is no [Close]
    /// then — a dismissal no longer cancels, so [Cancel import] is the way to
    /// stop an import).
    public static let hideTitle = "Hide"
    public static let hideHint = "Puts this screen away. The import keeps running; its progress stays at the top of the Library."

    /// The Library banner's control.
    public static let showTitle = "Show"
    public static let showHint = "Brings the import screen back."

    /// Why + does nothing while an import runs.
    public static let anotherImportHint = "One import at a time. Wait for this one, or open it and cancel it."

    /// The banner's second line while the import runs.
    public static let bannerRunningDetail = "It keeps running while you use the app. Once you leave PitchNotes, iOS decides how long it continues."

    /// The banner's headline. An untitled import is spoken of without quotes.
    public static func bannerTitle(_ banner: ImportContinuation.Banner) -> String {
        switch banner {
        case .none:
            return ""
        case .running(let title):
            return title.isEmpty ? "Importing" : "Importing “\(title)”"
        case .finished(let title):
            return title.isEmpty ? "Added to Library" : "“\(title)” added to Library"
        case .failed(let title):
            return title.isEmpty ? "Import failed" : "Import failed — “\(title)”"
        }
    }

    /// The banner's progress line. The percent is the caller's measurement —
    /// this rule invents no number, it only keeps a rounding overshoot inside
    /// the bar's own range.
    public static func bannerProgress(percent: Int, stage: String) -> String {
        "\(max(0, min(100, percent)))% · \(stage)"
    }

    /// Every line the tests read as one list — a new line added to this type
    /// must be added here too, so the honesty tests keep covering the words.
    public static var everyLine: [String] {
        [
            runningCaption, startHint, hideTitle, hideHint, showTitle, showHint, anotherImportHint,
            bannerRunningDetail,
            ImportContinuationCopy.bannerTitle(.running(title: "Song")),
            ImportContinuationCopy.bannerTitle(.finished(title: "Song")),
            ImportContinuationCopy.bannerTitle(.failed(title: "Song")),
        ]
    }
}
