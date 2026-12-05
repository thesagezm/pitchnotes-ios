import XCTest
@testable import EngineCore

// L-620 · `VoiceTrackAssembly`'s tests — the PURE bridge between one
// posterior and a voice set's note tracks.
//
// The rules under test (the ones the orchestrator's split leans on):
//   · every part the voice set asks for gets a track — an EMPTY one when the
//     voice never sang (the absence is data, never a dropped lane);
//   · the voices go to the parts in PITCH order, lowest voice to the lowest
//     part;
//   · the tracks are contract-valid (the orchestrator publishes them as
//     `notes/<PART>.json`, where the validator reads them back).
//
// SYNTHETIC posteriors only (the `QuartetFixture`): nothing here is a
// statement about a real recording.

final class VoiceTrackAssemblyTests: XCTestCase {

    private func tracks(posterior: VoicePosterior, voiceSet: VoiceSetPreset,
                        duration: Double = QuartetFixture.seconds) -> [Part: NoteTrack] {
        VoiceTrackAssembly.tracks(salience: posterior.salience,
                                  frameCount: posterior.frameCount,
                                  parts: voiceSet.parts,
                                  duration: duration)
    }

    // MARK: - One posterior, one track per voice

    func testTheQuartetPosteriorBecomesFourTracks_oneNoteEach_atItsOwnPitch() {
        let out = tracks(posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet)

        XCTAssertEqual(Set(out.keys), Set(QuartetFixture.parts))
        for voice in QuartetFixture.voices {
            let track = out[voice.part]
            XCTAssertNotNil(track, "\(voice.part) must get a track")
            XCTAssertEqual(track?.part, voice.part)
            XCTAssertEqual(track?.notes.count, 1, "\(voice.part): one steady pitch, one note")
            XCTAssertEqual(track?.notes.first?.midi, voice.midi, voice.part.rawValue)
        }
    }

    func testAQuintetOnAFourVoicePosteriorDoublesTheTopVoice_asAFlaggedUnison() {
        // The engine's documented rule (P-303, D-41 §3): "a unison fills a
        // gap" — a part with no pitch of its own shares the pitch below it
        // instead of staying silent. So choosing MORE parts than the song has
        // voices does not yield an empty lane; it yields a DOUBLED one, and
        // the flag is what makes that visible.
        let out = tracks(posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuintet)

        XCTAssertEqual(Set(out.keys), Set(VoiceSetPreset.barbershopQuintet.parts))
        let allNotes = out.values.flatMap { $0.notes }
        XCTAssertEqual(allNotes.count, 5, "every part carries a note")
        // … but only the four pitches that SOUND are in them — nothing is
        // invented for the fifth part.
        XCTAssertEqual(Set(allNotes.map(\.midi)), Set(QuartetFixture.midis))
        XCTAssertEqual(out.values.map { $0.notes.count }.sorted(), [1, 1, 1, 1, 1])

        // Exactly one pitch is doubled, by two adjacent parts, and BOTH of
        // its notes say so (D-41 §3: every note of a unison carries the flag).
        let flagged = out.filter { $0.value.notes.contains(where: NoteTrackMetadata.isUnison) }
        XCTAssertEqual(flagged.count, 2, "\(out.mapValues { $0.notes.map(\.midi) })")
        let sharedMidi = flagged.values.first!.notes.first!.midi
        let sharers = VoiceAssignmentEngine.orderedParts(Array(out.filter { _, track in
            track.notes.contains { $0.midi == sharedMidi }
        }.keys))
        XCTAssertEqual(Set(sharers), Set(flagged.keys), "the two parts on the shared pitch")
        // The doubled pitch is the TOP voice (the part above it had no pitch
        // of its own), and the unison notes are the less confident ones.
        XCTAssertEqual(sharedMidi, QuartetFixture.midis.max())
        let ownConfidence = out.values.flatMap { $0.notes }
            .filter { !NoteTrackMetadata.isUnison($0) }
            .map(\.confidence)
        print("L-620 observed — quintet on a quartet: \(sharers.map(\.rawValue)) both carry midi \(sharedMidi); confidence — unison \(flagged.values.map { $0.notes.first!.confidence }), own \(ownConfidence)")
        for track in flagged.values {
            XCTAssertLessThan(track.notes.first!.confidence, ownConfidence.min() ?? 0,
                              "a unison note is the low-confidence one (D-41 §3)")
        }
    }

    func testAQuintetWithFiveVoicesGivesEveryPartANote() {
        // Bass A2, baritone C3, baritenor E3, second tenor G3, first tenor B3.
        let pitches = [45, 48, 52, 55, 59]
        var salience = [Double](repeating: 0, count: QuartetFixture.frameCount * PitchSalienceTable.binCount)
        for frame in 0..<QuartetFixture.frameCount {
            for midi in pitches { salience[frame * PitchSalienceTable.binCount + (midi - PitchSalienceTable.lowestMidi)] = 0.9 }
        }
        let posterior = VoicePosterior(salience: salience, frameCount: QuartetFixture.frameCount)

        let out = tracks(posterior: posterior, voiceSet: .barbershopQuintet)

        XCTAssertEqual(out.count, 5)
        for part in VoiceSetPreset.barbershopQuintet.parts {
            XCTAssertEqual(out[part]?.notes.count, 1, part.rawValue)
        }
        let ordered = VoiceAssignmentEngine.orderedParts(Array(out.keys))
        XCTAssertEqual(ordered.map { out[$0]!.notes.first!.midi }, pitches)
    }

