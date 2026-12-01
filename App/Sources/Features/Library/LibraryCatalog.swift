import Foundation
import EngineCore
import PitchLogic

// LibraryCatalog (X-006) — the M0 preview stub (App/Sources/PreviewStub, deleted)
// replaced by Paul's MockEngine + EngineCore validators. Deterministic,
// contract-valid bundles materialized OFF the main thread; validation verdicts
// come from the REAL V1–V13 validators, never from a self-consistent lie.
//
// The M2 real-import swap (J-201/J-202) keeps this row shape: manifest + disk
// truth + honest verdicts. Only the producer changes.
//
// L-617: the DEMO producer is GONE. The catalog no longer generates mock
// songs for the shipped library — it only ASSEMBLES the real imported
// bundles that BundleStore.scan() found, and validates what is on disk.

/// Validation verdict for one bundle file, displayed by the inspector.
struct BundleFileReport: Identifiable, Equatable {
    let fileName: String
    let violations: [ContractViolation]
    var id: String { fileName }
    var isValid: Bool { violations.isEmpty }
}

/// One Library row: an on-disk bundle + what the UI renders from it.
/// `noteTracks` load FROM DISK (the inspector shows reality, not the script).
struct LibrarySong: Identifiable {
    let manifest: SongManifest
    let noteTracks: [Part: NoteTrack]
    let unisonPairs: [UnisonPair]
    let reports: [BundleFileReport]
    /// J-202: non-nil for a REAL imported bundle (BundleStore disk truth) —
    /// delete/storage/provenance UI applies.
    let record: BundleRecord?
    /// J-202: bytes this bundle occupies on disk.
    let bytesOnDisk: Int64
    /// J-205/D-22: the manifest's `tuning_cents` when the bundle carries a
    /// VALID estimate (nil = no estimate — a v0-era manifest without one, or
    /// a v1.x manifest that fails V14/V15). The ENGINE's own rules decide
    /// (the swap seam's `SongManifest.validTuningCents`); callers treat nil
    /// as "no estimate yet".
    let tuningCents: Int?
    /// J-203: the bundle directory (stems live here) — nil only for failed
    /// rows with nothing playable.
    let bundleDirectory: URL?

    var id: String { manifest.id }
    var allReportsValid: Bool { reports.allSatisfy(\.isValid) }
    /// Real imported song (deletable, storage-counted) vs demo catalog row.
    var isImported: Bool { record != nil }
    /// J-202/J-205: does this bundle carry note tracks at all? C-2.1 defines
    /// `meanNoteConfidence` as 0.0 when there are none (the M2 two-stem
    /// bundles carry none — M3+ adds them), so the UI must NOT render that
    /// 0.0 as a "0% low confidence" warning (D-12 honesty).
    var hasNoteTracks: Bool { ManifestContents.hasNoteTracks(in: manifest) }
}

enum LibraryCatalog {

    // MARK: - Catalog assembly (call OFF main; CPU + tmp-file I/O only)
    //
    // L-617 (the human's list): THE DEMO CATALOG IS GONE. This used to
    // generate four deterministic MockEngine bundles (perfect / breathy /
    // vibrato / tampered) and the library merged them into EVERY load, so
    // the tab was never empty and the human's own songs were mixed with
    // songs they had never imported (and could not delete). The generators
    // are REMOVED, not merely unused — a demo row cannot creep back in
    // silently.
    //
    // The MockEngine itself is untouched: it is the ENGINE-lanes' test
    // fixture (EngineCoreTests) and the mock import engine's source. Only
    // the shipped library's demo ROWS are gone.

    // MARK: - One song: materialize → read back → validate

