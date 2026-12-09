import XCTest
@testable import PitchLogic
import EngineCore

// L-620 · What the import screen SAYS about the per-voice split.
//
// THE HONESTY RULE (D-12 + D-63 §4): the split is a BEST-EFFORT separation
// with audible bleed — the copy never says "isolated", "clean" or "perfect",
// and it always says "best guess" / "best-effort" / "bleed". A voice set
// with more parts than the song has voices gives the extra part a
// unison-flagged DOUBLED note (P-303/D-41 §3) — the copy NAMES that lane
// instead of leaving the human to discover it by ear.
//
// THE DERIVED LABEL (C-2.1 frozen): a bundle carrying voice parts WAS split
// — EXCEPT the mock engine's bundle, which carries five voice parts as a
// DEMO (D-12 in BOTH directions).

final class ImportVoiceSplitTests: XCTestCase {

    // MARK: - Helpers

    private func summary(parts: [Part],
                         noteCounts: [Part: Int],
                         unisonNoteCounts: [Part: Int] = [:],
                         voiceSet: VoiceSetPreset = .barbershopQuartet) -> VoiceSplitSummary {
        VoiceSplitSummary(voiceSet: voiceSet,
                          parts: parts,
                          noteCounts: noteCounts,
                          unisonNoteCounts: unisonNoteCounts,
                          meanConfidence: [:],
                          isolationVersion: "pitch-tracked-isolation-0.1.0")
    }

    /// Every string the copy can produce — the union the wording rules are
    /// checked against.
    private var allCopy: [String] {
        var lines: [String] = []
        lines.append(ImportVoiceSplitCopy.pickerTitle)
        for set in VoiceSetPreset.allCases {
            lines.append(ImportVoiceSplitCopy.explanation(for: set))
        }
        lines.append(ImportVoiceSplitCopy.caveatLine)
        lines.append(ImportVoiceSplitCopy.laneFooterForSplit)
        lines.append(ImportVoiceSplitCopy.unavailableLine(.noVocalStem))
        lines.append(ImportVoiceSplitCopy.unavailableLine(.noPosterior))
        lines.append(ImportVoiceSplitCopy.unavailableLine(.noNotesFound))
        lines.append(ImportVoiceSplitCopy.unavailableLine(.posteriorFailed("boom")))
        lines.append(ImportVoiceSplitCopy.unavailableLine(.splitFailed("bang")))
        lines.append(ImportVoiceSplitCopy.doubledLine([.t1, .t2]))
        return lines
    }

    // MARK: - The mixed set says nothing

    /// The MIXED set (the default) had no split to report — the done screen
    /// stays silent. Silence is the honest answer; "0 voices split" is not.
    func testTheMixedSetSaysNothing() {
        XCTAssertTrue(ImportVoiceSplitCopy.report(for: .notRequested).isEmpty)
    }

    // MARK: - The split line's exact text

    /// The assignment line names the voices (the contract's RAW VALUES, in
    /// the summary's order) and their note counts.
    func testTheSplitLineNamesTheVoicesAndTheirCounts() {
        let summary = summary(parts: [.t1, .t2, .baritone, .bass],
                              noteCounts: [.t1: 34, .t2: 12, .baritone: 51, .bass: 40])
        XCTAssertEqual(ImportVoiceSplitCopy.assignedLine(summary),
                       "Voices split: assigned T1, T2, BARITONE, BASS — 34/12/51/40 notes.")
    }

    /// A voice that never sang reads 0 — the absence is stated, never
    /// padded, never dropped from the list.
    func testASilentVoiceReadsZero() {
        let summary = summary(parts: [.t1, .t2],
                              noteCounts: [.t1: 34, .t2: 0])
        XCTAssertEqual(ImportVoiceSplitCopy.assignedLine(summary),
                       "Voices split: assigned T1, T2 — 34/0 notes.")
    }

    /// The report of a split is the assignment line + the caveat — and the
    /// doubled line when there is one.
    func testTheReportCarriesTheAssignmentAndTheCaveat() {
        let summary = summary(parts: [.t1, .t2],
                              noteCounts: [.t1: 10, .t2: 8])
        let report = ImportVoiceSplitCopy.report(for: .split(summary))
        XCTAssertEqual(report.count, 2)
        XCTAssertEqual(report[0], ImportVoiceSplitCopy.assignedLine(summary))
        XCTAssertEqual(report[1], ImportVoiceSplitCopy.caveatLine)
    }

    // MARK: - The doubled lane

    /// A voice set with MORE parts than the song has voices does NOT give
    /// the extra part an empty lane: the assignment lets a unison FILL A
    /// GAP (P-303/D-41 §3), so the extra part gets a unison-flagged doubled
    /// note and BOTH lanes carry that voice halved. The copy NAMES the
    /// doubled lane.
    func testADoubledVoiceIsNamed() {
        let summary = summary(parts: [.t1, .t2, .baritenor, .baritone, .bass],
                              noteCounts: [.t1: 55, .t2: 55, .baritenor: 0, .baritone: 40, .bass: 40],
                              unisonNoteCounts: [.t1: 55, .t2: 55])
        XCTAssertEqual(ImportVoiceSplitCopy.doubledLanes(summary), [.t1, .t2])
        XCTAssertEqual(ImportVoiceSplitCopy.doubledLine([.t1, .t2]),
                       "T1 and T2 carry the same notes — a doubled voice. This song may have fewer voices than the set you chose; pick a smaller set and import again if that is wrong.")
        let report = ImportVoiceSplitCopy.report(for: .split(summary))
        XCTAssertEqual(report.count, 3, "the doubled line joins the assignment + the caveat")
        XCTAssertEqual(report[2], ImportVoiceSplitCopy.doubledLine([.t1, .t2]))
    }

