import XCTest
@testable import EngineCore

// L-620 · `VoiceSplitAssembly`'s tests — one posterior in, a voice set's worth
// of staged stems + note tracks out.
//
// WHAT IS UNDER TEST:
//   · every voice of the set gets a stem (mono, song-aligned, at the vocal
//     stem's rate) and the track the stem was masked by — the SAME track the
//     bundle will carry;
//   · each stem carries its own voice and attenuates the others (the
//     handoff's test, on the quartet: a best-effort separation — the numbers
//     are printed, and they are SYNTHETIC);
//   · nothing is invented: a posterior with no note gives nil (the caller
//     falls back), a malformed one is refused, a cancellation stops the run
//     before a single file is written.
//
// NOT device-verified (D-51 §5); nothing here measures a real recording.

final class VoiceSplitAssemblyTests: XCTestCase {

    private func stagedVocalStem(_ dir: URL, seconds: Double = QuartetFixture.seconds) throws -> URL {
        let url = dir.appendingPathComponent("vocals.wav")
        try QuartetFixture.wavData(frames: QuartetFixture.mix(seconds: seconds)).write(to: url)
        return url
    }

    private func scratch(_ dir: URL) -> URL {
        dir.appendingPathComponent(VoiceSplitAssembly.scratchName, isDirectory: true)
    }

    // MARK: - The happy path

    func testARunGivesEveryVoiceItsOwnStem_andTheStemCarriesThatVoice() async throws {
        let dir = QuartetFixture.tempDir("assembly")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)

        let result = try await VoiceSplitAssembly.run(
            posterior: QuartetFixture.posterior(),
            voiceSet: .barbershopQuartet,
            vocalsStem: stem,
            duration: QuartetFixture.seconds,
            workDir: dir,
            checkpoint: { _, _ in })
        let output = try XCTUnwrap(result, "no voice has a note — the run returned nil")

        XCTAssertEqual(Set(output.stems.keys), Set(QuartetFixture.parts))
        let mix = QuartetFixture.mix()
        for voice in QuartetFixture.voices {
            let url = try XCTUnwrap(output.stems[voice.part], voice.part.rawValue)
            XCTAssertEqual(url.lastPathComponent, "\(voice.part.rawValue).wav")
            XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent,
                           VoiceSplitAssembly.scratchName)

            let lane = try PCMWaveReader.read(url: url)
            XCTAssertEqual(lane.sampleRate, QuartetFixture.rate, voice.part.rawValue)
            XCTAssertEqual(lane.channels, 1, voice.part.rawValue)
            XCTAssertEqual(lane.samples.count, mix.count, "song-aligned: as long as the vocal stem")

