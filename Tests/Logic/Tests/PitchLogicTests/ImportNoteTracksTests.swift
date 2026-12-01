import XCTest
import PitchLogic

// L-613 · What the import screen SAYS about the note tracks.
//
// The honesty rule (D-12): a bundle that carries no note tracks must be
// called out as such — with the reason — and a bundle that carries them must
// be called out with the parts. Neither state may be shown as the other.
//
// NOTE (the L-615 lesson, applied here on purpose): the part list is in the
// contract's NUMERIC DISPLAY order (C-1 `sortOrder`: T1 = 2 < BASS = 6), NOT
// the voice-rank prose ("bass < t1"). The test below pins the DISPLAY order
// — that is what the user reads in the UI.

final class ImportNoteTracksTests: XCTestCase {

    func testProducedNamesEveryPartInDisplayOrder() {
        XCTAssertEqual(ImportNoteTracks.outcome(
            parts: [.bass, .t1], modelInstalled: false).resultLine,
            "Note tracks: T1, BASS — the reference notes are in the bundle.")
    }

    func testNoNotesFoundIsStatedWhenTheModelWasOnTheDevice() {
        XCTAssertEqual(ImportNoteTracks.outcome(
            parts: [], modelInstalled: true).resultLine,
            "Note tracks: none — the transcription ran and found no notes in this song.")
    }

    func testModelNotInstalledIsStatedAsTheReason() {
        XCTAssertEqual(ImportNoteTracks.outcome(
            parts: [], modelInstalled: false).resultLine,
            "No note tracks: the basic-pitch weights are not on this device (Settings → Models).")
    }

    /// A non-empty list WINS over the model state: the parts are the disk
    /// truth, so a "model not installed" line must never be shown for a
    /// bundle that actually carries notes.
    func testThePartsWinOverTheModelState() {
        let outcome = ImportNoteTracks.outcome(parts: [.vocals], modelInstalled: false)
        guard case .produced = outcome else {
            XCTFail("a bundle that carries notes must report .produced")
            return
        }
    }
}