    // MARK: - Nothing in, nothing invented

    func testAnEmptyPosteriorGivesNoTracks() {
        XCTAssertTrue(tracks(posterior: VoicePosterior(salience: [], frameCount: 0),
                             voiceSet: .barbershopQuartet).isEmpty)
    }

    func testASilentPosteriorGivesAnEmptyTrackForEveryPart() {
        let out = tracks(posterior: QuartetFixture.silentPosterior(), voiceSet: .barbershopQuartet)

        XCTAssertEqual(Set(out.keys), Set(QuartetFixture.parts))
        for (part, track) in out { XCTAssertTrue(track.notes.isEmpty, part.rawValue) }
    }

    // MARK: - The tracks are the contract's

    func testEveryTrackIsValidatesUnderTheContract_andCarriesThePhraseGrid() {
        let out = tracks(posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet,
                         duration: 10.0)

        for (part, track) in out {
            let validation = BundleValidator.validate(noteTrack: track)
            XCTAssertTrue(validation.isValid, "\(part.rawValue): \(validation.violations)")
            XCTAssertEqual(track.contractVersion, NoteTrack.contractVersionV11, part.rawValue)
            // 10 s on the fixed 4.0 s grid: 0–4, 4–8, 8–10.
            XCTAssertEqual(track.partPresence?.map(\.phraseIndex), [0, 1, 2], part.rawValue)
            XCTAssertEqual(track.partPresence?.map(\.end_s), [4.0, 8.0, 10.0], part.rawValue)
        }
    }

    func testAMeanConfidenceOfAnEmptyTrackIsZero_notNaN() {
        // A track with no notes has nothing to average: 0 — the documented
        // "no notes" value, never NaN (which would fail V9 on the way out).
        let out = tracks(posterior: QuartetFixture.silentPosterior(), voiceSet: .barbershopQuartet)
        for (part, track) in out {
            XCTAssertEqual(VoiceTrackAssembly.meanConfidence(of: track), 0, part.rawValue)
        }
        // And a singing track's mean is its notes' own mean.
        let singing = tracks(posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet)
        let bass = singing[.bass]!
        XCTAssertEqual(VoiceTrackAssembly.meanConfidence(of: bass), bass.notes.map(\.confidence).reduce(0, +) / Double(bass.notes.count))
    }

    // MARK: - The voice set is a choice with a name

    func testTheVoiceSetsSayWhatTheyAre() {
        XCTAssertEqual(VoiceSetPreset.mixed.parts, [.vocals])
        XCTAssertEqual(VoiceSetPreset.barbershopQuartet.parts, [.t1, .t2, .baritone, .bass])
        XCTAssertEqual(VoiceSetPreset.barbershopQuintet.parts, [.t1, .t2, .baritenor, .baritone, .bass])
        XCTAssertFalse(VoiceSetPreset.mixed.isPerVoice)
        XCTAssertTrue(VoiceSetPreset.barbershopQuartet.isPerVoice)
        XCTAssertTrue(VoiceSetPreset.barbershopQuintet.isPerVoice)
    }

    func testTheVoiceSetNamesTravelThroughCodable() {
        // `ImportSettings` persists the raw value — it must stay stable.
        XCTAssertEqual(VoiceSetPreset.allCases.map(\.rawValue),
                       ["mixed", "barbershopQuartet", "barbershopQuintet"])
        for set in VoiceSetPreset.allCases {
            let data = try! JSONEncoder().encode(set)
            XCTAssertEqual(try! JSONDecoder().decode(VoiceSetPreset.self, from: data), set)
        }
        // A name that is not known does not decode into a guess.
        XCTAssertThrowsError(try JSONDecoder().decode(VoiceSetPreset.self,
                                                      from: Data("\"satb\"".utf8)))
    }

    func testThePickerCopyNeverCallsAVoiceIsolatedOrClean() {
        // D-63 §4: a per-voice stem is a best-effort separation with audible
        // bleed — never an "isolated voice", never a clean one.
        for set in VoiceSetPreset.allCases {
            let copy = set.displayName + " " + set.explanation
            XCTAssertFalse(copy.lowercased().contains("isolat"), set.rawValue)
            XCTAssertFalse(copy.lowercased().contains("clean"), set.rawValue)
        }
        // A per-voice set says it is a best guess (D-63 §5).
        XCTAssertTrue(VoiceSetPreset.barbershopQuartet.explanation.lowercased().contains("best guess"))
        // The mixed set says nothing is assigned to a voice.
        XCTAssertTrue(VoiceSetPreset.mixed.explanation.contains("T1"))
    }
}
