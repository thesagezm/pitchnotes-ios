import XCTest
@testable import EngineCore

// L-620 · The pitch-tracked isolation's tests.
//
// WHAT IS MEASURED HERE, and on what: SYNTHETIC voices (steady tones with a
// 1/h spectrum) on the Linux Docker runner. Nothing in this file is a
// statement about a real recording, and nothing is device-verified (D-51 §5).
// The numbers say what the mask does to a signal whose truth is known.
//
// THE ONE THE HANDOFF ASKS FOR: two synthetic voices a fifth apart — each
// extracted stem carries its own fundamental and attenuates the other.
//
// THE LIMITS ARE TESTED TOO, because a limitation that is only written down
// is a disclaimer and one that is measured is a fact: voices a semitone apart
// in the same register share a stem; a unison is split in half; a third apart
// in the bass is better, not clean.
//
// THE MEASURED NUMBERS ARE PINNED: a change in what the engine MEASURES must
// be a visible, deliberate change (the same rule as the voice assignment's
// tests).

final class PitchTrackedIsolationTests: XCTestCase {

    // MARK: - THE TEST THE HANDOFF ASKS FOR

    func testTwoVoicesAFifthApart_eachStemCarriesItsOwnFundamentalAndAttenuatesTheOther() throws {
        // THE PRODUCTION GEOMETRY — 44.1 kHz, the standard window.
        let rate = 44100.0
        let options = PitchTrackedIsolationOptions.standard(sampleRate: rate)
        XCTAssertEqual(options.fftSize, 8192)

        // A bass on C3 and a baritone on G3, both singing for the whole
        // second.
        let seconds = 1.0
        let bass = voice(f0: 130.8128, harmonics: 12, seconds: seconds, rate: rate)
        let baritone = voice(f0: 195.9977, harmonics: 12, seconds: seconds, rate: rate)
        let mix = zip(bass, baritone).map { $0 + $1 }
        let plan = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0, end: seconds, midi: 48)],       // C3
            .baritone: [.init(start: 0, end: seconds, midi: 55)],   // G3
        ])

        let lanes = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: plan,
                                                      parts: [.bass, .baritone],
                                                      options: options)
        XCTAssertEqual(Set(lanes.keys), [.bass, .baritone])
        for lane in lanes.values {
            XCTAssertEqual(lane.count, mix.count)
            XCTAssertTrue(lane.allSatisfy(\.isFinite))
        }

        let (from, to) = (Int(0.25 * rate), Int(0.75 * rate))
        func level(_ hz: Double, _ signal: [Float]) -> Double {
            amplitude(of: hz, in: signal, from: from, to: to, rate: rate)
        }

        // EACH STEM CARRIES ITS OWN FUNDAMENTAL, and the partials of its own
        // that are not shared. (Measured on the Linux runner: 100 %.)
        for (part, f0) in [(Part.bass, 130.8128), (.baritone, 195.9977)] {
            let own = level(f0, lanes[part]!) / level(f0, mix)
            XCTAssertGreaterThanOrEqual(own, 0.95,
                                        "\(part): its own fundamental is kept (measured \(own))")
        }
        let bassSecond = level(261.6256, lanes[.bass]!) / level(261.6256, mix)
        XCTAssertGreaterThanOrEqual(bassSecond, 0.95, "the bass's 2nd (measured \(bassSecond))")
        let baritoneThird = level(587.9931, lanes[.baritone]!) / level(587.9931, mix)
        XCTAssertGreaterThanOrEqual(baritoneThird, 0.95, "the baritone's 3rd (measured \(baritoneThird))")

        // …AND ATTENUATES THE OTHER — the other's fundamental and the
        // partials of the other that are not shared. (Measured: 6 % — the
        // −24 dB residual floor, not a rejection to silence.)
        let baritoneInBass = level(195.9977, lanes[.bass]!) / level(195.9977, mix)
        let bassInBaritone = level(130.8128, lanes[.baritone]!) / level(130.8128, mix)
        XCTAssertLessThanOrEqual(baritoneInBass, 0.08,
                                 "the baritone's fundamental in the bass lane (measured \(baritoneInBass))")
        XCTAssertLessThanOrEqual(bassInBaritone, 0.08,
                                 "the bass's fundamental in the baritone lane (measured \(bassInBaritone))")
        let baritoneThirdInBass = level(587.9931, lanes[.bass]!) / level(587.9931, mix)
        XCTAssertLessThanOrEqual(baritoneThirdInBass, 0.08, "measured \(baritoneThirdInBass)")

        // THE BLEED, STATED AS A NUMBER: a fifth apart shares partials (C3's
        // 3rd is G3's 2nd). Those are SPLIT, not removed — by the combs'
        // weights (1/3 against 1/2), so the bass lane keeps 0.4 of it and the
        // baritone lane 0.6.
        let shared = level(392.0, lanes[.bass]!) / level(392.0, mix)
        let sharedOther = level(392.0, lanes[.baritone]!) / level(392.0, mix)
        XCTAssertEqual(shared, 0.4, accuracy: 0.06, "the shared harmonic in the bass lane")
        XCTAssertEqual(sharedOther, 0.6, accuracy: 0.06, "the shared harmonic in the baritone lane")

        report("a fifth apart (C3 + G3, 44.1 kHz): own fundamental kept "
               + "\(percent(level(130.8128, lanes[.bass]!) / level(130.8128, mix))) / "
               + "\(percent(level(195.9977, lanes[.baritone]!) / level(195.9977, mix))); "
               + "the other's fundamental in the lane "
               + "\(percent(baritoneInBass)) / \(percent(bassInBaritone)); "
               + "the shared harmonic kept \(percent(shared)) / \(percent(sharedOther))")
    }

    // MARK: - THE LIMITS, MEASURED

    func testAVoiceASemitoneAwaySharesTheStem() throws {
        // E2 and F2: every partial of one sits inside the other's comb. The
        // split there is weak — both lanes carry both voices — and this test
        // pins that so nobody reads "split" as "clean".
        let (rate, options) = production
        let seconds = 1.0
        let low = voice(f0: 82.4069, harmonics: 12, seconds: seconds, rate: rate)    // E2
        let high = voice(f0: 87.3071, harmonics: 12, seconds: seconds, rate: rate)   // F2
        let mix = zip(low, high).map { $0 + $1 }
        let plan = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0, end: seconds, midi: 40)],
            .baritone: [.init(start: 0, end: seconds, midi: 41)],
        ])
        let lanes = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: plan,
                                                      parts: [.bass, .baritone],
                                                      options: options)
        let other = ratio(87.3071, lanes[.bass]!, mix, rate)
        // Measured on the Linux runner: 44 % — both lanes carry both voices.
        XCTAssertGreaterThanOrEqual(other, 0.3,
                                    "a semitone apart: the other voice stays in the lane (measured \(other))")
        XCTAssertLessThanOrEqual(other, 0.6,
                                 "a semitone apart is a split in name only (measured \(other))")
        report("a semitone apart (E2 + F2, 44.1 kHz): the other's fundamental kept \(percent(other))")
    }

    func testAVoiceAThirdAwayInTheBassIsBetterButNotClean() throws {
        // E2 and G2 — barbershop's bass and baritone are often this close.
        let (rate, options) = production
        let seconds = 1.0
        let low = voice(f0: 82.4069, harmonics: 12, seconds: seconds, rate: rate)    // E2
        let high = voice(f0: 97.9989, harmonics: 12, seconds: seconds, rate: rate)   // G2
        let mix = zip(low, high).map { $0 + $1 }
        let plan = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0, end: seconds, midi: 40)],
            .baritone: [.init(start: 0, end: seconds, midi: 43)],
        ])
        let lanes = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: plan,
                                                      parts: [.bass, .baritone],
                                                      options: options)
        let own = ratio(82.4069, lanes[.bass]!, mix, rate)
        let other = ratio(97.9989, lanes[.bass]!, mix, rate)
        // Measured on the Linux runner: own 100 %, the other's 7 %.
        XCTAssertGreaterThanOrEqual(own, 0.95, "measured \(own)")
        XCTAssertLessThanOrEqual(other, 0.10,
                                 "a third apart in the bass: the other's fundamental is "
                                 + "attenuated, not removed (measured \(other))")
        report("a minor third apart in the bass (E2 + G2, 44.1 kHz): own fundamental kept "
               + "\(percent(own)); the other's fundamental kept \(percent(other))")
    }

    func testAUnisonIsSplitBetweenTheUnisonParts() throws {
        // Two parts on one pitch: nobody can say whose partial is whose, so
        // the mask claims half each — and says so.
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions.standard(sampleRate: rate)
        let seconds = 0.6
        let mix = voice(f0: 130.8128, harmonics: 8, seconds: seconds, rate: rate)
        let plan = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0, end: seconds, midi: 48)],
            .baritone: [.init(start: 0, end: seconds, midi: 48)],
        ])
        let lanes = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: plan,
                                                      parts: [.bass, .baritone],
                                                      options: options)
        for part in [Part.bass, .baritone] {
            XCTAssertEqual(ratio(130.8128, lanes[part]!, mix, rate, 0.2, 0.4), 0.5, accuracy: 0.05,
                           "\(part) carries half of a unison")
        }
    }

    // MARK: - THE FLOORS

    func testARestingPartIsNearSilent_andAPlayingPartIsKept() throws {
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions.standard(sampleRate: rate)
        XCTAssertEqual(options.fftSize, 4096)   // the same 5.38 Hz bins as at 44.1 kHz
        let seconds = 2.0
        var mix = voice(f0: 130.8128, harmonics: 8, seconds: seconds, rate: rate,
                        from: 0.2, to: 0.9)
        let baritone = voice(f0: 195.9977, harmonics: 8, seconds: seconds, rate: rate,
                             from: 1.2, to: 1.8)
        for i in 0..<mix.count { mix[i] += baritone[i] }
        let plan = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0.2, end: 0.9, midi: 48)],
            .baritone: [.init(start: 1.2, end: 1.8, midi: 55)],
        ])
        let lanes = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: plan,
                                                      parts: [.bass, .baritone],
                                                      options: options)

        // While only the bass sings: its lane keeps it, the baritone's is
        // near-silent (−40 dB).
        XCTAssertGreaterThanOrEqual(ratio(130.8128, lanes[.bass]!, mix, rate, 0.35, 0.75), 0.9)
        let resting = ratio(130.8128, lanes[.baritone]!, mix, rate, 0.35, 0.75)
        XCTAssertLessThanOrEqual(resting, 0.02, "measured \(resting)")

        // …and the other way round.
        XCTAssertGreaterThanOrEqual(ratio(195.9977, lanes[.baritone]!, mix, rate, 1.35, 1.65), 0.9)
        let restingOther = ratio(195.9977, lanes[.bass]!, mix, rate, 1.35, 1.65)
        XCTAssertLessThanOrEqual(restingOther, 0.02, "measured \(restingOther)")
    }

    func testAFrameNobodySingsInIsKeptAtTheUnvoicedFloor() throws {
        // A B5 tone nobody's plan mentions, after the bass has stopped. In a
        // frame NO part sings in, it is kept at −18 dB (a missed voice stays
        // faintly audible); in a frame where the bass sings a different
        // pitch, it is nobody's claim — the residual, −24 dB.
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions.standard(sampleRate: rate)
        let seconds = 1.6
        var mix = voice(f0: 130.8128, harmonics: 8, seconds: seconds, rate: rate,
                        from: 0.1, to: 0.6)
        let missed = voice(f0: 987.7666, harmonics: 6, seconds: seconds, rate: rate,
                           from: 0.9, to: 1.5)
        for i in 0..<mix.count { mix[i] += missed[i] }

        let resting = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0.1, end: 0.6, midi: 48)],
        ])
        let lanes = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: resting, parts: [.bass],
                                                      options: options)
        XCTAssertGreaterThanOrEqual(ratio(130.8128, lanes[.bass]!, mix, rate, 0.2, 0.5), 0.9)
        let inARest = ratio(987.7666, lanes[.bass]!, mix, rate, 1.05, 1.35)
        XCTAssertEqual(inARest, options.unvoicedGain, accuracy: 0.01, "measured \(inARest)")

        let singing = VoicePitchTimeline(segments: [
            .bass: [.init(start: 0.1, end: 0.6, midi: 48),
                    .init(start: 0.9, end: 1.5, midi: 60)],
        ])
        let other = try PitchTrackedIsolation.isolate(samples: mix, sampleRate: rate,
                                                      timeline: singing, parts: [.bass],
                                                      options: options)
        let unclaimed = ratio(987.7666, other[.bass]!, mix, rate, 1.05, 1.35)
        XCTAssertEqual(unclaimed, options.residualGain, accuracy: 0.01, "measured \(unclaimed)")
    }

    func testAnEmptyPlanIsOneLongRest() throws {
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions(fftSize: 256)
        let samples = voice(f0: 195.9977, harmonics: 4, seconds: 0.05, rate: rate)
        let lanes = try PitchTrackedIsolation.isolate(samples: samples, sampleRate: rate,
                                                      timeline: VoicePitchTimeline(segments: [:]),
                                                      parts: [.bass, .t1],
                                                      options: options)
        XCTAssertEqual(Set(lanes.keys), [.bass, .t1])
        for part in [Part.bass, .t1] {
            XCTAssertEqual(lanes[part]?.count, samples.count)
            for (actual, input) in zip(lanes[part]!, samples) {
                XCTAssertEqual(actual, Float(options.unvoicedGain) * input, accuracy: 1e-7)
            }
        }
    }

    // MARK: - THE RECONSTRUCTION

    func testAnUnmaskedRoundTripReproducesTheInput() throws {
        // The identity the masked path relies on: with a mask of 1 everywhere
        // the windows, the overlap-add and its normalisation return the input.
        // It is checked at more than one window so a COLA accident cannot pass.
        for fftSize in [256, 1024, 4096] {
            let rate = 22050.0
            let samples = noise(count: Int(0.4 * rate), seed: 3) + tone(count: Int(0.4 * rate), rate: rate)
            let output = try PitchTrackedIsolation.roundTrip(
                samples: samples, sampleRate: rate,
                options: PitchTrackedIsolationOptions(fftSize: fftSize))
            XCTAssertEqual(output.count, samples.count)
            var worst = 0.0
            for (actual, input) in zip(output, samples) {
                worst = max(worst, abs(Double(actual) - Double(input)))
            }
            XCTAssertLessThan(worst, 1e-6, "fftSize \(fftSize): worst error \(worst)")
        }
    }

    // MARK: - THE NAMED DEFAULTS

    func testTheStandardWindowIsTheOneTheDecisionNames() {
        // Chosen for frequency resolution: 5.38 Hz bins at 44.1 kHz.
        XCTAssertEqual(PitchTrackedIsolationOptions.standard(sampleRate: 44100).fftSize, 8192)
        XCTAssertEqual(PitchTrackedIsolationOptions.standard(sampleRate: 48000).fftSize, 8192)
        XCTAssertEqual(PitchTrackedIsolationOptions.standard(sampleRate: 22050).fftSize, 4096)
        XCTAssertEqual(PitchTrackedIsolationOptions.standard(sampleRate: 96000).fftSize, 16384)
        let at44100 = PitchTrackedIsolationOptions.standard(sampleRate: 44100)
        XCTAssertEqual(at44100.hopSize, 2048)
        XCTAssertEqual(at44100.binHz(sampleRate: 44100), 5.383, accuracy: 0.001)
        XCTAssertEqual(at44100.windowSeconds(sampleRate: 44100), 0.186, accuracy: 0.001)

        let defaults = PitchTrackedIsolationOptions(fftSize: 8192)
        XCTAssertEqual(defaults.toleranceCents, 80)
        XCTAssertEqual(defaults.minimumHalfWidthBins, 2)
        XCTAssertEqual(defaults.maximumHalfWidthBins, 12)
        XCTAssertEqual(defaults.shoulderFraction, 0.4)
        XCTAssertEqual(defaults.harmonicRollOff, 1)
        XCTAssertEqual(defaults.residualGain, 0.063)
        XCTAssertEqual(defaults.silentGain, 0.010)
        XCTAssertEqual(defaults.unvoicedGain, 0.1255)
    }

    func testACombClaimsTheFundamentalAndItsHarmonics_nothingElse() {
        let rate = 44100.0
        let options = PitchTrackedIsolationOptions.standard(sampleRate: rate)
        let comb = PitchTrackedIsolation.comb(midi: 69, options: options, sampleRate: rate)   // A4
        XCTAssertEqual(comb.count, options.fftSize / 2 + 1)
        XCTAssertEqual(comb[0], 0, accuracy: 1e-12, "DC is nobody's")
        XCTAssertEqual(comb[82], 1, accuracy: 1e-12, "440 Hz is claimed whole")
        XCTAssertEqual(comb[163], 0.5, accuracy: 1e-12, "880 Hz by the second harmonic")
        XCTAssertEqual(comb[122], 0, accuracy: 1e-12, "between the first two harmonics")

        // E7 (2637 Hz): the 8th harmonic is the last below Nyquist, and
        // nothing above it is claimed.
        let high = PitchTrackedIsolation.comb(midi: 100, options: options, sampleRate: rate)
        XCTAssertEqual(high[490], 1, accuracy: 1e-12, "2637 Hz is claimed whole")
        XCTAssertEqual(high.suffix(100).max() ?? 1, 0, accuracy: 1e-12, "past the last harmonic")
        XCTAssertEqual(high.prefix(3).max() ?? 1, 0, accuracy: 1e-12)
    }

    func testACombsHalfWidthNeverFallsBelowTwoBins() {
        let rate = 44100.0
        let options = PitchTrackedIsolationOptions.standard(sampleRate: rate)
        // A0 is 27.5 Hz: 80 cents is ±1.3 Hz — a quarter of a bin — but the
        // comb stays ±2 bins, because the Hann main lobe is wider than that.
        let comb = PitchTrackedIsolation.comb(midi: 21, options: options, sampleRate: rate)
        XCTAssertEqual(comb[5], 1, accuracy: 1e-12, "27.5 Hz (bin 5.1) is claimed whole")
        XCTAssertEqual(comb[6], 1, accuracy: 1e-12, "one bin up is inside the core")
        XCTAssertGreaterThan(comb[7], 0, "two bins up is the shoulder's end")
        XCTAssertLessThan(comb[7], 0.1)
        XCTAssertEqual(comb[8], 0, accuracy: 1e-12, "three bins up is outside")
    }

    // MARK: - THE CONTRACT OF THE CALL

    func testEveryAskedPartGetsABuffer_theLengthOfTheInput() throws {
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions(fftSize: 256)
        let samples = voice(f0: 130.8128, harmonics: 3, seconds: 0.05, rate: rate)
        let plan = VoicePitchTimeline(segments: [.bass: [.init(start: 0, end: 0.05, midi: 48)]])
        let lanes = try PitchTrackedIsolation.isolate(samples: samples, sampleRate: rate,
                                                      timeline: plan,
                                                      parts: [.t1, .bass, .t1],
                                                      options: options)
        XCTAssertEqual(Set(lanes.keys), [.t1, .bass])
        XCTAssertTrue(lanes.values.allSatisfy { $0.count == samples.count })
        XCTAssertTrue(lanes.values.allSatisfy { $0.allSatisfy(\.isFinite) })
        XCTAssertGreaterThan(energy(lanes[.bass]!), 100 * energy(lanes[.t1]!))

        let none = try PitchTrackedIsolation.isolate(samples: samples, sampleRate: rate,
                                                     timeline: plan, parts: [], options: options)
        XCTAssertTrue(none.isEmpty)
    }

    func testInvalidInputsThrow() {
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions(fftSize: 256)
        let plan = VoicePitchTimeline(segments: [.bass: [.init(start: 0, end: 0.05, midi: 48)]])
        let good = voice(f0: 130.8128, harmonics: 3, seconds: 0.05, rate: rate)
        var nonFinite = good
        nonFinite[10] = .nan

        func isolationError(_ samples: [Float], _ sampleRate: Double = rate,
                            _ options: PitchTrackedIsolationOptions = options) -> PitchTrackedIsolation.IsolationError? {
            do {
                _ = try PitchTrackedIsolation.isolate(samples: samples, sampleRate: sampleRate,
                                                      timeline: plan, parts: [.bass],
                                                      options: options)
                return nil
            } catch let isolation as PitchTrackedIsolation.IsolationError {
                return isolation
            } catch {
                return nil
            }
        }

        XCTAssertEqual(isolationError([]), .emptyInput)
        XCTAssertEqual(isolationError(nonFinite), .nonFiniteInput)
        XCTAssertEqual(isolationError(good, 0, options), .invalidSampleRate(0))
        XCTAssertEqual(isolationError(good, .infinity, options), .invalidSampleRate(.infinity))
        if case .invalidOptions = isolationError(good, rate, PitchTrackedIsolationOptions(fftSize: 1000)) {} else {
            XCTFail("a non-power-of-two window must be refused")
        }
        if case .invalidOptions = isolationError(good, rate, PitchTrackedIsolationOptions(fftSize: 32)) {} else {
            XCTFail("a window below the minimum must be refused")
        }
        if case .invalidOptions = isolationError(good, rate, PitchTrackedIsolationOptions(fftSize: 256, shoulderFraction: 1)) {} else {
            XCTFail("a shoulder of 1 must be refused")
        }
        if case .invalidOptions = isolationError(good, rate, PitchTrackedIsolationOptions(fftSize: 256, residualGain: 1.5)) {} else {
            XCTFail("a gain above 1 must be refused")
        }
        if case .invalidOptions = isolationError(good, rate, PitchTrackedIsolationOptions(fftSize: 256, minimumHalfWidthBins: 20)) {} else {
            XCTFail("a minimum above the maximum must be refused")
        }
    }

    private struct Cancelled: Error {}

    func testACancellingCheckpointEndsTheSplit() {
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions(fftSize: 64)
        let samples = voice(f0: 195.9977, harmonics: 4, seconds: 0.2, rate: rate)
        let plan = VoicePitchTimeline(segments: [.bass: [.init(start: 0, end: 0.2, midi: 55)]])
        let calls = CheckpointLog()
        XCTAssertThrowsError(try PitchTrackedIsolation.isolate(samples: samples, sampleRate: rate,
                                                               timeline: plan, parts: [.bass],
                                                               options: options) { _, _ in
            if calls.record(frame: 0, count: 0) == 2 { throw Cancelled() }
        }) { error in
            XCTAssertTrue(error is Cancelled, "the checkpoint's error propagates verbatim")
        }
        XCTAssertEqual(calls.count, 2)
    }

    func testTheCheckpointIsCalledOnceEvery64Frames() throws {
        let rate = 22050.0
        let options = PitchTrackedIsolationOptions(fftSize: 256)   // hop 64
        let samples = voice(f0: 195.9977, harmonics: 4, seconds: 0.2, rate: rate)
        let plan = VoicePitchTimeline(segments: [.bass: [.init(start: 0, end: 0.2, midi: 55)]])
        let frames = (samples.count - 1) / options.hopSize + 3
        let log = CheckpointLog()
        _ = try PitchTrackedIsolation.isolate(samples: samples, sampleRate: rate, timeline: plan,
                                              parts: [.bass], options: options) { frame, count in
            _ = log.record(frame: frame, count: count)
        }
        let entries = log.entries
        XCTAssertEqual(entries.count, (frames + 63) / 64)
        XCTAssertEqual(entries.first?.frame, 0)
        XCTAssertTrue(entries.allSatisfy { $0.count == frames })
        for (a, b) in zip(entries, entries.dropFirst()) {
            XCTAssertEqual(b.frame - a.frame, 64, "the frames are reported on the stride")
        }
    }

    // MARK: - The timeline

    func testTheTimelineReadsTheContractTracks() {
        let track = NoteTrack(part: .t1, notes: [
            Note(start_s: 0.5, end_s: 1.0, midi: 67, confidence: 0.9),
            Note(start_s: 1.2, end_s: 1.5, midi: 69, confidence: 0.8),
        ])
        let plan = VoicePitchTimeline(tracks: [.t1: track,
                                               .bass: NoteTrack(part: .bass, notes: [])])
        XCTAssertEqual(plan.parts, [.t1])
        XCTAssertEqual(plan.noteCount, 2)
        XCTAssertFalse(plan.isEmpty)
        XCTAssertEqual(plan.pitch(of: .t1, at: 0.75), 67)
        XCTAssertEqual(plan.pitch(of: .t1, at: 1.3), 69)
        XCTAssertNil(plan.pitch(of: .t1, at: 1.1))
        XCTAssertNil(plan.pitch(of: .t1, at: 1.5), "the end is exclusive")
        XCTAssertNil(plan.pitch(of: .bass, at: 0.75))
    }

    func testTheTimelineUnionsEveryPitchInsideARange() {
        let plan = VoicePitchTimeline(segments: [.t2: [
            .init(start: 0.0, end: 0.3, midi: 62),
            .init(start: 0.3, end: 0.6, midi: 64),
            .init(start: 0.9, end: 1.2, midi: 65),
        ]])
        // A window that straddles a note boundary holds BOTH pitches.
        XCTAssertEqual(plan.pitches(of: .t2, intersectingFrom: 0.2, to: 0.4), [62, 64])
        XCTAssertEqual(plan.pitches(of: .t2, intersectingFrom: 0.35, to: 0.55), [64])
        XCTAssertEqual(plan.pitches(of: .t2, intersectingFrom: 0.6, to: 0.9), [], "the gap")
        XCTAssertEqual(plan.pitches(of: .t2, intersectingFrom: 0.6, to: 0.95), [65])
        XCTAssertEqual(plan.pitches(of: .t2, intersectingFrom: 0.5, to: 1.0), [64, 65])
        XCTAssertEqual(plan.pitches(of: .t1, intersectingFrom: 0, to: 1), [])
    }

    func testTheTimelineDropsSegmentsThatAreNotIntervals_andSortsTheRest() {
        let plan = VoicePitchTimeline(segments: [.bass: [
            .init(start: 1.0, end: 0.5, midi: 48),        // reversed
            .init(start: 0.5, end: 0.5, midi: 48),        // empty
            .init(start: 2.0, end: .infinity, midi: 50),  // non-finite
            .init(start: 0.8, end: 1.1, midi: 55),
            .init(start: 0.0, end: 0.4, midi: 48),
        ]])
        XCTAssertEqual(plan.segments(of: .bass).map(\.midi), [48, 55])
        XCTAssertEqual(plan.segments(of: .bass).map(\.start), [0.0, 0.8])
        XCTAssertTrue(VoicePitchTimeline(segments: [.bass: [.init(start: 0, end: 0, midi: 48)]])
            .isEmpty, "a part whose every segment is dropped is not in the plan")
    }

    // MARK: - Helpers

    /// A measured number, for the log — the test file IS the measurement
    /// report (D-63 §5: a measured number is a RUNNER's number).
    private func report(_ line: String) {
        print("L-620 measured — " + line)
    }

    private func percent(_ ratio: Double) -> String {
        "\(Int((ratio * 100).rounded()))%"
    }

    /// What the checkpoint reported (a `@Sendable` closure cannot mutate a
    /// test's local, so the log is a locked box).
    private final class CheckpointLog: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [(frame: Int, count: Int)] = []
        var count: Int {
            lock.lock(); defer { lock.unlock() }
            return stored.count
        }
        var entries: [(frame: Int, count: Int)] {
            lock.lock(); defer { lock.unlock() }
            return stored
        }
        /// Records a call and returns the number of calls so far.
        func record(frame: Int, count: Int) -> Int {
            lock.lock(); defer { lock.unlock() }
            stored.append((frame, count))
            return stored.count
        }
    }

    /// 44.1 kHz with the standard window — the production geometry.
    private var production: (Double, PitchTrackedIsolationOptions) {
        let rate = 44100.0
        return (rate, .standard(sampleRate: rate))
    }

    /// A synthetic voice: `harmonics` partials with a 1/h spectrum, sounding
    /// over `[from, to)` with a 10 ms raised-cosine edge at each end.
    private func voice(f0: Double, harmonics: Int, seconds: Double, rate: Double,
                       from: Double = 0, to: Double? = nil, gain: Double = 0.35) -> [Float] {
        let count = Int((seconds * rate).rounded())
        let end = to ?? seconds
        var peak = 0.0
        for h in 1...harmonics { peak += 1.0 / Double(h) }
        let omega = 2.0 * Double.pi * f0
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / rate
            guard t >= from, t < end else { continue }
            let edge = min(t - from, end - t)
            let fade = 0.010
            let envelope = edge < fade ? 0.5 * (1.0 - cos(Double.pi * edge / fade)) : 1.0
            var value = 0.0
            for h in 1...harmonics {
                value += sin(omega * Double(h) * t) / Double(h)
            }
            out[i] = Float(gain * envelope * value / peak)
        }
        return out
    }

    /// The amplitude of the partial at `hz` over `[from, to)` seconds — a
    /// Hann-weighted DFT, so a partial 60 Hz away leaks far below −60 dB.
    private func amplitude(of hz: Double, in signal: [Float],
                           from: Int, to: Int, rate: Double) -> Double {
        let count = to - from
        var re = 0.0
        var im = 0.0
        var weight = 0.0
        for i in 0..<count {
            let window = 0.5 * (1 - cos(2 * .pi * Double(i) / Double(count)))
            let phase = 2 * .pi * hz * Double(from + i) / rate
            let value = window * Double(signal[from + i])
            re += value * cos(phase)
            im -= value * sin(phase)
            weight += window
        }
        return 2 * (re * re + im * im).squareRoot() / weight
    }

    /// How much of the mix's partial at `hz` a lane keeps, over `[from, to)`
    /// seconds (the steady middle by default).
    private func ratio(_ hz: Double, _ lane: [Float], _ mix: [Float], _ rate: Double,
                       _ from: Double = 0.25, _ to: Double = 0.75) -> Double {
        let a = max(0, min(lane.count - 2, Int(from * rate)))
        let b = max(a + 2, min(lane.count, Int(to * rate)))
        return amplitude(of: hz, in: lane, from: a, to: b, rate: rate)
            / amplitude(of: hz, in: mix, from: a, to: b, rate: rate)
    }

    private func energy(_ signal: [Float]) -> Double {
        signal.reduce(0.0) { $0 + Double($1) * Double($1) }
    }

    /// A deterministic white signal in [−1, 1).
    private func noise(count: Int, seed: UInt64) -> [Float] {
        var state = seed | 1
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            out[i] = Float((Double(Int64(bitPattern: state >> 40)) - 8388608.0) / 8388608.0)
        }
        return out
    }

    /// Three tones in three registers, so every window scale sees structure.
    private func tone(count: Int, rate: Double) -> [Float] {
        (0..<count).map { i -> Float in
            let t = Double(i) / rate
            let low = 0.2 * sin(2.0 * Double.pi * 110.0 * t)
            let middle = 0.15 * sin(2.0 * Double.pi * 523.25 * t)
            let high = 0.1 * sin(2.0 * Double.pi * 3000.0 * t)
            return Float(low + middle + high)
        }
    }
}
