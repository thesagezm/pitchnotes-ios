import XCTest
@testable import PitchLogic

/// LongOperationProgress (L-618) — the human's rule 9 in ONE tested place:
/// every process that takes time shows a progress indicator, and the control
/// that started it is disabled while it runs.
final class LongOperationProgressTests: XCTestCase {

    // MARK: - Beginning

    func testBeginStartsAnIndeterminateOperation() {
        var progress = LongOperationProgress()
        XCTAssertEqual(progress.phase, .idle)
        XCTAssertFalse(progress.isRunning)

        XCTAssertTrue(progress.begin(title: "Deleting the imported songs…"))

        XCTAssertEqual(progress.phase, .running)
        XCTAssertTrue(progress.isRunning)
        XCTAssertEqual(progress.title, "Deleting the imported songs…")
        // Rule 3: an operation that cannot say how far it is shows a
        // SPINNER — never a bar stuck at 0%.
        XCTAssertNil(progress.fraction)
        XCTAssertFalse(progress.isDeterminate)
    }

    func testBeginCanStartADeterminateOperation() {
        var progress = LongOperationProgress()
        XCTAssertTrue(progress.begin(title: "Deleting…", determinate: true))
        XCTAssertEqual(progress.fraction, 0)
        XCTAssertTrue(progress.isDeterminate)
    }

    /// Rule 1: an operation cannot start twice — the control stays disabled
    /// and a double tap cannot launch two deletes.
    func testBeginIsRejectedWhileAnOperationIsRunning() {
        var progress = LongOperationProgress()
        progress.begin(title: "First…")
        XCTAssertFalse(progress.begin(title: "Second…"))
        XCTAssertEqual(progress.title, "First…")
        XCTAssertEqual(progress.phase, .running)
    }

    func testBeginIsAcceptedAgainAfterTheOperationFinished() {
        var progress = LongOperationProgress()
        progress.begin(title: "First…")
        progress.finish()
        XCTAssertTrue(progress.begin(title: "Second…"))
        XCTAssertEqual(progress.title, "Second…")
    }

    // MARK: - Advancing

    /// Rule 2: the fraction never goes backwards.
    func testAdvanceIsMonotonic() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)

        XCTAssertTrue(progress.advance(to: 0.4))
        XCTAssertEqual(progress.fraction, 0.4)

        // A later callback that reports LESS is clamped up, never backwards.
        XCTAssertTrue(progress.advance(to: 0.1))
        XCTAssertEqual(progress.fraction, 0.4)

        XCTAssertTrue(progress.advance(to: 0.9))
        XCTAssertEqual(progress.fraction, 0.9)
    }

    func testAdvanceClampsToTheUnitRange() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)

        progress.advance(to: -3)
        XCTAssertEqual(progress.fraction, 0)

        progress.advance(to: 4.2)
        XCTAssertEqual(progress.fraction, 1)
    }

    /// An indeterminate operation becomes determinate the first time it
    /// reports a fraction.
    func testAdvanceTurnsAnIndeterminateOperationDeterminate() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…")
        XCTAssertNil(progress.fraction)

        progress.advance(to: 0.25)
        XCTAssertEqual(progress.fraction, 0.25)
        XCTAssertTrue(progress.isDeterminate)
    }

    func testAdvanceSetsTheDetailLine() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)
        progress.advance(to: 0.5, detail: "Deleted 3 of 12 songs…")
        XCTAssertEqual(progress.detail, "Deleted 3 of 12 songs…")
    }

    func testUpdateChangesOnlyTheDetail() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)
        progress.advance(to: 0.5)
        progress.update(detail: "Reading the file…")
        XCTAssertEqual(progress.detail, "Reading the file…")
        XCTAssertEqual(progress.fraction, 0.5)
    }

    // MARK: - Finishing

    func testFinishMarksTheOperationFinishedAtOne() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)
        progress.advance(to: 0.6)

        XCTAssertTrue(progress.finish(detail: "All done."))

        XCTAssertEqual(progress.phase, .finished)
        XCTAssertFalse(progress.isRunning)
        XCTAssertEqual(progress.fraction, 1)
        XCTAssertEqual(progress.detail, "All done.")
    }

    /// A failure NEVER claims 100% — the screen says how far it got.
    func testFailKeepsTheFractionWhereItStopped() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)
        progress.advance(to: 0.4)

        XCTAssertTrue(progress.fail("Could not delete the song."))

        XCTAssertEqual(progress.phase, .failed)
        XCTAssertFalse(progress.isRunning)
        XCTAssertEqual(progress.fraction, 0.4)
        XCTAssertEqual(progress.detail, "Could not delete the song.")
    }

    /// Rule 4: only a RUNNING operation changes — a late callback from a
    /// finished operation cannot resurrect it.
    func testMutationsAreRefusedWhenTheOperationIsNotRunning() {
        var progress = LongOperationProgress()

        XCTAssertFalse(progress.advance(to: 0.5))
        XCTAssertFalse(progress.update(detail: "late"))
        XCTAssertFalse(progress.finish())
        XCTAssertFalse(progress.fail("late"))
        XCTAssertEqual(progress.phase, .idle)
        XCTAssertNil(progress.fraction)
    }

    func testResetReturnsToIdle() {
        var progress = LongOperationProgress()
        progress.begin(title: "Working…", determinate: true)
        progress.advance(to: 0.5)
        progress.reset()

        XCTAssertEqual(progress.phase, .idle)
        XCTAssertEqual(progress.title, "")
        XCTAssertNil(progress.detail)
        XCTAssertNil(progress.fraction)
    }

    // MARK: - The copy

    func testDeletedSongsCopyCountsTheBundles() {
        XCTAssertEqual(LongOperationCopy.deletedSongs(3, of: 12),
                       "Deleted 3 of 12 songs…")
        XCTAssertEqual(LongOperationCopy.deletedSongs(1, of: 1),
                       "Deleted 1 of 1 song…")
        XCTAssertEqual(LongOperationCopy.deletedSongs(0, of: 0),
                       "Nothing to delete.")
    }

    func testPercentCopySpeaksWholePercent() {
        XCTAssertEqual(LongOperationCopy.percent(0), "0%")
        XCTAssertEqual(LongOperationCopy.percent(0.456), "46%")
        XCTAssertEqual(LongOperationCopy.percent(1), "100%")
        XCTAssertEqual(LongOperationCopy.percent(4), "100%")
        XCTAssertEqual(LongOperationCopy.percent(-1), "0%")
    }

    func testWorkingCopySuffixesTheEllipsis() {
        XCTAssertEqual(LongOperationCopy.working("Importing"),
                       "Importing…")
    }

    func testDeletingSongCopyNamesTheSong() {
        XCTAssertEqual(LongOperationCopy.deletingSong("Seven"),
                       "Deleting “Seven”…")
    }
}
