import XCTest
@testable import EngineCore

// L-620 · The import's PER-VOICE SPLIT — `ImportOrchestrator`'s tests.
//
// THE HUMAN'S WORDS (2026-12-03): "… is not being seperated based on the
// voice e.g T1".
//
// WHAT IS UNDER TEST, end to end (fake conformers — the real ones are the
// Apple-side ALAC encoder, Demucs and the basic-pitch bridge):
//   · a per-voice import PUBLISHES one lane per voice of the chosen set —
//     each with `stems/<PART>.m4a` and `notes/<PART>.json` — and the single
//     VOCALS lane is gone; the bundle validates (V1–V18) with no contract
//     change;
//   · each published stem carries its own voice and attenuates the others;
//   · ONE inference per import: the posterior is read once and every voice's
//     track is WRITTEN from it — no per-part transcription is asked for;
//   · the mixed set behaves exactly as before (the same parts, the same
//     progress lines, the same fractions);
//   · a split that cannot run is the mixed shape plus the REASON — said,
//     never hidden — and a cancelled import is never a fallback;
//   · C-2.2 / C-8 hold on the new path too: no partial bundle, no scratch
//     left behind, progress monotonic inside the assembling band.
//
// SYNTHETIC quartet (`QuartetFixture`); nothing is device-verified (D-51 §5).

final class VoiceSplitOrchestratorTests: XCTestCase {

    // MARK: - The scene

    private struct Scene: Sendable {
        let work: URL
        let library: URL
        let source: URL
        let log: SplitCallLog
        let progress: SplitProgressLog
        let emitter: ImportProgressEmitter

        static func make(seconds: Double = QuartetFixture.seconds) throws -> Scene {
            let work = QuartetFixture.tempDir("orchestrator")
            let progress = SplitProgressLog()
            let emitter = ImportProgressEmitter()
            emitter.setHandler { progress.append($0) }
            let source = try QuartetFixture.sourceWav(work, seconds: seconds)
            return Scene(work: work,
                         library: work.appendingPathComponent("library", isDirectory: true),
                         source: source,
                         log: SplitCallLog(),
                         progress: progress,
                         emitter: emitter)
        }

