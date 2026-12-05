import Foundation
import XCTest
@testable import EngineCore

// L-611 / L-612 · The two optional import choices, proved in the PORTABLE
// core (this package runs in the Linux CI job, so these are real tests, not
// claims):
//
//   · the BYPASS keeps the source as-is: ONE mono vocal stem, no
//     instrumental, and the published bundle still satisfies V15
//     (`hasInstrumental` ⇔ an INSTRUMENTAL entry in `parts[]`);
//   · the THERMAL REGULATOR can be switched off: the driver never waits
//     between windows, even in the `critical` state.

final class ImportOptionsTests: XCTestCase {

    private func tempDir(_ name: String) -> URL {
        let d = FileManager.default.temporaryDirectory
            .appendingPathComponent("leto-importopts-\(name)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// A 16-bit PCM16 WAV (the format the WAV decoder reads).
    private func writePcm16Wav(url: URL, frames: [Float], sampleRate: Int = 44100,
                               channels: Int = 1) throws {
        var data = Data()
        func ascii(_ s: String) { data.append(contentsOf: Array(s.utf8)) }
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        var payload = Data()
        for f in frames {
            let v = Int16(max(-32768, min(32767, Int(f * 32767.0)))).littleEndian
            withUnsafeBytes(of: v) { payload.append(contentsOf: $0) }
        }
        ascii("RIFF"); u32(UInt32(36 + payload.count)); ascii("WAVE")
        ascii("fmt "); u32(16); u16(1); u16(UInt16(channels))
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * channels * 2)); u16(UInt16(channels * 2)); u16(16)
        ascii("data"); u32(UInt32(payload.count))
        data.append(payload)
        try data.write(to: url)
    }

    /// The fake stem encoder (a byte marker; it reports the channel count so
    /// the orchestrator's D-8 check is exercised).
    private struct MarkerEncoder: StemEncoding {
        func encodeStem(source: URL, destination: URL, part: Part) throws -> Int {
            let data = try Data(contentsOf: source)
            try data.write(to: destination)
            return part == .instrumental ? 2 : 1
        }
    }

    // MARK: - The bypass (L-611)

    /// The bypass turns the decoded mix into ONE MONO vocal stem — the
    /// channel fold is the mean of the interleaved channels (D-8: a voice
    /// stem is mono).
    func testBypassKeepsTheSourceAsOneMonoVocalStem() throws {
        let work = tempDir("bypass-stem")
        defer { try? FileManager.default.removeItem(at: work) }

        // A stereo staging mix: L = 1.0, R = 0.0 → the mono fold is 0.5.
        let mixURL = work.appendingPathComponent("staging-mix-44k1.f32.wav")
        try PCMF32Wav.write(url: mixURL, frames: [1.0, 0.0, 1.0, 0.0],
                            sampleRate: 44100, channels: 2)
        let audio = DecodedAudio(url: mixURL, sampleRate: 44100, channels: 2,
                                 duration_s: 4.0 / 44100.0)

        let output = try SourceOnlySeparator.run(audio, workDir: work)

        // ONE stem, and it is the VOCALS one — there is no instrumental.
        XCTAssertEqual(Array(output.stems.keys), [.vocals])
        let vocals = try XCTUnwrap(output.stems[.vocals])
        XCTAssertTrue(FileManager.default.fileExists(atPath: vocals.path))

        let content = try PCMWaveReader.read(url: vocals)
        XCTAssertEqual(content.channels, 1, "D-8: a voice stem is MONO")
        XCTAssertEqual(content.sampleRate, 44100)
        XCTAssertEqual(content.samples.count, 2, "one sample per frame, not per channel")
        for sample in content.samples {
            XCTAssertEqual(sample, 0.5, accuracy: 1e-3, "the fold is the channel mean")
        }

        // The cleanup closure removes the staged stem (no residue).
        output.cleanup()
        XCTAssertFalse(FileManager.default.fileExists(atPath: vocals.path))
    }