            // THE HANDOFF'S TEST: each stem carries its own fundamental …
            let own = QuartetFixture.amplitude(of: voice.hz, in: lane.samples)
            let ownInMix = QuartetFixture.amplitude(of: voice.hz, in: mix)
            print("L-620 measured (synthetic quartet, Docker/Linux) — \(voice.part.rawValue): own fundamental kept \(Int(100 * own / ownInMix))%")
            XCTAssertGreaterThanOrEqual(own / ownInMix, 0.9, voice.part.rawValue)
            // … and attenuates every other voice's.
            for other in QuartetFixture.voices where other.part != voice.part {
                let otherHere = QuartetFixture.amplitude(of: other.hz, in: lane.samples)
                let otherInMix = QuartetFixture.amplitude(of: other.hz, in: mix)
                print("L-620 measured (synthetic quartet, Docker/Linux) — \(voice.part.rawValue) carries \(Int(100 * otherHere / otherInMix))% of \(other.part.rawValue)'s fundamental")
                XCTAssertLessThanOrEqual(otherHere / otherInMix, 0.08,
                                         "\(voice.part.rawValue) must attenuate \(other.part.rawValue)")
            }
        }
    }

    func testTheTracksAreTheVoicesOwn_andTheSummaryStatesTheFacts() async throws {
        let dir = QuartetFixture.tempDir("summary")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)

        let result = try await VoiceSplitAssembly.run(
            posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet,
            vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
            checkpoint: { _, _ in })
        let output = try XCTUnwrap(result, "no voice has a note — the run returned nil")

        XCTAssertEqual(Set(output.tracks.keys), Set(QuartetFixture.parts))
        for voice in QuartetFixture.voices {
            let track = try XCTUnwrap(output.tracks[voice.part])
            XCTAssertEqual(track.part, voice.part)
            XCTAssertEqual(track.notes.map(\.midi), [voice.midi], voice.part.rawValue)
        }

        let summary = output.summary
        XCTAssertEqual(summary.voiceSet, .barbershopQuartet)
        XCTAssertEqual(summary.parts, [.t1, .t2, .baritone, .bass])
        XCTAssertEqual(summary.noteCounts, [.t1: 1, .t2: 1, .baritone: 1, .bass: 1])
        XCTAssertEqual(summary.unisonNoteCounts, [.t1: 0, .t2: 0, .baritone: 0, .bass: 0],
                       "four voices, four parts: nothing is doubled")
        for part in QuartetFixture.parts {
            XCTAssertGreaterThan(summary.meanConfidence[part] ?? 0, 0, part.rawValue)
            XCTAssertLessThanOrEqual(summary.meanConfidence[part] ?? 1, 1, part.rawValue)
        }
        XCTAssertEqual(summary.isolationVersion, PitchTrackedIsolation.version)
    }

    func testAQuintetRunOnAFourVoiceSongDoublesTheTopVoice_andSaysSo() async throws {
        let dir = QuartetFixture.tempDir("quintet")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)

        let result = try await VoiceSplitAssembly.run(
            posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuintet,
            vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
            checkpoint: { _, _ in })
        let output = try XCTUnwrap(result, "four voices sound — the run must not fall back")

        // Every part of the set is staged, and the summary states the shape:
        // five lanes, one of them a DOUBLED voice (P-303's "a unison fills a
        // gap", D-41 §3) — said in numbers, not left for the ear.
        XCTAssertEqual(Set(output.stems.keys), Set(VoiceSetPreset.barbershopQuintet.parts))
        XCTAssertEqual(output.summary.noteCounts,
                       [.t1: 1, .t2: 1, .baritenor: 1, .baritone: 1, .bass: 1])
        let pair = try XCTUnwrap(SplitTestSupport.unisonPair(in: output.tracks),
                                 "\(output.tracks.mapValues { $0.notes.map(\.midi) })")
        XCTAssertEqual(pair.midi, QuartetFixture.midis.max())
        for part in VoiceSetPreset.barbershopQuintet.parts {
            XCTAssertEqual(output.summary.unisonNoteCounts[part],
                           pair.parts.contains(part) ? 1 : 0, part.rawValue)
        }

        // The audio follows the notes: the shared voice is SPLIT between its
        // two lanes (halved into each), and those lanes still attenuate every
        // voice that is not theirs.
        let mix = QuartetFixture.mix()
        let shared = QuartetFixture.voices.first { $0.midi == pair.midi }!
        for part in pair.parts {
            let lane = try PCMWaveReader.read(url: output.stems[part]!).samples
            let kept = QuartetFixture.amplitude(of: shared.hz, in: lane)
                / QuartetFixture.amplitude(of: shared.hz, in: mix)
            print("L-620 measured (synthetic quintet, Docker/Linux) — \(part.rawValue), doubled lane: carries \(Int(100 * kept))% of the shared voice \(shared.part.rawValue)")
            XCTAssertEqual(kept, 0.5, accuracy: 0.1, part.rawValue)
            for voice in QuartetFixture.voices where voice.midi != pair.midi {
                let other = QuartetFixture.amplitude(of: voice.hz, in: lane)
                    / QuartetFixture.amplitude(of: voice.hz, in: mix)
                XCTAssertLessThanOrEqual(other, 0.08,
                                         "\(part.rawValue) must attenuate \(voice.part.rawValue)")
            }
        }
        // A voice with a part of its own is kept whole.
        let bass = try PCMWaveReader.read(url: output.stems[.bass]!).samples
        XCTAssertGreaterThanOrEqual(
            QuartetFixture.amplitude(of: QuartetFixture.hz(of: .bass), in: bass)
                / QuartetFixture.amplitude(of: QuartetFixture.hz(of: .bass), in: mix), 0.9)
    }

    // MARK: - The checkpoint

    func testTheCheckpointIsAskedAtFrameZero_andSeesTheFrameCount() async throws {
        let dir = QuartetFixture.tempDir("checkpoint")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)
        let frames = SplitCallLog()

        _ = try await VoiceSplitAssembly.run(
            posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet,
            vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
            checkpoint: { frame, count in frames.recordProgress(frame: frame, count: count) })

        let seen = frames.progressFrames
        XCTAssertEqual(seen.first?.frame, 0)
        XCTAssertGreaterThan(seen.first?.count ?? 0, 0)
        // Every call reports the same frame count, and the frames ascend.
        XCTAssertEqual(Set(seen.map(\.count)).count, 1)
        XCTAssertEqual(seen.map(\.frame), seen.map(\.frame).sorted())
    }

    func testACancellingCheckpointEndsTheRunBeforeAFileIsWritten() async throws {
        let dir = QuartetFixture.tempDir("cancel")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)

        do {
            _ = try await VoiceSplitAssembly.run(
                posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet,
                vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
                checkpoint: { _, _ in throw CancellationError() })
            XCTFail("a cancelling checkpoint must end the run")
        } catch {
            XCTAssertTrue(error is CancellationError, "got \(error)")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch(dir).path),
                       "nothing may be staged for a cancelled run")
    }

    // MARK: - Nothing in, nothing invented

    func testARunWithNoNoteInAnyVoiceReturnsNil_andStagesNothing() async throws {
        let dir = QuartetFixture.tempDir("silent")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)

        let output = try await VoiceSplitAssembly.run(
            posterior: QuartetFixture.silentPosterior(), voiceSet: .barbershopQuartet,
            vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
            checkpoint: { _, _ in })

        XCTAssertNil(output)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch(dir).path))
    }

    func testAMalformedPosteriorIsRefused() async throws {
        let dir = QuartetFixture.tempDir("malformed")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = try stagedVocalStem(dir)

        // No frames at all.
        do {
            _ = try await VoiceSplitAssembly.run(
                posterior: VoicePosterior(salience: [], frameCount: 0), voiceSet: .barbershopQuartet,
                vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
                checkpoint: { _, _ in })
            XCTFail("a posterior with no frames must be refused")
        } catch let error as VoiceSplitAssembly.AssemblyError {
            XCTAssertEqual(error, .malformedPosterior(frameCount: 0, valueCount: 0))
        }
        // Frames whose bins are missing — reading it would be a song that
        // falls silent mid-phrase.
        let short = VoicePosterior(salience: [Double](repeating: 0.9, count: PitchSalienceTable.binCount),
                                   frameCount: QuartetFixture.frameCount)
        do {
            _ = try await VoiceSplitAssembly.run(
                posterior: short, voiceSet: .barbershopQuartet,
                vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
                checkpoint: { _, _ in })
            XCTFail("a truncated posterior must be refused")
        } catch let error as VoiceSplitAssembly.AssemblyError {
            XCTAssertEqual(error, .malformedPosterior(frameCount: QuartetFixture.frameCount,
                                                       valueCount: PitchSalienceTable.binCount))
        }
    }

    func testAnUnreadableVocalStemIsTheReadersOwnError() async throws {
        let dir = QuartetFixture.tempDir("unreadable")
        defer { try? FileManager.default.removeItem(at: dir) }
        let stem = dir.appendingPathComponent("vocals.wav")
        try Data("not a wave file".utf8).write(to: stem)

        do {
            _ = try await VoiceSplitAssembly.run(
                posterior: QuartetFixture.posterior(), voiceSet: .barbershopQuartet,
                vocalsStem: stem, duration: QuartetFixture.seconds, workDir: dir,
                checkpoint: { _, _ in })
            XCTFail("an unreadable stem must throw")
        } catch let error as PCMWaveReader.WaveError {
            guard case .notRIFF = error else { return XCTFail("expected notRIFF, got \(error)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch(dir).path))
    }

    // MARK: - The posterior's validity

    func testAPosteriorIsValidOnlyWhenItCanBeRead() {
        XCTAssertTrue(QuartetFixture.posterior().isValid)
        // More values than frames × bins: still readable (the extra rows are
        // ignored, as PitchSalienceTable ignores them).
        XCTAssertTrue(VoicePosterior(salience: [Double](repeating: 0, count: 89), frameCount: 1).isValid)
        XCTAssertFalse(VoicePosterior(salience: [], frameCount: 0).isValid)
        XCTAssertFalse(VoicePosterior(salience: [Double](repeating: 0, count: 87), frameCount: 1).isValid)
        // A value that is not a number is not a posterior.
        XCTAssertFalse(VoicePosterior(salience: [Double](repeating: 0, count: 88) + [.nan],
                                      frameCount: 1).isValid)
    }

    func testAnInvalidPosteriorSaysWhatIsWrongWithIt() {
        XCTAssertEqual(VoicePosterior(salience: [], frameCount: 0).invalidDescription,
                       "the model returned no frames")
        XCTAssertEqual(VoicePosterior(salience: [Double](repeating: 0, count: 88), frameCount: 43)
            .invalidDescription, "the model returned 43 frame(s) but only 88 value(s)")
        XCTAssertTrue(VoicePosterior(salience: [Double](repeating: .nan, count: 88 * 43), frameCount: 43)
            .invalidDescription.contains("not a number"))
    }

    func testTheOutcomeHandsBackOnlyWhatItHas() {
        let summary = VoiceSplitSummary(voiceSet: .barbershopQuartet, parts: [.t1, .t2, .baritone, .bass],
                                        noteCounts: [:], unisonNoteCounts: [:], meanConfidence: [:],
                                        isolationVersion: PitchTrackedIsolation.version)
        XCTAssertEqual(VoiceSplitOutcome.split(summary).summary, summary)
        XCTAssertNil(VoiceSplitOutcome.split(summary).unavailableReason)
        XCTAssertEqual(VoiceSplitOutcome.unavailable(.noPosterior).unavailableReason, .noPosterior)
        XCTAssertNil(VoiceSplitOutcome.unavailable(.noPosterior).summary)
        XCTAssertNil(VoiceSplitOutcome.notRequested.summary)
        XCTAssertNil(VoiceSplitOutcome.notRequested.unavailableReason)
    }
}
