import XCTest
@testable import PitchLogic

// ImportContinuation tests (L-630 — D-64 ruling 3, its premise corrected and
// its scope fixed by D-65). The decisions behind an import that keeps running
// while the human uses the rest of the app, and the WORDS that go with them:
// nothing here may cancel an import because a sheet was put away, nothing may
// ask iOS for time while no import runs, an outcome that arrives out of sight
// must stay visible, and no line may name a duration or promise a resumption.

final class ImportContinuationTests: XCTestCase {

    private let title = "Dear Lord and Father of Mankind"

    // MARK: - Putting the sheet away is not cancelling

    func testDismissingTheSheetWithAnImportAliveKeepsItRunning() {
        XCTAssertEqual(ImportContinuation.sheetDismissal(inFlight: true), .keepRunning)
    }

    func testDismissingTheSheetWithNothingInFlightIsAReset() {
        XCTAssertEqual(ImportContinuation.sheetDismissal(inFlight: false), .reset)
    }

    // MARK: - Leaving the app

    func testLeavingTheAppWithAnImportAliveAsksForTime() {
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .background, inFlight: true, requestHeld: false),
            .request)
        // Already holding one: the decision is the same — the holder keeps it.
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .background, inFlight: true, requestHeld: true),
            .request)
    }

    func testLeavingTheAppWithNoImportAsksForNothing() {
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .background, inFlight: false, requestHeld: false),
            .leave)
    }

    func testReturningToTheAppHandsTheRequestBack() {
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .active, inFlight: true, requestHeld: true),
            .release)
    }

    func testReturningWithoutARequestChangesNothing() {
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .active, inFlight: false, requestHeld: false),
            .leave)
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .active, inFlight: true, requestHeld: false),
            .leave)
    }

    func testTheTransientInactiveStateNeverAsksAndNeverReleases() {
        for inFlight in [false, true] {
            for held in [false, true] {
                XCTAssertEqual(
                    ImportContinuation.backgroundTime(scene: .inactive, inFlight: inFlight, requestHeld: held),
                    .leave)
            }
        }
    }

    func testAnImportThatEndedWhileTheAppWasAwayLeavesItToTheImport() {
        // The END of an import hands the request back itself. A scene event for
        // a state the app has already left behind must not act again.
        XCTAssertEqual(
            ImportContinuation.backgroundTime(scene: .background, inFlight: false, requestHeld: true),
            .leave)
    }

    // MARK: - A processing-task wake

    func testAWakeWithAnImportAliveIsHeld() {
        XCTAssertEqual(ImportContinuation.processingTaskPlan(inFlight: true), .hold)
    }

    func testAWakeWithNothingAliveHandsTheTimeStraightBack() {
        // The app was launched with no import in memory. There is no persisted
        // job to pick up, so the honest act is to complete at once — the task
        // is never held to look busy.
        XCTAssertEqual(ImportContinuation.processingTaskPlan(inFlight: false), .complete)
    }

    // MARK: - The Library banner

    func testNoBannerWhileTheSheetIsUp() {
        for outcome in [ImportContinuation.Outcome.running, .finished, .failed, .gone] {
            XCTAssertEqual(
                ImportContinuation.banner(outcome: outcome, title: title, hidden: false),
                .none)
        }
    }

    func testAPutAwayImportShowsItsProgressOnTheBanner() {
        XCTAssertEqual(
            ImportContinuation.banner(outcome: .running, title: title, hidden: true),
            .running(title: title))
    }

    func testAnOutcomeThatArrivedOutOfSightStaysOnTheBanner() {
        // The human put the sheet away, then the import ended without them.
        // A finished or failed import is NOT dropped — it waits on the banner.
        XCTAssertEqual(
            ImportContinuation.banner(outcome: .finished, title: title, hidden: true),
            .finished(title: title))
        XCTAssertEqual(
            ImportContinuation.banner(outcome: .failed, title: title, hidden: true),
            .failed(title: title))
    }

    func testACancelledImportLeavesNoBanner() {
        // [Cancel] ends at idle (C-8): nothing is left to report.
        XCTAssertEqual(
            ImportContinuation.banner(outcome: .gone, title: title, hidden: true),
            .none)
    }

    func testTheBannerAlwaysOffersShowWhenItIsShown() {
        for outcome in [ImportContinuation.Outcome.running, .finished, .failed] {
            let banner = ImportContinuation.banner(outcome: outcome, title: title, hidden: true)
            XCTAssertTrue(banner.isShown)
        }
        XCTAssertFalse(ImportContinuation.Banner.none.isShown)
    }

    func testAnUntitledImportIsSpokenOfWithoutEmptyQuotes() {
        let untitled: [ImportContinuation.Outcome] = [.running, .finished, .failed]
        var seen: Set<String> = []
        for outcome in untitled {
            let line = ImportContinuationCopy.bannerTitle(
                ImportContinuation.banner(outcome: outcome, title: "", hidden: true))
            XCTAssertFalse(line.isEmpty)
            XCTAssertFalse(line.contains("“"), "an empty title left quotes behind: \(line)")
            XCTAssertFalse(line.contains("”"), "an empty title left quotes behind: \(line)")
            seen.insert(line)
        }
        XCTAssertEqual(seen.count, untitled.count, "the three outcomes read differently")
    }

    func testTheBannerHeadlineCarriesTheTitleAndTellsTheOutcomesApart() {
        XCTAssertEqual(
            ImportContinuationCopy.bannerTitle(.running(title: title)), "Importing “\(title)”")
        XCTAssertEqual(
            ImportContinuationCopy.bannerTitle(.finished(title: title)), "“\(title)” added to Library")
        XCTAssertEqual(
            ImportContinuationCopy.bannerTitle(.failed(title: title)), "Import failed — “\(title)”")
        XCTAssertEqual(ImportContinuationCopy.bannerTitle(.none), "")
    }

    func testTheBannerProgressLineKeepsARoundingOvershootInsideTheBar() {
        XCTAssertEqual(ImportContinuationCopy.bannerProgress(percent: 43, stage: "Remove instruments"),
                       "43% · Remove instruments")
        XCTAssertEqual(ImportContinuationCopy.bannerProgress(percent: -5, stage: "Decode"), "0% · Decode")
        XCTAssertEqual(
            ImportContinuationCopy.bannerProgress(percent: 140, stage: "Build song bundle"),
            "100% · Build song bundle")
    }

    // MARK: - The walk the human will take

    func testHideThenFinishOutOfSightThenShowThenDone() {
        var hidden = false
        var outcome = ImportContinuation.Outcome.running

        // The sheet is up and the import runs: no banner.
        XCTAssertEqual(ImportContinuation.banner(outcome: outcome, title: title, hidden: hidden), .none)

        // [Hide] (or a swipe) with the import alive.
        XCTAssertEqual(ImportContinuation.sheetDismissal(inFlight: true), .keepRunning)
        hidden = true
        XCTAssertEqual(
            ImportContinuation.banner(outcome: outcome, title: title, hidden: hidden),
            .running(title: title))

        // The import finishes while the human is elsewhere.
        outcome = .finished
        XCTAssertEqual(
            ImportContinuation.banner(outcome: outcome, title: title, hidden: hidden),
            .finished(title: title))

        // [Show] brings the sheet back: the banner steps aside for it.
        hidden = false
        XCTAssertEqual(ImportContinuation.banner(outcome: outcome, title: title, hidden: hidden), .none)

        // [Done]: nothing is in flight, so the dismissal is a plain reset.
        XCTAssertEqual(ImportContinuation.sheetDismissal(inFlight: false), .reset)
        outcome = .gone
        XCTAssertEqual(ImportContinuation.banner(outcome: outcome, title: title, hidden: hidden), .none)
    }

    func testHideThenCancelThenAShowLeavesNothingToShow() {
        // Hidden, then cancelled (from the sheet): the state returns to idle
        // and no banner survives.
        XCTAssertEqual(
            ImportContinuation.banner(outcome: .gone, title: title, hidden: true), .none)
    }

    // MARK: - The words

    func testNoLineNamesADuration() {
        // How long iOS lets anything run is the system's decision. A number in
        // the app's copy would be a measurement nobody took (D-51 §5).
        for line in ImportContinuationCopy.everyLine {
            XCTAssertFalse(line.contains(where: \.isNumber), "a duration crept into: \(line)")
        }
    }

    func testNoLinePromisesAResumptionOrUnboundedTime() {
        // "iOS decides" is the most this app may say. In particular the
        // ruling's own suggested sentence — that the import "resumes from its
        // last completed stage" — describes a feature that does not exist.
        let promises = ["resum", "guarante", "always", "will continue", "forever",
                        "indefinitely", "as long as", "unbounded"]
        for line in ImportContinuationCopy.everyLine.map({ $0.lowercased() }) {
            for promise in promises {
                XCTAssertFalse(line.contains(promise), "“\(promise)” in: \(line)")
            }
        }
    }

    func testTheCaptionSaysTheThreeThingsThatAreTrue() {
        let caption = ImportContinuationCopy.runningCaption
        // 1. it keeps running in the app;
        XCTAssertTrue(caption.contains("keeps running while you use other parts of PitchNotes"))
        // 2. iOS decides, not the app;
        XCTAssertTrue(caption.contains("iOS decides how long it continues"))
        // 3. a closed app loses it, and nothing partial is saved (C-2.2).
        XCTAssertTrue(caption.contains("this import is lost and nothing partial is saved"))
    }

    func testTheListThatTheHonestyTestsReadIsNotEmpty() {
        XCTAssertGreaterThan(ImportContinuationCopy.everyLine.count, 7)
    }
}
