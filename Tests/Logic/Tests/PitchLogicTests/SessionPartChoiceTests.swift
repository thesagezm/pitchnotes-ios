import XCTest
@testable import PitchLogic
import EngineCore

/// SessionPartChoiceTests (L-623 — the human's device trip, item 5.1).
///
/// THE REGRESSION THIS SUITE PINS: **a real import carries ONE note track —
/// `notes/VOCALS.json` — and the graded session must still be able to start
/// against it.** The old launcher filtered on `Part.isSingableVoice`, which
/// excludes `VOCALS`, so the part list was empty and the Start button was
/// greyed out on the device (the human's 5.1).
final class SessionPartChoiceTests: XCTestCase {

    private func track(_ part: Part, notes: Int) -> NoteTrack {
        NoteTrack(part: part,
                  notes: (0..<notes).map { index in
                      Note(start_s: Double(index) * 0.5,
                           end_s: Double(index) * 0.5 + 0.4,
                           midi: 48 + index,
                           cents_ref: 0,
                           confidence: 0.9)
                  })
    }

    // MARK: - The device bug, pinned

    /// THE TWO-STEM IMPORT: one vocals track, one instrumental stem. The
    /// vocals track IS the singing — the session must be able to start.
    func testTwoStemVocalsTrackIsOfferable() {
        let tracks: [Part: NoteTrack] = [.vocals: track(.vocals, notes: 12)]
        XCTAssertEqual(SessionPartChoice.offerableParts(tracks: tracks), [.vocals],
                       "the two-stem bundle's VOCALS track is what the singer sings against")
        XCTAssertEqual(SessionPartChoice.defaultPart(tracks: tracks), .vocals)
        XCTAssertTrue(SessionPartChoice.isOfferable(.vocals, tracks: tracks))
    }

    /// The accompaniment and the vocal percussion are NOT song targets.
    func testAccompanimentAndVPAreNeverOffered() {
        let tracks: [Part: NoteTrack] = [
            .instrumental: track(.instrumental, notes: 40),
            .vp: track(.vp, notes: 8),
        ]
        XCTAssertTrue(SessionPartChoice.offerableParts(tracks: tracks).isEmpty)
    }

    /// A part with NO track is not offered (there is nothing to sing).
    func testPartWithoutATrackIsNotOffered() {
        let tracks: [Part: NoteTrack] = [.t1: track(.t1, notes: 4)]
        XCTAssertEqual(SessionPartChoice.offerableParts(tracks: tracks), [.t1])
        XCTAssertFalse(SessionPartChoice.isOfferable(.t2, tracks: tracks))
    }

    /// A part whose track is EMPTY is not offered — the voice never sang, so
    /// there is nothing to sing against (the absence is data, not a song).
    func testEmptyTrackIsNotOffered() {
        let tracks: [Part: NoteTrack] = [
            .t1: track(.t1, notes: 5),
            .t2: track(.t2, notes: 0),
        ]
        XCTAssertEqual(SessionPartChoice.offerableParts(tracks: tracks), [.t1])
    }

    /// No tracks at all ⇒ nothing to offer (the honest empty state; the
    /// launcher disables Start rather than pretending).
    func testNoTracksOffersNothing() {
        XCTAssertTrue(SessionPartChoice.offerableParts(tracks: [:]).isEmpty)
        XCTAssertNil(SessionPartChoice.defaultPart(tracks: [:]))
    }

    // MARK: - The display order (C-1's sortOrder)

    /// THE ORDER IS THE CONTRACT'S DISPLAY ORDER — T1 first, Bass last.
    /// `Part.allCases` is the DECLARATION order (bass first), so the old
    /// `allCases.filter { … }` picked BASS as the default part of a
    /// four-voice bundle.
    func testPartsAreOfferedInContractDisplayOrder() {
        let tracks: [Part: NoteTrack] = [
            .bass: track(.bass, notes: 3),
            .baritone: track(.baritone, notes: 3),
            .t2: track(.t2, notes: 3),
            .t1: track(.t1, notes: 3),
        ]
        XCTAssertEqual(SessionPartChoice.offerableParts(tracks: tracks),
                       [.t1, .t2, .baritone, .bass])
        XCTAssertEqual(SessionPartChoice.defaultPart(tracks: tracks), .t1)
    }

    /// The barbershop quintet's five voices, in order.
    func testQuintetOrder() {
        let tracks: [Part: NoteTrack] = [
            .t1: track(.t1, notes: 2), .t2: track(.t2, notes: 2),
            .baritenor: track(.baritenor, notes: 2),
            .baritone: track(.baritone, notes: 2), .bass: track(.bass, notes: 2),
        ]
        XCTAssertEqual(SessionPartChoice.offerableParts(tracks: tracks),
                       [.t1, .t2, .baritenor, .baritone, .bass])
    }
}
