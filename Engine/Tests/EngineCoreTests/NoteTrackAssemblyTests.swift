import Foundation
import XCTest
@testable import EngineCore

// L-613 · The note-track step, proven on Linux.
//
// THE GAP THIS FILE CLOSES: the basic-pitch bridge, `NoteTrackBuilder` and
// the whole note-track path existed on `main` and NOTHING called them — the
// bridge was not in `project.yml`, `noteTrack(_:part:)` threw, and
// `ImportOrchestrator` wrote NO `notes/<PART>.json`. So every imported
// bundle carried stems and no reference notes: the learner session had
// nothing to sing along to and nothing to grade against (the human's
// "#4 — ensure the pipeline for the notetracker is working").
//
// These tests pin the ORCHESTRATION (the portable half, with a fake
// conformer): the file is written under the V10 name, the manifest declares
// it, the confidences are what C-2.1 says, the accompaniment is never asked
// for, a failing conformer fails the WHOLE import (C-2.2), and the progress
// stays inside the C-8 assembling band.
//
// The ONNX half (the vendored C++ under the SPM ORT pod) is proven by the
// basicpitch-spike on the macOS runner and by the app-target compile
// (build-ipa) — it cannot run here, and this file does not pretend it does.
final class NoteTrackAssemblyTests: XCTestCase {