    /// THE END-TO-END PROOF: a bypassed import publishes a bundle that
    /// satisfies the contract — `hasInstrumental = false`, ONE part
    /// (VOCALS), and NO instrumental stem file (V15).
    func testBypassedImportPublishesAVocalOnlyBundle() async throws {
        let work = tempDir("bypass-bundle")
        defer { try? FileManager.default.removeItem(at: work) }
        let library = work.appendingPathComponent("library", isDirectory: true)

        let source = work.appendingPathComponent("source.wav")
        let frames = (0..<(44100 / 2)).map { i in
            Float(sin(2.0 * Double.pi * 440.0 * Double(i) / 44100.0)) * 0.5
        }
        try writePcm16Wav(url: source, frames: frames)

        let outcome = try await ImportOrchestrator.run(
            source: source,
            libraryRoot: library,
            decoder: WavSourceDecoder(),
            separator: SourceOnlySeparator.separationRun,
            encoder: MarkerEncoder(),
            config: .init(title: "A Cappella"))

        // V15: `hasInstrumental = false` ⇔ NO INSTRUMENTAL entry in parts[].
        XCTAssertFalse(outcome.manifest.hasInstrumental)
        XCTAssertEqual(outcome.manifest.parts.map(\.part), [.vocals])
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: outcome.bundleURL.appendingPathComponent("stems/INSTRUMENTAL.m4a").path))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: outcome.bundleURL.appendingPathComponent("stems/VOCALS.m4a").path))

        // The published bundle still validates against the contract (V1–V15).
        let validation = BundleValidator.validate(bundleDirectory: outcome.bundleURL)
        XCTAssertTrue(validation.isValid, "violations: \(validation.violations)")

        // No staging residue survives the publish.
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: library.appendingPathComponent(outcome.bundleID + ".tmp").path))
    }

    /// The bypass reports progress INSIDE the C-8 separating band and never
    /// emits 1.0 (the orchestrator owns the completion fraction).
    func testBypassStaysInsideTheSeparatingBand() async throws {
        let work = tempDir("bypass-progress")
        defer { try? FileManager.default.removeItem(at: work) }

        let mixURL = work.appendingPathComponent("staging-mix-44k1.f32.wav")
        try PCMF32Wav.write(url: mixURL, frames: [0.1, 0.1], sampleRate: 44100, channels: 1)
        let audio = DecodedAudio(url: mixURL, sampleRate: 44100, channels: 1,
                                 duration_s: 1.0 / 44100.0)

        final class Log: @unchecked Sendable {
            private let lock = NSLock()
            private var entries: [ImportProgress] = []
            func append(_ p: ImportProgress) { lock.lock(); entries.append(p); lock.unlock() }
            var all: [ImportProgress] { lock.lock(); defer { lock.unlock() }; return entries }
        }
        let log = Log()
        let output = try await SourceOnlySeparator.separationRun(audio) { p in log.append(p) }
        output.cleanup()

        XCTAssertFalse(log.all.isEmpty, "the bypass must report progress")
        for entry in log.all {
            XCTAssertEqual(entry.stage, .separating)
            XCTAssertGreaterThanOrEqual(entry.fraction, 0.05)
            XCTAssertLessThanOrEqual(entry.fraction, 0.90,
                                     "the separator never emits the completion fraction")
        }
    }

    // MARK: - The thermal regulator (L-612)

    /// The regulator OFF ⇒ the driver NEVER waits between windows, even in
    /// the `critical` state. The regulator ON ⇒ it waits the shipped table.
    func testThermalRegulatorCanBeSwitchedOff() async throws {
        final class SleepLog: @unchecked Sendable {
            private let lock = NSLock()
            private var delays: [Double] = []
            func record(_ d: Double) { lock.lock(); delays.append(d); lock.unlock() }
            var all: [Double] { lock.lock(); defer { lock.unlock() }; return delays }
        }

        /// A trivial segment engine (the identity: the input IS the output).
        struct IdentityEngine: SegmentEngine {
            func separate(window: [Float], channels: Int) async throws -> [Part: [Float]] {
                [.vocals: window]
            }
        }

        let audio: [Float] = [Float](repeating: 0.1, count: 44100 * 10)

        // The regulator OFF: critical state, no waits at all.
        let offLog = SleepLog()
        var offConfig = ChunkedSeparationDriver.Config()
        offConfig.sleeper = { d in offLog.record(d) }
        offConfig.paceDelays = ThermalPacing.delays(for: .disabled)
        let offDriver = try ChunkedSeparationDriver(
            policy: ChunkPolicy(windowSeconds: 4.0, overlapSeconds: 1.0),
            config: offConfig,
            thermalProvider: { .critical })
        _ = try await offDriver.run(audio: audio, channels: 1, engine: IdentityEngine())
        XCTAssertTrue(offLog.all.isEmpty,
                      "the regulator OFF must never wait between windows (got \(offLog.all))")

        // The regulator ON (the shipped table): critical ⇒ 2.0 s per window.
        let onLog = SleepLog()
        var onConfig = ChunkedSeparationDriver.Config()
        onConfig.sleeper = { d in onLog.record(d) }
        onConfig.paceDelays = ThermalPacing.delays(for: .enabled)
        let onDriver = try ChunkedSeparationDriver(
            policy: ChunkPolicy(windowSeconds: 4.0, overlapSeconds: 1.0),
            config: onConfig,
            thermalProvider: { .critical })
        _ = try await onDriver.run(audio: audio, channels: 1, engine: IdentityEngine())
        XCTAssertFalse(onLog.all.isEmpty, "the regulator ON waits in the critical state")
        XCTAssertTrue(onLog.all.allSatisfy { $0 == 2.0 },
                      "the shipped table waits 2.0 s in the critical state (got \(onLog.all))")

        // The tables themselves are pinned.
        XCTAssertEqual(ThermalPacing.standard[.serious], 0.5)
        XCTAssertEqual(ThermalPacing.standard[.critical], 2.0)
        XCTAssertEqual(ThermalPacing.disabled[.serious], 0.0)
        XCTAssertEqual(ThermalPacing.disabled[.critical], 0.0)
        XCTAssertEqual(ThermalPacing.standard[.nominal], 0.0)
    }

    /// The option types map to the engine's own vocabulary (the app and the
    /// engine name the SAME values — one source of truth).
    func testImportOptionsMapToTheEngineModes() {
        XCTAssertEqual(ImportOptions.default.instrumentRemoval, .remove)
        XCTAssertEqual(ImportOptions.default.thermalRegulator, .enabled)
        XCTAssertEqual(ImportOptions(instrumentRemoval: .bypass).instrumentRemoval, .bypass)
        XCTAssertEqual(ThermalPacing.delays(for: .disabled), ThermalPacing.disabled)
        XCTAssertEqual(ThermalPacing.delays(for: .enabled), ThermalPacing.standard)
    }

    /// L-620: the voice set is the user's choice, and the DEFAULT is today's
    /// shape — one mixed vocal track. An import that says nothing behaves as
    /// before.
    func testTheVoiceSetDefaultsToTheMixedTrack() {
        XCTAssertEqual(ImportOptions.default.voiceSet, .mixed)
        XCTAssertEqual(ImportOptions().voiceSet, .mixed)
        XCTAssertEqual(ImportOptions(instrumentRemoval: .bypass, voiceSet: .barbershopQuartet).voiceSet,
                       .barbershopQuartet)
        // The two older labels still compile without the new one (the app
        // builds the options from its persisted settings).
        XCTAssertEqual(ImportOptions(instrumentRemoval: .remove, thermalRegulator: .disabled).voiceSet, .mixed)
        XCTAssertNotEqual(ImportOptions(voiceSet: .barbershopQuartet), ImportOptions.default)
    }
}