        /// The separator's scratch directories still under the work dir.
        var separatorScratch: [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? [])
                .filter { $0.hasPrefix("sep-") }
        }
    }

    /// A posterior seam that answers with the quartet's posterior.
    private static func quartetPosterior(_ log: SplitCallLog,
                                         frameCount: Int = QuartetFixture.frameCount)
        -> ImportOrchestrator.PosteriorProduction {
        SplitTestSupport.posterior(log: log) { _ in QuartetFixture.posterior(frameCount: frameCount) }
    }

    /// A note-track seam that always answers with a marker track.
    private static func markerNotes(_ log: SplitCallLog) -> ImportOrchestrator.NoteTrackProduction {
        SplitTestSupport.noteTracks(log: log) { SplitTestSupport.markerTrack(for: $0) }
    }

    private static func run(_ scene: Scene,
                            voiceSet: VoiceSetPreset = .barbershopQuartet,
                            posterior: ImportOrchestrator.PosteriorProduction? = nil,
                            notes: ImportOrchestrator.NoteTrackProduction? = nil,
                            encoder: SplitMarkerEncoder = SplitMarkerEncoder(),
                            emitter: ImportProgressEmitter? = nil,
                            withInstrumental: Bool = true,
                            vocalStem: Data? = QuartetFixture.wavData(frames: QuartetFixture.mix()))
        async throws -> ImportOutcome {
        var encoder = encoder
        encoder.log = scene.log
        return try await ImportOrchestrator.run(
            source: scene.source,
            libraryRoot: scene.library,
            decoder: WavSourceDecoder(),
            separator: SplitTestSupport.separator(scratch: scene.work,
                                                  vocalStem: vocalStem,
                                                  withInstrumental: withInstrumental),
            encoder: encoder,
            emitter: emitter ?? scene.emitter,
            config: .init(title: "Quartet",
                          noteTrackProduction: notes,
                          voiceSet: voiceSet,
                          posteriorProduction: posterior))
    }

    // MARK: - The shape: one lane per voice

    func testAQuartetImportPublishesOneLanePerVoice_andNoVocalsLane() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        // The contract's display order (C-1 sortOrder); VOCALS is gone.
        XCTAssertEqual(outcome.manifest.parts.map(\.part),
                       [.t1, .t2, .baritone, .bass, .instrumental])
        XCTAssertTrue(outcome.manifest.hasInstrumental)

        for voice in QuartetFixture.voices {
            let info = outcome.manifest.parts.first { $0.part == voice.part }
            XCTAssertEqual(info?.stemFile, "stems/\(voice.part.rawValue).m4a")
            XCTAssertEqual(info?.channels, 1, "D-8: voice stems are MONO")
            XCTAssertEqual(info?.notesFile, "notes/\(voice.part.rawValue).json")
            XCTAssertGreaterThan(info?.noteConfidence ?? 0, 0, voice.part.rawValue)

            XCTAssertTrue(FileManager.default.fileExists(
                atPath: outcome.bundleURL.appendingPathComponent(info!.stemFile).path))
            let track = try SplitTestSupport.readNotes(outcome, voice.part)
            XCTAssertEqual(track.part, voice.part)
            XCTAssertEqual(track.contractVersion, NoteTrack.contractVersionV11)
            XCTAssertEqual(track.notes.map(\.midi), [voice.midi], voice.part.rawValue)
        }
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: outcome.bundleURL.appendingPathComponent("stems/VOCALS.m4a").path))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: outcome.bundleURL.appendingPathComponent("notes/VOCALS.json").path))

        // The INSTRUMENTAL lane is untouched (still stereo, no notes).
        let instrumental = outcome.manifest.parts.first { $0.part == .instrumental }
        XCTAssertEqual(instrumental?.channels, 2)
        XCTAssertNil(instrumental?.notesFile)

        // Every stem went through the ONE encode path, in sortOrder.
        XCTAssertEqual(scene.log.encodedParts, [.t1, .t2, .baritone, .bass, .instrumental])
    }

    func testAPublishedSplitBundleValidatesWithNoContractChange() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        let validation = BundleValidator.validate(bundleDirectory: outcome.bundleURL)
        XCTAssertTrue(validation.isValid, "violations: \(validation.violations)")
        XCTAssertEqual(outcome.manifest.contractVersion, SongManifest.currentContractVersion)
    }

    func testTheOutcomeReportsWhatTheSplitDid() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        let summary = try XCTUnwrap(outcome.voiceSplit.summary, "\(outcome.voiceSplit)")
        XCTAssertNil(outcome.voiceSplit.unavailableReason)
        XCTAssertEqual(summary.voiceSet, .barbershopQuartet)
        XCTAssertEqual(summary.parts, [.t1, .t2, .baritone, .bass])
        XCTAssertEqual(summary.noteCounts, [.t1: 1, .t2: 1, .baritone: 1, .bass: 1])
        XCTAssertEqual(summary.unisonNoteCounts, [.t1: 0, .t2: 0, .baritone: 0, .bass: 0])
        XCTAssertEqual(summary.isolationVersion, PitchTrackedIsolation.version)
        for part in QuartetFixture.parts {
            XCTAssertEqual(summary.meanConfidence[part] ?? 0,
                           outcome.manifest.parts.first { $0.part == part }?.noteConfidence ?? -1,
                           "the summary and the manifest agree on \(part.rawValue)")
        }
    }

    func testEachPublishedStemCarriesItsOwnVoice_andAttenuatesTheOthers() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        let mix = QuartetFixture.mix()
        for voice in QuartetFixture.voices {
            let lane = try SplitTestSupport.readStem(outcome, voice.part)
            XCTAssertEqual(lane.count, mix.count, voice.part.rawValue)

            let own = QuartetFixture.amplitude(of: voice.hz, in: lane)
            let ownInMix = QuartetFixture.amplitude(of: voice.hz, in: mix)
            print("L-620 measured (published stem, synthetic quartet, Docker/Linux) — \(voice.part.rawValue): own fundamental kept \(Int(100 * own / ownInMix))%")
            XCTAssertGreaterThanOrEqual(own / ownInMix, 0.9, voice.part.rawValue)
            for other in QuartetFixture.voices where other.part != voice.part {
                let otherHere = QuartetFixture.amplitude(of: other.hz, in: lane)
                let otherInMix = QuartetFixture.amplitude(of: other.hz, in: mix)
                print("L-620 measured (published stem, synthetic quartet, Docker/Linux) — \(voice.part.rawValue) carries \(Int(100 * otherHere / otherInMix))% of \(other.part.rawValue)'s fundamental")
                XCTAssertLessThanOrEqual(otherHere / otherInMix, 0.08,
                                         "\(voice.part.rawValue) must attenuate \(other.part.rawValue)")
            }
        }
    }

    func testAQuintetImportOnAFourVoiceSongPublishesFiveLanes_andFlagsTheDoubledVoice() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await Self.run(
            scene, voiceSet: .barbershopQuintet,
            posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.manifest.parts.map(\.part),
                       [.t1, .t2, .baritenor, .baritone, .bass, .instrumental])
        let summary = try XCTUnwrap(outcome.voiceSplit.summary)
        XCTAssertEqual(summary.noteCounts,
                       [.t1: 1, .t2: 1, .baritenor: 1, .baritone: 1, .bass: 1])

        // The voice set had one part more than the song has voices: the
        // assignment doubles the top voice into a unison (D-41 §3) rather
        // than inventing a fifth pitch or leaving an empty lane — and the
        // bundle SAYS it: both lanes' notes carry the unison flag, and the
        // summary counts it for the done screen.
        let doubled = summary.unisonNoteCounts.filter { $0.value > 0 }
        XCTAssertEqual(doubled.count, 2, "\(summary.unisonNoteCounts)")
        for part in doubled.keys {
            let track = try SplitTestSupport.readNotes(outcome, part)
            XCTAssertEqual(track.notes.count, 1)
            XCTAssertTrue(NoteTrackMetadata.isUnison(track.notes[0]), part.rawValue)
        }
        var doubledTracks: [Part: NoteTrack] = [:]
        for part in doubled.keys {
            doubledTracks[part] = try SplitTestSupport.readNotes(outcome, part)
        }
        let pair = try XCTUnwrap(SplitTestSupport.unisonPair(in: doubledTracks))
        XCTAssertEqual(pair.midi, QuartetFixture.midis.max())

        // Both published lanes carry the shared voice, halved — the audio
        // agrees with the notes.
        let mix = QuartetFixture.mix()
        let shared = QuartetFixture.voices.first { $0.midi == pair.midi }!
        for part in pair.parts {
            let lane = try SplitTestSupport.readStem(outcome, part)
            let kept = QuartetFixture.amplitude(of: shared.hz, in: lane)
                / QuartetFixture.amplitude(of: shared.hz, in: mix)
            print("L-620 measured (published stem, synthetic quintet, Docker/Linux) — \(part.rawValue), doubled lane: carries \(Int(100 * kept))% of the shared voice \(shared.part.rawValue)")
            XCTAssertEqual(kept, 0.5, accuracy: 0.1, part.rawValue)
        }

        let validation = BundleValidator.validate(bundleDirectory: outcome.bundleURL)
        XCTAssertTrue(validation.isValid, "violations: \(validation.violations)")
    }

    func testAnAcapellaQuartetIsSplitToo() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log),
            withInstrumental: false)

        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.t1, .t2, .baritone, .bass])
        XCTAssertFalse(outcome.manifest.hasInstrumental)
        XCTAssertEqual(outcome.voiceSplit.summary?.parts, [.t1, .t2, .baritone, .bass])
    }

    // MARK: - One inference per import

    func testTheSplitReadsThePosteriorOnce_andNeverAsksForAPerPartTranscription() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        _ = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        XCTAssertEqual(scene.log.posteriorStemCount, 1)
        XCTAssertEqual(scene.log.posteriorStems.first?.lastPathComponent, "vocals.wav",
                       "the posterior is read over the SEPARATOR's staged vocal stem")
        XCTAssertTrue(scene.log.noteAsks.isEmpty,
                      "the per-voice tracks are assigned from the posterior — \(scene.log.noteAsks)")
    }

    func testAPerVoiceImportWithoutANoteTrackSeamStillWritesTheVoicesNotes() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log))

        XCTAssertEqual(outcome.manifest.parts.filter { $0.notesFile != nil }.count, 4)
        XCTAssertEqual(outcome.voiceSplit.summary?.noteCounts[.bass], 1)
    }

    // MARK: - Progress (C-8)

    func testTheSplitReportsItsProgressInsideTheAssemblingBand() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        _ = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        let reading = scene.progress.lines(startingWith: "reading the voices")
        XCTAssertEqual(reading.map(\.detail), ["reading the voices in the vocal track"])
        XCTAssertEqual(reading.first?.fraction ?? 0, 0.90, accuracy: 1e-9)

        let splitting = scene.progress.lines(startingWith: "splitting the vocal track")
        XCTAssertGreaterThanOrEqual(splitting.count, 2, "\(splitting)")
        for line in splitting {
            XCTAssertEqual(line.detail, "splitting the vocal track into 4 voices")
            XCTAssertEqual(line.stage, .assembling)
            XCTAssertGreaterThanOrEqual(line.fraction, 0.90)
            XCTAssertLessThan(line.fraction, 0.93)
        }

        // The per-voice note lines are WRITTEN (the honest verb) and sit
        // above the split's slice.
        let writing = scene.progress.lines(startingWith: "writing the notes for")
        XCTAssertEqual(writing.map(\.detail),
                       ["writing the notes for T1", "writing the notes for T2",
                        "writing the notes for BARITONE", "writing the notes for BASS"])
        let expected = [0.93, 0.9375, 0.945, 0.9525]
        for (line, fraction) in zip(writing, expected) {
            XCTAssertEqual(line.fraction, fraction, accuracy: 1e-9, line.detail ?? "")
        }
        XCTAssertTrue(scene.progress.lines(startingWith: "reading the notes for").isEmpty)

        // C-8: monotonic across the whole import, 1.0 only at completion.
        let entries = scene.progress.all
        for (a, b) in zip(entries, entries.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b.fraction, a.fraction, "\(a) → \(b)")
        }
        XCTAssertEqual(entries.last?.fraction, 1.0)
        XCTAssertEqual(entries.last?.detail, "bundle published")
        for entry in entries where entry.stage == .assembling {
            XCTAssertGreaterThanOrEqual(entry.fraction, 0.90)
        }
    }

    // MARK: - The mixed set is unchanged

    func testTheMixedSetBehavesExactlyAsBefore() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, voiceSet: .mixed,
            posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.voiceSplit, .notRequested)
        XCTAssertEqual(scene.log.posteriorStemCount, 0, "the mixed set never reads a posterior")
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])
        XCTAssertEqual(scene.log.encodedParts, [.instrumental, .vocals])
        XCTAssertEqual(scene.log.noteAsks.map(\.part), [.vocals])

        let reading = scene.progress.lines(startingWith: "reading the notes for")
        XCTAssertEqual(reading.map(\.detail), ["reading the notes for VOCALS"])
        XCTAssertEqual(reading.first?.fraction ?? 0, 0.90, accuracy: 1e-9)
        XCTAssertTrue(scene.progress.lines(startingWith: "writing the notes for").isEmpty)
        XCTAssertTrue(scene.progress.lines(startingWith: "reading the voices").isEmpty)
        XCTAssertTrue(scene.progress.lines(startingWith: "splitting").isEmpty)
    }

    func testTheMixedNoteBandIsTheSameNumbersAsBefore() {
        // The mixed shape's band: 0.90 + 0.06 · i/n, untouched.
        XCTAssertEqual(ImportOrchestrator.noteTrackFraction(index: 0, count: 3, perVoice: false), 0.90, accuracy: 1e-12)
        XCTAssertEqual(ImportOrchestrator.noteTrackFraction(index: 1, count: 3, perVoice: false), 0.92, accuracy: 1e-12)
        XCTAssertEqual(ImportOrchestrator.noteTrackFraction(index: 2, count: 3, perVoice: false), 0.94, accuracy: 1e-12)
        // A per-voice set's lines sit in [0.93, 0.96).
        XCTAssertEqual(ImportOrchestrator.noteTrackFraction(index: 0, count: 5, perVoice: true), 0.93, accuracy: 1e-12)
        XCTAssertLessThan(ImportOrchestrator.noteTrackFraction(index: 4, count: 5, perVoice: true), 0.96)
        XCTAssertGreaterThanOrEqual(ImportOrchestrator.noteTrackFraction(index: 4, count: 5, perVoice: true), 0.95)
    }

    // MARK: - The fallbacks: the mixed shape plus the reason

    func testAPerVoiceSetWithoutAPosteriorSeamFallsBackToTheMixedShape() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(scene, notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.voiceSplit, .unavailable(.noPosterior))
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])
        XCTAssertEqual(scene.log.posteriorStemCount, 0)
        // The mixed note track is still produced — the user still gets notes.
        XCTAssertEqual(scene.log.noteAsks.map(\.part), [.vocals])
        XCTAssertTrue(scene.progress.lines(startingWith: "reading the voices").isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outcome.bundleURL.path),
                      "the fallback is a PUBLISHED mixed import")
    }

    func testAModelWithNoPosteriorFallsBack_andSaysSo() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: SplitTestSupport.posterior(log: scene.log) { _ in nil },
            notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.voiceSplit, .unavailable(.noPosterior))
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])
        XCTAssertEqual(scene.log.posteriorStemCount, 1)
        XCTAssertEqual(scene.progress.lines(startingWith: "reading the voices").count, 1)
        XCTAssertTrue(scene.progress.lines(startingWith: "splitting").isEmpty,
                      "there is no posterior to split by")
        let validation = BundleValidator.validate(bundleDirectory: outcome.bundleURL)
        XCTAssertTrue(validation.isValid, "violations: \(validation.violations)")
    }

    func testAPosteriorWithNoNotesFallsBack_andSaysSo() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: SplitTestSupport.posterior(log: scene.log) { _ in QuartetFixture.silentPosterior() },
            notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.voiceSplit, .unavailable(.noNotesFound))
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])
        XCTAssertEqual(scene.log.noteAsks.map(\.part), [.vocals])
    }

    func testAMalformedPosteriorFallsBack_withWhatIsWrongWithIt() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: SplitTestSupport.posterior(log: scene.log) { _ in
                VoicePosterior(salience: [], frameCount: 0)
            },
            notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.voiceSplit, .unavailable(.posteriorFailed("the model returned no frames")))
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])
    }

    func testAFailingPosteriorSeamFallsBackWithItsOwnMessage() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: SplitTestSupport.posterior(log: scene.log) { _ in
                throw EngineError.modelMissing("the note-reading model is not on this device")
            },
            notes: Self.markerNotes(scene.log))

        XCTAssertEqual(outcome.voiceSplit,
                       .unavailable(.posteriorFailed("the note-reading model is not on this device")))
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])
    }

    func testAFailingPosteriorSeamDoesNotRescueAnImportWhoseNotesFailAnyway() async throws {
        // The REAL shape of a corrupt model: both seams use it. The fallback
        // must not turn an import that cannot produce notes into a finished
        // mixed import with none — the note seam's failure still fails the
        // import, exactly as before L-620.
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        struct Boom: Error {}
        do {
            _ = try await VoiceSplitOrchestratorTests.run(
                scene,
                posterior: SplitTestSupport.posterior(log: scene.log) { _ in throw Boom() },
                notes: SplitTestSupport.noteTracks(log: scene.log) { _ in throw Boom() })
            XCTFail("an import whose notes fail must fail")
        } catch {
            XCTAssertTrue(error is Boom, "got \(error)")
        }
        XCTAssertTrue(SplitTestSupport.libraryIsEmpty(scene.library))
    }

    func testAFailingSplitFallsBackWithItsOwnMessage_andLeavesNoScratch() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let scratchBefore = QuartetFixture.importScratchDirs()
        // A posterior comes back, but the staged vocal stem cannot be read.
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log),
            vocalStem: Data("not a wave file".utf8))

        guard case .unavailable(.splitFailed(let message)) = outcome.voiceSplit else {
            return XCTFail("expected splitFailed, got \(outcome.voiceSplit)")
        }
        XCTAssertTrue(message.contains("RIFF"), "the reader's own message is carried: \(message)")
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental, .vocals])

        XCTAssertEqual(QuartetFixture.importScratchDirs().subtracting(scratchBefore), [],
                       "the import's scratch directory must be gone")
        XCTAssertTrue(scene.separatorScratch.isEmpty, "\(scene.separatorScratch)")
    }

    func testASeparatorWithNoVocalStemFallsBack_beforeAnyProgressLine() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let outcome = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), vocalStem: nil)

        XCTAssertEqual(outcome.voiceSplit, .unavailable(.noVocalStem))
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.instrumental])
        XCTAssertEqual(scene.log.posteriorStemCount, 0)
        XCTAssertTrue(scene.progress.lines(startingWith: "reading the voices").isEmpty)
    }

    // MARK: - A cancellation is never a fallback (C-2.2 / C-8)

    func testACancellationDuringThePosteriorThrows_andPublishesNothing() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let scratchBefore = QuartetFixture.importScratchDirs()

        do {
            _ = try await VoiceSplitOrchestratorTests.run(
                scene,
                posterior: SplitTestSupport.posterior(log: scene.log) { _ in
                    withUnsafeCurrentTask { $0?.cancel() }
                    return QuartetFixture.posterior()
                },
                notes: Self.markerNotes(scene.log))
            XCTFail("a cancelled import must throw")
        } catch {
            XCTAssertTrue(error is CancellationError, "got \(error)")
        }
        // Not a fallback: no bundle at all, and no scratch left behind.
        XCTAssertTrue(SplitTestSupport.libraryIsEmpty(scene.library))
        XCTAssertEqual(QuartetFixture.importScratchDirs().subtracting(scratchBefore), [])
        XCTAssertTrue(scene.separatorScratch.isEmpty, "\(scene.separatorScratch)")
    }

    func testACancellationDisguisedAsAnErrorIsStillACancellation() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }

        do {
            _ = try await VoiceSplitOrchestratorTests.run(
                scene,
                posterior: SplitTestSupport.posterior(log: scene.log) { _ in
                    withUnsafeCurrentTask { $0?.cancel() }
                    throw EngineError.importFailed("the model stopped")
                },
                notes: Self.markerNotes(scene.log))
            XCTFail("a cancelled import must throw")
        } catch {
            XCTAssertTrue(error is CancellationError, "got \(error)")
        }
        XCTAssertTrue(SplitTestSupport.libraryIsEmpty(scene.library))
    }

    func testACancellationDuringTheSplitStopsTheImport() async throws {
        let scene = try Scene.make(seconds: 3)
        defer { try? FileManager.default.removeItem(at: scene.work) }

        // Cancel the import the moment the split reports its first line; the
        // 3 s stem has more than 64 isolation frames, so the cancellation
        // lands on the split's own checkpoint.
        let box = SplitTaskBox()
        let emitter = ImportProgressEmitter()
        emitter.setHandler { progress in
            if progress.detail?.hasPrefix("splitting the vocal track") == true { box.cancel() }
        }
        let posterior = Self.quartetPosterior(scene.log, frameCount: QuartetFixture.frameCount(for: 3))
        let notes = Self.markerNotes(scene.log)
        let task = Task {
            try await VoiceSplitOrchestratorTests.run(
                scene, posterior: posterior, notes: notes, emitter: emitter,
                vocalStem: QuartetFixture.wavData(frames: QuartetFixture.mix(seconds: 3)))
        }
        box.set(task)

        do {
            _ = try await task.value
            XCTFail("a cancelled import must throw")
        } catch {
            XCTAssertTrue(error is CancellationError, "got \(error)")
        }
        XCTAssertTrue(SplitTestSupport.libraryIsEmpty(scene.library),
                      "no bundle, no staging dir")
    }

    // MARK: - C-2.2 / C-8: no partial bundle, no residue

    func testASuccessfulSplitLeavesNoScratchBehind() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let scratchBefore = QuartetFixture.importScratchDirs()

        _ = try await VoiceSplitOrchestratorTests.run(
            scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log))

        XCTAssertEqual(QuartetFixture.importScratchDirs().subtracting(scratchBefore), [],
                       "the staged voice stems go away with the import")
        XCTAssertTrue(scene.separatorScratch.isEmpty, "\(scene.separatorScratch)")
    }

    func testAFailedEncodeAfterASuccessfulSplitLeavesNoBundleAndNoScratch() async throws {
        let scene = try Scene.make()
        defer { try? FileManager.default.removeItem(at: scene.work) }
        let scratchBefore = QuartetFixture.importScratchDirs()

        do {
            _ = try await VoiceSplitOrchestratorTests.run(
                scene, posterior: Self.quartetPosterior(scene.log), notes: Self.markerNotes(scene.log),
                encoder: SplitMarkerEncoder(failFor: .t1))
            XCTFail("a failed encode must fail the import")
        } catch is SplitMarkerEncoder.EncodeBoom {
            // the real failure, unchanged
        }
        XCTAssertTrue(SplitTestSupport.libraryIsEmpty(scene.library))
        XCTAssertEqual(QuartetFixture.importScratchDirs().subtracting(scratchBefore), [])
        XCTAssertTrue(scene.separatorScratch.isEmpty, "\(scene.separatorScratch)")
    }

    // MARK: - The options

    func testTheOrchestratorConfigDefaultsToTheMixedSet() {
        let config = ImportOrchestrator.Config()
        XCTAssertEqual(config.voiceSet, .mixed)
        XCTAssertNil(config.posteriorProduction)
        XCTAssertEqual(ImportOptions().voiceSet, .mixed)
        XCTAssertEqual(ImportOptions.default.voiceSet, .mixed)
    }
}