    /// A lane whose notes are NOT all unisons is not a doubled lane — and a
    /// SILENT lane is never one (0 notes is not "every note is a unison").
    func testAPartlyUnisonLaneIsNotDoubled() {
        let summary = summary(parts: [.t1, .t2],
                              noteCounts: [.t1: 10, .t2: 10],
                              unisonNoteCounts: [.t1: 3, .t2: 3])
        XCTAssertTrue(ImportVoiceSplitCopy.doubledLanes(summary).isEmpty)
    }

    func testASilentLaneIsNotDoubled() {
        let summary = summary(parts: [.t1, .t2],
                              noteCounts: [.t1: 10, .t2: 0],
                              unisonNoteCounts: [.t1: 0, .t2: 0])
        XCTAssertTrue(ImportVoiceSplitCopy.doubledLanes(summary).isEmpty)
    }

    // MARK: - Every unavailable reason is said

    /// Each reason is stated in words, and the line always ends by saying
    /// what the bundle therefore holds.
    func testEveryUnavailableReasonIsSaid() {
        let cases: [(VoiceSplitUnavailableReason, String)] = [
            (.noVocalStem, "there is no vocal track to split"),
            (.noPosterior, "the note-reading model (basic-pitch) is not on this device (Settings → Models)"),
            (.noNotesFound, "no notes were found in the vocal track"),
            (.posteriorFailed("bridge died"), "reading the voices failed (bridge died)"),
            (.splitFailed("fft overflow"), "splitting the audio failed (fft overflow)"),
        ]
        for (reason, why) in cases {
            let line = ImportVoiceSplitCopy.unavailableLine(reason)
            XCTAssertEqual(line,
                           "The voices were not split — \(why). The song has one mixed vocal track.")
            XCTAssertTrue(line.hasSuffix("The song has one mixed vocal track."))
            XCTAssertEqual(ImportVoiceSplitCopy.report(for: .unavailable(reason)), [line])
        }
    }

    // MARK: - The wording rules (D-63 §4)

    /// THE COPY NEVER claims a perfect separation. It always says what the
    /// split actually is: a best guess, a best-effort separation, with bleed.
    func testTheCopyNeverClaimsACleanSeparation() {
        let copy = allCopy.joined(separator: "\n").lowercased()
        XCTAssertFalse(copy.contains("isolat"), "the copy must never call a lane 'isolated'")
        XCTAssertFalse(copy.contains("clean"), "the copy must never call a lane 'clean'")
        XCTAssertFalse(copy.contains("perfect"), "the copy must never call a lane 'perfect'")
        XCTAssertTrue(copy.contains("best guess"))
        XCTAssertTrue(copy.contains("bleed"))
        XCTAssertTrue(copy.contains("best-effort"))
    }

    // MARK: - The derived label (C-2.1 frozen)

    /// A bundle carrying voice parts WAS split — when it did not come from
    /// the mock engine.
    func testASplitBundleIsRecognised() {
        let parts: [Part] = [.t1, .t2, .baritone, .bass]
        XCTAssertTrue(ImportVoiceSplitCopy.isSplit(parts: parts, engineVersion: "pitch-tracked-isolation-0.1.0"))
        XCTAssertEqual(ImportVoiceSplitCopy.laneFooter(parts: parts, engineVersion: "pitch-tracked-isolation-0.1.0"),
                       ImportVoiceSplitCopy.laneFooterForSplit)
    }

    /// The MIXED shape is not a split: one VOCALS lane is not a voice part.
    func testTheMixedShapeIsNotASplit() {
        let parts: [Part] = [.vocals, .instrumental]
        XCTAssertFalse(ImportVoiceSplitCopy.isSplit(parts: parts, engineVersion: "pitch-tracked-isolation-0.1.0"))
        XCTAssertNil(ImportVoiceSplitCopy.laneFooter(parts: parts, engineVersion: "pitch-tracked-isolation-0.1.0"))
    }

    /// The MOCK's bundle carries five voice parts — as a DEMO. It must never
    /// look like a split (D-12 in BOTH directions).
    func testTheMockBundleNeverLooksLikeASplit() {
        let parts: [Part] = [.t1, .t2, .baritenor, .baritone, .bass]
        XCTAssertFalse(ImportVoiceSplitCopy.isSplit(parts: parts, engineVersion: MockEngine.engineVersion))
        XCTAssertNil(ImportVoiceSplitCopy.laneFooter(parts: parts, engineVersion: MockEngine.engineVersion))
    }

    // MARK: - The picker's copy

    /// The picker says what the human gets; the per-voice sets say the split
    /// is a guess, and the mixed set says nothing is assigned.
    func testThePickerCopyMatchesTheVoiceSet() {
        XCTAssertEqual(ImportVoiceSplitCopy.pickerTitle, "Voice parts")
        for set in VoiceSetPreset.allCases {
            XCTAssertEqual(ImportVoiceSplitCopy.explanation(for: set), set.explanation)
        }
        XCTAssertTrue(ImportVoiceSplitCopy.explanation(for: .mixed).contains("one vocal track")
                      || ImportVoiceSplitCopy.explanation(for: .mixed).contains("One vocal track"))
        XCTAssertTrue(ImportVoiceSplitCopy.explanation(for: .barbershopQuartet).contains("best guess"))
    }
}