    /// J-202: assemble a LibrarySong from a REAL imported bundle directory
    /// (BundleStore.scan() record). Disk-truth validation — the inspector
    /// shows what is really on disk.
    /// `scan()` guarantees a parseable song.json, but a vanished/corrupted
    /// bundle between scan and read still renders as a failed row, not a crash.
    static func importedSong(at dir: URL, record: BundleRecord, bytesOnDisk: Int64) -> LibrarySong {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("song.json")),
              let manifest = try? JSONDecoder().decode(SongManifest.self, from: data) else {
            return failedSong(id: record.id, error: BundleStoreError.bundleIncomplete(record.id),
                              record: record, bytesOnDisk: bytesOnDisk)
        }
        // J-205: the manifest's tuning estimate (D-22). SWAP SEAM #1: the
        // lane-local ManifestV1 decoder is GONE — the ENGINE's manifest model
        // + validator are the single source of truth (one semantic, never
        // two). `validTuningCents` is nil for a v0-era manifest with no
        // estimate and for a v1.x manifest that fails V14/V15; an invalid
        // estimate is never clamped into a plausible-looking number (D-12).
        let tuning = manifest.validTuningCents
        return assemble(manifest: manifest, in: dir,
                        record: record, bytesOnDisk: bytesOnDisk,
                        tuningCents: tuning)
    }

    /// Reads song.json + notes/* + pitch/* FROM DISK and validates each with
    /// EngineCore validators (per-file reports) plus the file-level bundle pass
    /// (V1/V2/V3 stem reality/V10). This is the honesty layer: disk truth.
    private static func assemble(manifest: SongManifest, in dir: URL,
                                 record: BundleRecord? = nil, bytesOnDisk: Int64 = 0,
                                 tuningCents: Int? = nil) -> LibrarySong {
        var reports: [BundleFileReport] = []
        var tracks: [Part: NoteTrack] = [:]

        // song.json (V1 parse + V3 declared policy/V4/V5/V6/V9-conf).
        let manifestReport: BundleFileReport
        if let data = try? Data(contentsOf: dir.appendingPathComponent("song.json")),
           let decoded = try? JSONDecoder().decode(SongManifest.self, from: data) {
            manifestReport = BundleFileReport(
                fileName: "song.json",
                violations: BundleValidator.validate(manifest: decoded).violations)
        } else {
            manifestReport = BundleFileReport(
                fileName: "song.json",
                violations: [ContractViolation("V1", "song.json missing or does not parse as SongManifest")])
        }
        reports.append(manifestReport)

        for p in manifest.parts {
            // Stem existence (V2) reported per declared stem file.
            let stemURL = dir.appendingPathComponent(p.stemFile)
            reports.append(BundleFileReport(
                fileName: p.stemFile,
                violations: FileManager.default.fileExists(atPath: stemURL.path)
                    ? []
                    : [ContractViolation("V2", "stemFile \(p.stemFile) does not exist in bundle")]))

            // notes/<PART>.json (V7–V10 from disk). notesFile is OPTIONAL since
            // contract v1.0 (C-2.1: M2 two-stem manifests omit it) — a part that
            // declares none is not a violation; only a DECLARED file that is
            // missing/unparseable fails. The local Optional normalization
            // compiles against both the pre-v1.0 PartInfo (required) and the
            // v1.0 PartInfo (String?) — nil path tested at the EngineCore swap.
            let notesFile: String? = p.notesFile
            if let notesFile = notesFile {
                let notesURL = dir.appendingPathComponent(notesFile)
                if let data = try? Data(contentsOf: notesURL),
                   let track = try? JSONDecoder().decode(NoteTrack.self, from: data) {
                    tracks[p.part] = track
                    reports.append(BundleFileReport(
                        fileName: notesFile,
                        violations: BundleValidator.validate(noteTrack: track).violations))
                } else {
                    reports.append(BundleFileReport(
                        fileName: notesFile,
                        violations: [ContractViolation("V1", "notes file missing or does not parse as NoteTrack")]))
                }
            }

            // pitch/<PART>.json — optional file (C-2); validated when present.
            if let pitchFile = p.pitchFile {
                let pitchURL = dir.appendingPathComponent(pitchFile)
                if let data = try? Data(contentsOf: pitchURL),
                   let frames = try? JSONDecoder().decode(PitchFramesFile.self, from: data) {
                    reports.append(BundleFileReport(
                        fileName: pitchFile,
                        violations: BundleValidator.validate(pitchFrames: frames).violations))
                } else {
                    reports.append(BundleFileReport(
                        fileName: pitchFile,
                        violations: [ContractViolation("V1", "pitch file missing or does not parse as PitchFrames")]))
                }
            }
        }

        // File-level pass (stem reality channels, filename conventions). Its
        // violations are folded into the manifest report — the bundle-level
        // check is about the whole directory.
        let bundleResult = BundleValidator.validate(bundleDirectory: dir)
        let bundleOnly = bundleResult.violations.filter { v in
            !reports.contains { report in report.violations.contains(v) }
        }
        if !bundleOnly.isEmpty {
            reports[0] = BundleFileReport(
                fileName: "song.json",
                violations: manifestReport.violations + bundleOnly)
        }

        return LibrarySong(
            manifest: manifest,
            noteTracks: tracks,
            unisonPairs: UnisonDetector.pairs(in: tracks),
            reports: reports,
            record: record,
            bytesOnDisk: bytesOnDisk,
            tuningCents: tuningCents,
            bundleDirectory: dir)
    }

    /// Materialization itself failed — one red report row, no crash.
    /// The reason is IN the report's violation text (the row says exactly why
    /// the bundle could not be read), so nothing is lost by dropping the old
    /// demo caption.
    private static func failedSong(id: String, error: Error,
                                   record: BundleRecord? = nil, bytesOnDisk: Int64 = 0,
                                   tuningCents: Int? = nil,
                                   bundleDirectory: URL? = nil) -> LibrarySong {
        let manifest = SongManifest(
            engineVersion: "unavailable",
            id: id,
            title: "Bundle failed to load",
            sourceHash: SourceHash(hex: String(repeating: "0", count: 64)),
            duration_s: 1.0,
            hasInstrumental: false,
            parts: [],
            confidenceSummary: ConfidenceSummary(meanNoteConfidence: 0.0))
        return LibrarySong(
            manifest: manifest,
            noteTracks: [:],
            unisonPairs: [],
            reports: [BundleFileReport(
                fileName: "bundle",
                violations: [ContractViolation("V1", "load error: \(error)")])],
            record: record,
            bytesOnDisk: bytesOnDisk,
            tuningCents: tuningCents,
            bundleDirectory: bundleDirectory)
    }
}