    private func tempDir(_ name: String) -> URL {
        let d = FileManager.default.temporaryDirectory
            .appendingPathComponent("l613-\(name)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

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

    private func sourceWav(_ dir: URL) throws -> URL {
        let url = dir.appendingPathComponent("source.wav")
        let n = 44100 / 2
        var frames = [Float](repeating: 0, count: n)
        for i in 0..<n {
            frames[i] = Float(sin(2.0 * Double.pi * 440.0 * Double(i) / 44100.0)) * 0.5
        }
        try writePcm16Wav(url: url, frames: frames)
        return url
    }

    // MARK: - Fakes

    private func fakeSeparator(scratch: URL) -> ImportOrchestrator.SeparationRun {
        let scratch = scratch
        return { [scratch] mix, progress in
            let dir = scratch.appendingPathComponent("sep-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let vocals = dir.appendingPathComponent("vocals.wav")
            let instrumental = dir.appendingPathComponent("instrumental.wav")
            try Data("vocals".utf8).write(to: vocals)
            try Data("instrumental".utf8).write(to: instrumental)
            progress(ImportProgress(stage: .separating, fraction: 0.5, detail: "fake window"))
            return SeparationOutput(
                stems: [.vocals: vocals, .instrumental: instrumental],
                cleanup: { try? FileManager.default.removeItem(at: dir) })
        }
    }

    private struct FakeEncoder: StemEncoding {
        func encodeStem(source: URL, destination: URL, part: Part) throws -> Int {
            let data = try Data(contentsOf: source)
            try data.write(to: destination)
            return part == .instrumental ? 2 : 1
        }
    }

    /// A fake conformer: it records what it was asked for and returns the
    /// track it was told to return.
    private final class FakeProducer: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [Part] = []
        var track: NoteTrack?
        var failure: Error?

        func produce(_ part: Part, _ url: URL) throws -> NoteTrack? {
            lock.lock(); asked.append(part); lock.unlock()
            if let failure { throw failure }
            return track
        }

        var askedParts: [Part] {
            lock.lock(); defer { lock.unlock() }; return asked
        }
    }

    private final class ProgressLog: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [ImportProgress] = []
        func append(_ p: ImportProgress) {
            lock.lock(); entries.append(p); lock.unlock()
        }
        var all: [ImportProgress] {
            lock.lock(); defer { lock.unlock() }; return entries
        }
    }

    private func sampleTrack(part: Part = .vocals,
                             confidences: [Double] = [0.4, 0.8]) -> NoteTrack {
        NoteTrack(part: part,
                  notes: confidences.enumerated().map { index, confidence in
                      Note(start_s: Double(index) * 0.5,
                           end_s: Double(index) * 0.5 + 0.4,
                           midi: 60 + index,
                           confidence: confidence)
                  },
                  engineVersion: "basicpitch-vendored-2")
    }

    // MARK: - The pipeline

    func testTheNoteTrackIsWrittenIntoTheBundleAndDeclared() async throws {
        let work = tempDir("write")
        defer { try? FileManager.default.removeItem(at: work) }
        let library = work.appendingPathComponent("library", isDirectory: true)
        let source = try sourceWav(work)

        let producer = FakeProducer()
        producer.track = sampleTrack()

        let outcome = try await ImportOrchestrator.run(
            source: source,
            libraryRoot: library,
            decoder: WavSourceDecoder(),
            separator: fakeSeparator(scratch: work),
            encoder: FakeEncoder(),
            config: .init(title: "Test Hymn",
                          noteTrackProduction: { part, url in
                              try producer.produce(part, url)
                          }))

        // The file exists, under the V10 name.
        let notesURL = outcome.bundleURL.appendingPathComponent("notes/VOCALS.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: notesURL.path),
                      "the note track must be written into the bundle")

        // The manifest DECLARES it (C-2.1) — the app reads the declaration,
        // not the directory listing.
        let vocals = outcome.manifest.parts.first { $0.part == .vocals }
        XCTAssertEqual(vocals?.notesFile, "notes/VOCALS.json")
        // The per-part confidence is the MEAN of the track's confidences.
        XCTAssertEqual(vocals?.noteConfidence ?? 0, 0.6, accuracy: 1e-9)
        // C-2.1's bundle mean: over the parts that CARRY a track.
        XCTAssertEqual(outcome.manifest.confidenceSummary.meanNoteConfidence, 0.6, accuracy: 1e-9)

        // The published bundle still validates (V1–V15, including V10).
        let validation = BundleValidator.validate(bundleDirectory: outcome.bundleURL)
        XCTAssertTrue(validation.isValid, "violations: \(validation.violations)")

        // The written file parses as the contract NoteTrack and says which
        // part it belongs to.
        let data = try Data(contentsOf: notesURL)
        let track = try JSONDecoder().decode(NoteTrack.self, from: data)
        XCTAssertEqual(track.part, .vocals)
        XCTAssertEqual(track.notes.count, 2)
        XCTAssertEqual(track.engineVersion, "basicpitch-vendored-2")
    }

    func testTheAccompanimentIsNeverAskedForNotes() async throws {
        let work = tempDir("skip-instrumental")
        defer { try? FileManager.default.removeItem(at: work) }
        let library = work.appendingPathComponent("library", isDirectory: true)
        let source = try sourceWav(work)

        let producer = FakeProducer()
        producer.track = sampleTrack()

        _ = try await ImportOrchestrator.run(
            source: source,
            libraryRoot: library,
            decoder: WavSourceDecoder(),
            separator: fakeSeparator(scratch: work),
            encoder: FakeEncoder(),
            config: .init(title: "Test Hymn",
                          noteTrackProduction: { part, url in
                              try producer.produce(part, url)
                          }))

        XCTAssertEqual(producer.askedParts, [.vocals],
                       "only the singable part carries reference notes")
        XCTAssertFalse(NoteTrackAssembly.carriesReferenceNotes(.instrumental))
        XCTAssertFalse(NoteTrackAssembly.carriesReferenceNotes(.vp))
        XCTAssertTrue(NoteTrackAssembly.carriesReferenceNotes(.vocals))
        XCTAssertTrue(NoteTrackAssembly.carriesReferenceNotes(.t1))
    }

    func testAConformerThatProducesNothingLeavesTheBundleWithoutNoteTracks() async throws {
        let work = tempDir("no-track")
        defer { try? FileManager.default.removeItem(at: work) }
        let library = work.appendingPathComponent("library", isDirectory: true)
        let source = try sourceWav(work)

        let producer = FakeProducer()
        producer.track = nil

        let outcome = try await ImportOrchestrator.run(
            source: source,
            libraryRoot: library,
            decoder: WavSourceDecoder(),
            separator: fakeSeparator(scratch: work),
            encoder: FakeEncoder(),
            config: .init(title: "Test Hymn",
                          noteTrackProduction: { part, url in
                              try producer.produce(part, url)
                          }))

        // The bundle is published and VALID — it simply carries no notes
        // (the honest "the weights were not on this device" shape).
        XCTAssertTrue(FileManager.default.fileExists(atPath: outcome.bundleURL.path))
        let vocals = outcome.manifest.parts.first { $0.part == .vocals }
        XCTAssertNil(vocals?.notesFile)
        XCTAssertEqual(outcome.manifest.confidenceSummary.meanNoteConfidence, 0.0)
        let validation = BundleValidator.validate(bundleDirectory: outcome.bundleURL)
        XCTAssertTrue(validation.isValid, "violations: \(validation.violations)")
    }

    func testAFailingConformerFailsTheWholeImportAndPublishesNothing() async throws {
        let work = tempDir("fail")
        defer { try? FileManager.default.removeItem(at: work) }
        let library = work.appendingPathComponent("library", isDirectory: true)
        let source = try sourceWav(work)

        let producer = FakeProducer()
        producer.failure = EngineError.importFailed("the model is corrupt")

        do {
            _ = try await ImportOrchestrator.run(
                source: source,
                libraryRoot: library,
                decoder: WavSourceDecoder(),
                separator: fakeSeparator(scratch: work),
                encoder: FakeEncoder(),
                config: .init(title: "Test Hymn",
                              noteTrackProduction: { part, url in
                                  try producer.produce(part, url)
                              }))
            XCTFail("the import must fail when the conformer fails")
        } catch {
            // C-2.2: NO partial bundle, NO staging residue.
            let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: library.path)) ?? []
            XCTAssertTrue(leftovers.isEmpty, "nothing may be published: \(leftovers)")
        }
    }

    func testTheNoteTrackStepReportsProgressInsideTheAssemblingBand() async throws {
        let work = tempDir("progress")
        defer { try? FileManager.default.removeItem(at: work) }
        let library = work.appendingPathComponent("library", isDirectory: true)
        let source = try sourceWav(work)

        let producer = FakeProducer()
        producer.track = sampleTrack()

        let log = ProgressLog()
        let emitter = ImportProgressEmitter()
        emitter.setHandler { log.append($0) }

        _ = try await ImportOrchestrator.run(
            source: source,
            libraryRoot: library,
            decoder: WavSourceDecoder(),
            separator: fakeSeparator(scratch: work),
            encoder: FakeEncoder(),
            emitter: emitter,
            config: .init(title: "Test Hymn",
                          noteTrackProduction: { part, url in
                              try producer.produce(part, url)
                          }))

        // The note-track line is INSIDE the assembling band (C-8) and the
        // whole import stays monotonic (the human's #9 rule: a long step
        // shows movement, never a frozen bar).
        let reading = log.all.filter { ($0.detail ?? "").contains("reading the notes") }
        XCTAssertEqual(reading.count, 1)
        for entry in reading {
            XCTAssertEqual(entry.stage, .assembling)
            XCTAssertGreaterThanOrEqual(entry.fraction, 0.90)
            XCTAssertLessThanOrEqual(entry.fraction, 1.0)
        }
        for (a, b) in zip(log.all, log.all.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b.fraction, a.fraction,
                                        "progress must never decrease: \(a) → \(b)")
        }
        XCTAssertEqual(log.all.last?.fraction, 1.0)
    }

    // MARK: - The pure rules

    func testTheMeanIsOverThePartsThatCarryATrack() {
        let vocals = sampleTrack(part: .vocals, confidences: [1.0, 1.0])
        let t1 = sampleTrack(part: .t1, confidences: [0.0, 0.0])
        let tracks: [Part: NoteTrack] = [.vocals: vocals, .t1: t1]

        // Both carry tracks ⇒ the mean of their per-part means (1.0 and 0.0).
        XCTAssertEqual(NoteTrackAssembly.meanConfidence(
            tracks: tracks, over: [.vocals, .t1]), 0.5, accuracy: 1e-9)
        // Only one carries a track ⇒ that one's mean, NOT the two-part mean.
        XCTAssertEqual(NoteTrackAssembly.meanConfidence(
            tracks: tracks, over: [.vocals]), 1.0, accuracy: 1e-9)
        // None carries a track ⇒ 0.0 (C-2.1's documented "no tracks" value).
        XCTAssertEqual(NoteTrackAssembly.meanConfidence(
            tracks: tracks, over: [.instrumental]), 0.0, accuracy: 1e-9)
        XCTAssertEqual(NoteTrackAssembly.meanConfidence(tracks: [:], over: [.vocals]), 0.0)
    }

    func testThePerPartConfidenceIsTheMeanOfTheNotes() {
        XCTAssertEqual(NoteTrackAssembly.perPartConfidence(
            sampleTrack(confidences: [0.2, 0.4, 0.6])), 0.4, accuracy: 1e-9)
        // An EMPTY track has nothing to average — stated as 0.0, not as a
        // fabricated value.
        XCTAssertEqual(NoteTrackAssembly.perPartConfidence(sampleTrack(confidences: [])), 0.0)
    }

    func testTheNoteFileNameIsTheV10Name() {
        XCTAssertEqual(NoteTrackAssembly.relativePath(for: .vocals), "notes/VOCALS.json")
        XCTAssertEqual(NoteTrackAssembly.relativePath(for: .bass), "notes/BASS.json")
        XCTAssertEqual(NoteTrackAssembly.relativePath(for: .instrumental), "notes/INSTRUMENTAL.json")
    }
}