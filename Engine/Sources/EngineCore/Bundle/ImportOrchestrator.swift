import Foundation

// P-202 L4 · The REAL import path (C-8 stages + C-2.2 atomic publish).
//
//   decoding   → ImportPipeline (source hash + decode/normalize + tuning estimate)
//   separating → the chunked separation engine (P-202 driver inside DemucsEngine)
//   assembling → THE PER-VOICE SPLIT (L-620, only when the user chose a voice
//                set) + stem encode (ALAC) + NOTE TRACKS (L-613) + song.json
//                + publish
//
// ALL-OR-NOTHING: any failure, cancellation or throw removes the bundle
// staging directory, the staged mix and the separator's scratch stems — a
// cancelled import leaves NO partial bundle (C-2.2) and NO residue (C-8).
//
// Progress (C-8) is GLOBAL and MONOTONIC across the three stages:
//
//   decoding   → [0.00, 0.05]
//   separating → [0.05, 0.90]   (the SEPARATOR owns this band — DemucsEngine's
//                                driver band is already (0.05, 0.90); the
//                                orchestrator forwards it unchanged)
//   assembling → [0.90, 1.00]   (the mixed shape's note lines run [0.90, 0.96]
//                                as before; a per-voice set's split runs
//                                [0.90, 0.93) and its note lines [0.93, 0.96);
//                                1.0 only AFTER the publish rename)
//
// The seams keep EngineCore portable (Linux-testable): the real conformers
// (ALAC encoder = P-204, the chunked separator = DemucsEngine, the posterior
// = the basic-pitch bridge) live in the Apple-side packages.

/// The result of a published import (C-9: the bundle id is the fact the app
/// needs — it is only known AFTER the atomic publish).
public struct ImportOutcome: Sendable {
    /// Bundle id == the published bundle directory name (C-2 / C-9 rule 4).
    public let bundleID: String
    /// The published bundle directory.
    public let bundleURL: URL
    /// The manifest as written into `song.json`.
    public let manifest: SongManifest
    /// L-620: what the import did with the voices — `.notRequested` for the
    /// mixed set (the one vocal track), `.split` with the facts the done
    /// screen reports, or `.unavailable` with the reason the bundle is the
    /// mixed shape instead.
    public let voiceSplit: VoiceSplitOutcome

    public init(bundleID: String, bundleURL: URL, manifest: SongManifest,
                voiceSplit: VoiceSplitOutcome = .notRequested) {
        self.bundleID = bundleID
        self.bundleURL = bundleURL
        self.manifest = manifest
        self.voiceSplit = voiceSplit
    }
}

/// Encodes one staged stem into the bundle. The APP conformer writes ALAC
/// (`.m4a`, AVFoundation native — P-204); the Linux test conformer writes a
/// byte marker. The returned channel count is what actually landed on disk —
/// the orchestrator checks it against the D-8 policy (voice MONO,
/// INSTRUMENTAL STEREO) and writes THAT into `song.json` (V3).
public protocol StemEncoding: Sendable {
    /// Encodes `source` into `destination`; returns the channel count written
    /// (1 = mono, 2 = stereo).
    func encodeStem(source: URL, destination: URL, part: Part) throws -> Int
}

/// One separation run's output: the staged stems plus the cleanup the
/// SEPARATOR owns (its scratch directory). The orchestrator calls `cleanup`
/// exactly once — after the stems are encoded, or after a failure.
public struct SeparationOutput: Sendable {
    public let stems: [Part: URL]
    public let cleanup: @Sendable () -> Void

    public init(stems: [Part: URL], cleanup: @escaping @Sendable () -> Void) {
        self.stems = stems
        self.cleanup = cleanup
    }
}

public enum ImportOrchestrator {

    /// The separation seam. The closure receives the staged mix and a progress
    /// sink; it MUST report fractions inside the GLOBAL separating band
    /// [0.05, 0.90] (the seam contract — DemucsEngine's driver band is
    /// exactly that) and MUST return stems the caller may delete after use.
    /// NOTE: Swift forbids `@escaping` on a typealias; engines that STORE a
    /// SeparationRun declare `@escaping` at the storage/parameter site
    /// (SongBundleImportEngine does).
    public typealias SeparationRun = @Sendable (
        DecodedAudio,
        @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> SeparationOutput

    /// D-9 presence decision: `true` ⇒ the source has accompaniment and the
    /// INSTRUMENTAL stem ships; `false` ⇒ acapella (no INSTRUMENTAL stem, no
    /// INSTRUMENTAL entry in `parts[]` — V15). The argument is the SEPARATOR's
    /// staged instrumental stem (the PCM WAV, NOT the encoded file) so the
    /// decision can be measured portably (P-205's RMS heuristic). P-205
    /// replaces the default with the measured near-silent heuristic.
    public typealias InstrumentalPresence = @Sendable (URL?) throws -> Bool

    /// L-613 · The NOTE-TRACK seam: produce `part`'s contract NoteTrack from
    /// the SEPARATOR's staged stem (the PCM WAV, song-aligned), or nil when
    /// this part carries no note track.
    ///
    /// Returning nil is the HONEST "skip" (the two-stem bundle's INSTRUMENTAL
    /// is not a singable part; the basic-pitch weights absent from this
    /// device is the other). THROWING is the honest "this import cannot
    /// produce the track it promised" — a corrupt model, an unreadable stem —
    /// and it fails the whole import, exactly as a separation failure does
    /// (C-2.2 is all-or-nothing; a published bundle must never claim a
    /// `notesFile` it does not contain).
    ///
    /// The conformer lives in the APP target (the vendored basic-pitch C++
    /// bridge + the SPM ORT 1.24.2 pod are Apple-only — D-39). EngineCore
    /// stays dependency-free, so the whole orchestration is Linux-testable
    /// with a fake conformer. It is ASYNC (the C-8 precedent: the seam may
    /// block for minutes on model load + inference, and it must not run on
    /// the caller's cooperative thread).
    public typealias NoteTrackProduction = @Sendable (Part, URL) async throws -> NoteTrack?

    /// L-620 · The POSTERIOR seam: the model's multi-f0 posterior over the
    /// SEPARATOR's staged VOCALS stem (the PCM WAV, song-aligned) — the ONE
    /// inference the per-voice split is built from (every voice's note track
    /// is assigned from it, and the stems are masked by those tracks).
    ///
    /// Returning nil is the honest "no posterior on this device" (the
    /// basic-pitch weights absent): a per-voice import then falls back to the
    /// mixed shape and SAYS so (`VoiceSplitUnavailableReason.noPosterior`).
    /// THROWING is a real failure — and the split, a best-effort step (D-63
    /// §4), falls back to the mixed shape carrying the message rather than
    /// failing an import that would otherwise have succeeded. A cancelled
    /// import is NEVER a fallback: the `CancellationError` propagates.
    public typealias PosteriorProduction = @Sendable (URL) async throws -> VoicePosterior?

    public struct Config: Sendable {
        public var title: String
        /// nil ⇒ estimate from the staged mix (D-22, P-207); a value ⇒
        /// explicit override (J-205 UI override).
        public var tuningCents: Int?
        public var engineVersion: String
        public var hasher: SourceHashing?
        public var instrumentalPresence: InstrumentalPresence
        /// L-613: the note-track conformer. nil ⇒ NO note tracks are written
        /// (the M2 two-stem shape the app shipped before this seam, and what
        /// a conformerless test uses).
        public var noteTrackProduction: NoteTrackProduction?
        /// L-620: the user's voice set — THEIR choice, never a detection (D-63
        /// §3). `.mixed` (the default) is the one-vocal-track shape as before;
        /// a per-voice set asks for the split.
        public var voiceSet: VoiceSetPreset
        /// L-620: the posterior conformer. nil ⇒ a per-voice set cannot run
        /// and the import falls back to the mixed shape (and says so).
        public var posteriorProduction: PosteriorProduction?

        public init(title: String = "",
                    tuningCents: Int? = nil,
                    engineVersion: String = ImportPipeline.engineVersion,
                    hasher: SourceHashing? = nil,
                    instrumentalPresence: @escaping InstrumentalPresence = { _ in true },
                    noteTrackProduction: NoteTrackProduction? = nil,
                    voiceSet: VoiceSetPreset = .mixed,
                    posteriorProduction: PosteriorProduction? = nil) {
            self.title = title
            self.tuningCents = tuningCents
            self.engineVersion = engineVersion
            self.hasher = hasher
            self.instrumentalPresence = instrumentalPresence
            self.noteTrackProduction = noteTrackProduction
            self.voiceSet = voiceSet
            self.posteriorProduction = posteriorProduction
        }
    }

    /// Runs the whole import and publishes the bundle.
    ///
    /// - Throws: `CancellationError` when the surrounding task is cancelled
    ///   (the staging directory is removed first — no partial bundle);
    ///   `EngineError.*` for decode/separation/assembly failures — same
    ///   cleanup guarantee.
    public static func run(source: URL,
                           libraryRoot: URL,
                           decoder: AudioDecoding,
                           separator: SeparationRun,
                           encoder: StemEncoding,
                           emitter: ImportProgressEmitter? = nil,
                           config: Config = Config()) async throws -> ImportOutcome {
        let fm = FileManager.default
        // The global emitter is the monotonic anchor for the whole import.
        // `beginImport()` resets its baseline so a second import in the same
        // process does not start clamped at the previous import's 1.0.
        let global = emitter ?? ImportProgressEmitter()
        global.beginImport()

        // The decode stage occupies the global [0, 0.05] band; ImportPipeline
        // reports its own [0, 1] decode fraction, which is mapped down here.
        let decodeEmitter = ImportProgressEmitter()
        decodeEmitter.setHandler { p in
            global.emit(ImportProgress(stage: .decoding,
                                       fraction: ImportOrchestrator.decodeBand.high * p.fraction,
                                       detail: p.detail))
        }

        // Scratch space for the staged mix (never inside the bundle).
        let workDir = fm.temporaryDirectory
            .appendingPathComponent("pitchnotes-import-\(UUID().uuidString)", isDirectory: true)

        var staging: BundleStaging?
        var separation: SeparationOutput?

        do {
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)

            // MARK: 1 · decoding (hash + decode/normalize + tuning estimate)
            try Task.checkCancellation()
            let decoded = try await ImportPipeline.run(
                source: source,
                title: config.title,
                workDir: workDir,
                hasher: config.hasher,
                decoder: decoder,
                emitter: decodeEmitter,
                tuningCents: config.tuningCents)

            // MARK: 2 · separating (chunked; the separator owns the band)
            try Task.checkCancellation()
            let out = try await separator(decoded.mix) { p in
                global.emit(p)
            }
            separation = out

            // MARK: 3 · assembling (encode stems → song.json → publish)
            global.emit(ImportProgress(stage: .assembling, fraction: 0.90,
                                       detail: "assembling bundle"))

            let stage = try BundleStaging(libraryRoot: libraryRoot,
                                          bundleID: decoded.manifest.id)
            staging = stage
            try stage.create()

            // MARK: 3a · the per-voice split (L-620)
            //
            // Only when the user chose a per-voice set; the mixed set never
            // reaches the split and behaves exactly as before. On success the
            // voice stems REPLACE the staged VOCALS stem (the encoder below
            // sees one stem per voice — no second encode path); on a
            // fallback `stems` is untouched and the bundle is the mixed shape.
            var stems = out.stems
            var presetTracks: [Part: NoteTrack] = [:]
            let voiceSplit: VoiceSplitOutcome
            if config.voiceSet.isPerVoice {
                let split = try await splitVoices(stems: stems,
                                                  duration: decoded.manifest.duration_s,
                                                  config: config,
                                                  workDir: workDir,
                                                  global: global)
                stems = split.stems
                presetTracks = split.tracks
                voiceSplit = split.outcome
            } else {
                voiceSplit = .notRequested
            }

            var partInfos: [PartInfo] = []
            var instrumentalSource: URL?
            // Deterministic order (C-1 sortOrder) → byte-identical manifests.
            for part in stems.keys.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                try Task.checkCancellation()
                guard let stemURL = stems[part] else { continue }
                let relative = "stems/\(part.rawValue).m4a"
                let destination = stage.stagingURL.appendingPathComponent(relative)
                let channels = try encoder.encodeStem(source: stemURL,
                                                      destination: destination,
                                                      part: part)
                // D-8: voice stems MONO, INSTRUMENTAL STEREO.
                let expected = (part == .instrumental) ? 2 : 1
                guard channels == expected else {
                    throw EngineError.contractViolation(
                        "stem \(part.rawValue) encoded with \(channels) channel(s); D-8 requires \(expected)")
                }
                partInfos.append(PartInfo(part: part, stemFile: relative,
                                          channels: channels, noteConfidence: 0.0))
                if part == .instrumental { instrumentalSource = stemURL }
            }
            guard !partInfos.isEmpty else {
                throw EngineError.contractViolation(
                    "separation produced no stems — nothing to assemble")
            }

            // D-9 / V15: acapella ⇒ no INSTRUMENTAL stem AND no INSTRUMENTAL
            // entry in parts[]. The decision is measured on the SEPARATOR's
            // staged stem (portable RMS — P-205).
            var hasInstrumental = try config.instrumentalPresence(instrumentalSource)
            // V15 IS ENFORCED HERE, NOT ONLY BY THE VALIDATOR: a manifest that
            // says `hasInstrumental = true` while carrying NO instrumental
            // stem is a contradiction the validator rejects — the import would
            // fail on a bundle the ENGINE itself produced. A separator that
            // produced no instrumental stem HAS no accompaniment (the
            // heuristic measures a stem; with no stem there is nothing to
            // measure) — which is exactly the BYPASS's shape (L-611: the
            // source is imported as-is, as ONE vocal track).
            if !partInfos.contains(where: { $0.part == .instrumental }) {
                hasInstrumental = false
            }
            if !hasInstrumental {
                if let instrumentalPart = partInfos.first(where: { $0.part == .instrumental }) {
                    try? fm.removeItem(at: stage.stagingURL.appendingPathComponent(instrumentalPart.stemFile))
                }
                partInfos.removeAll { $0.part == .instrumental }
            }

            // MARK: 3b · the note tracks (L-613; the per-voice tracks, L-620)
            //
            // Runs INSIDE the C-8 assembling band (0.90 … 1.0): the fraction
            // advances monotonically from 0.90 to 0.96 across the parts and
            // the detail line names the part being read, so a 3-minute
            // transcription shows a MOVING bar with an honest line instead of
            // a frozen one (the human's #9 rule, inside the contract's own
            // banding — no new band is invented).
            //
            // WHEN THE SPLIT RAN, its tracks are WRITTEN, not re-read: every
            // voice's track already exists (assigned from the ONE posterior
            // inference), so the loop writes those and asks the note-track
            // seam for nothing — one inference per import, in every path. The
            // lines then say "writing the notes for …" (the honest verb: the
            // notes are already read) and sit above the split's band, in
            // [0.93, 0.96). Only a part WITHOUT a preset track — the mixed
            // VOCALS lane, or a fallback — goes through `production`, exactly
            // as before.
            //
            // Order: deterministic (C-1 sortOrder) so two runs of the same
            // import produce byte-identical bundles.
            var noteTracks: [Part: NoteTrack] = [:]
            let perVoice = config.voiceSet.isPerVoice
            if config.noteTrackProduction != nil || !presetTracks.isEmpty {
                // Only the parts that CARRY reference notes are asked for
                // (the accompaniment and the vocal percussion do not — see
                // `NoteTrackAssembly.carriesReferenceNotes`). The progress
                // line must never name a part that is not being read.
                let transcribable = partInfos
                    .filter { NoteTrackAssembly.carriesReferenceNotes($0.part) }
                    .sorted { $0.part.sortOrder < $1.part.sortOrder }
                for (index, info) in transcribable.enumerated() {
                    try Task.checkCancellation()
                    let fraction = noteTrackFraction(index: index,
                                                     count: transcribable.count,
                                                     perVoice: perVoice)
                    if let track = presetTracks[info.part] {
                        global.emit(ImportProgress(
                            stage: .assembling, fraction: fraction,
                            detail: "writing the notes for \(info.part.rawValue)"))
                        try declareNoteTrack(track, for: info.part, in: stage,
                                             partInfos: &partInfos, noteTracks: &noteTracks)
                        continue
                    }
                    // The staged stem, song-aligned (the separation never
                    // shifts the timeline) — cancelled/failed imports remove
                    // the staging directory, so no partial note file ever
                    // survives (C-2.2).
                    guard let production = config.noteTrackProduction,
                          let stemURL = stems[info.part] else { continue }
                    global.emit(ImportProgress(
                        stage: .assembling, fraction: fraction,
                        detail: "reading the notes for \(info.part.rawValue)"))
                    if let track = try await production(info.part, stemURL) {
                        try declareNoteTrack(track, for: info.part, in: stage,
                                             partInfos: &partInfos, noteTracks: &noteTracks)
                    }
                }
            }

            let manifest = SongManifest(
                contractVersion: SongManifest.currentContractVersion,
                engineVersion: config.engineVersion,
                id: decoded.manifest.id,
                title: config.title,
                sourceHash: decoded.manifest.sourceHash,
                duration_s: decoded.manifest.duration_s,
                sampleRate: DecodePolicy.targetSampleRate,
                channels: decoded.manifest.channels,
                tuning_cents: decoded.manifest.tuning_cents,
                hasInstrumental: hasInstrumental,
                parts: partInfos,
                confidenceSummary: ConfidenceSummary(
                    meanNoteConfidence: NoteTrackAssembly.meanConfidence(
                        tracks: noteTracks, over: partInfos.map(\.part))))

            // The completion marker is written LAST (C-2.2 consumer rule: a
            // bundle is complete IFF it contains a parseable song.json).
            let encoderJSON = JSONEncoder()
            encoderJSON.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoderJSON.encode(manifest)
                .write(to: stage.stagingURL.appendingPathComponent("song.json"))

            // Validate BEFORE the publish: an invalid bundle must never become
            // visible under its final name.
            let validation = BundleValidator.validate(bundleDirectory: stage.stagingURL)
            guard validation.isValid else {
                throw EngineError.contractViolation(
                    "assembled bundle violates the contract: \(validation.violations)")
            }

            try Task.checkCancellation()
            try stage.publish()
            // C-8: 1.0 only at completion — after the rename.
            global.emit(ImportProgress(stage: .assembling, fraction: 1.0,
                                       detail: "bundle published"))

            // Success: the scratch space and the separator's stems are gone.
            _ = removeIfPresent(workDir)
            out.cleanup()
            return ImportOutcome(bundleID: manifest.id,
                                  bundleURL: stage.publishedURL,
                                  manifest: manifest,
                                  voiceSplit: voiceSplit)
        } catch {
            // C-2.2 / C-8: NO partial bundle, NO residue — and the ORIGINAL
            // error is what the caller sees (P-204: a failed import must
            // surface the REAL failure; a cleanup problem is APPENDED to its
            // message, never substituted for it).
            var notes: [String] = []
            staging?.discard()
            separation?.cleanup()
            if let note = removeIfPresent(workDir) { notes.append(note) }
            throw preserving(error, cleanupNotes: notes)
        }
    }

    /// Removes a path if it exists; NEVER throws.
    ///
    /// A cleanup failure must never mask the error that caused the cleanup,
    /// so the failure is RETURNED as a message instead of thrown. A missing
    /// path is not a failure at all (the removal is idempotent).
    @discardableResult
    static func removeIfPresent(_ url: URL) -> String? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return nil }
        do {
            try fm.removeItem(at: url)
            return nil
        } catch {
            return "could not remove \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    /// The original error with the cleanup notes APPENDED — the error's TYPE
    /// and message are preserved (a cleanup problem never replaces the real
    /// failure).
    static func preserving(_ error: Error, cleanupNotes: [String]) -> Error {
        guard !cleanupNotes.isEmpty else { return error }
        let suffix = " [cleanup: " + cleanupNotes.joined(separator: "; ") + "]"
        guard let engineError = error as? EngineError else { return error }
        switch engineError {
        case .importFailed(let text): return EngineError.importFailed(text + suffix)
        case .unsupportedFormat(let text): return EngineError.unsupportedFormat(text + suffix)
        case .separationFailed(let text): return EngineError.separationFailed(text + suffix)
        case .modelMissing(let text): return EngineError.modelMissing(text + suffix)
        case .contractViolation(let text): return EngineError.contractViolation(text + suffix)
        }
    }

    // MARK: - The per-voice split (L-620)

    /// L-620 · Runs the per-voice split for a per-voice voice set.
    ///
    /// This NEVER throws for a split that cannot run: that is the mixed shape
    /// (`stems` untouched, no preset tracks) plus the REASON, and the caller
    /// publishes the fallback and says so. Only a cancellation propagates —
    /// a cancelled import must not quietly become a finished mixed import.
    private static func splitVoices(stems: [Part: URL],
                                    duration: Double,
                                    config: Config,
                                    workDir: URL,
                                    global: ImportProgressEmitter) async throws
        -> (stems: [Part: URL], tracks: [Part: NoteTrack], outcome: VoiceSplitOutcome) {
        guard let vocalsStem = stems[.vocals] else {
            return (stems, [:], .unavailable(.noVocalStem))
        }
        guard let posteriorProduction = config.posteriorProduction else {
            return (stems, [:], .unavailable(.noPosterior))
        }
        let count = config.voiceSet.parts.count
        let splitting = "splitting the vocal track into \(count) voices"

        // 1 · the posterior. Its failure is reported AS the posterior's.
        let posterior: VoicePosterior
        do {
            global.emit(ImportProgress(stage: .assembling, fraction: ProgressBand.voiceSplitLow,
                                       detail: "reading the voices in the vocal track"))
            try Task.checkCancellation()
            let produced = try await posteriorProduction(vocalsStem)
            try Task.checkCancellation()
            guard let produced else {
                return (stems, [:], .unavailable(.noPosterior))
            }
            guard produced.isValid else {
                return (stems, [:], .unavailable(.posteriorFailed(produced.invalidDescription)))
            }
            posterior = produced
        } catch {
            // A cancelled import is NEVER a fallback — whatever face the
            // cancellation wears (a seam that rethrows it as its own error is
            // still a cancelled import).
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            return (stems, [:], .unavailable(.posteriorFailed(failureMessage(error))))
        }

        // 2 · the split itself.
        do {
            global.emit(ImportProgress(stage: .assembling, fraction: ProgressBand.voiceSplitLow,
                                       detail: splitting))
            // The isolation's own progress, inside the split's slice of the
            // assembling band; the same checkpoint is where a cancellation
            // lands.
            let checkpoint: PitchTrackedIsolation.Checkpoint = { frame, frameCount in
                try Task.checkCancellation()
                let done = frameCount > 0 ? Double(frame) / Double(frameCount) : 1
                let span = ProgressBand.voiceSplitHigh - ProgressBand.voiceSplitLow
                global.emit(ImportProgress(
                    stage: .assembling,
                    fraction: ProgressBand.voiceSplitLow + span * done,
                    detail: splitting))
            }
            guard let output = try await VoiceSplitAssembly.run(posterior: posterior,
                                                                voiceSet: config.voiceSet,
                                                                vocalsStem: vocalsStem,
                                                                duration: duration,
                                                                workDir: workDir,
                                                                checkpoint: checkpoint) else {
                return (stems, [:], .unavailable(.noNotesFound))
            }
            var splitStems = stems
            splitStems.removeValue(forKey: .vocals)
            for (part, url) in output.stems { splitStems[part] = url }
            return (splitStems, output.tracks, .split(output.summary))
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            return (stems, [:], .unavailable(.splitFailed(failureMessage(error))))
        }
    }

    /// Writes one part's note track into the staging bundle and declares it
    /// in the part's `PartInfo` (V10: `notes/<PART>.json`).
    ///
    /// Cancelled/failed imports remove the staging directory, so no partial
    /// note file ever survives (C-2.2).
    private static func declareNoteTrack(_ track: NoteTrack,
                                         for part: Part,
                                         in stage: BundleStaging,
                                         partInfos: inout [PartInfo],
                                         noteTracks: inout [Part: NoteTrack]) throws {
        let relative = NoteTrackAssembly.relativePath(for: part)
        let notesURL = stage.stagingURL.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: notesURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let trackJSON = JSONEncoder()
        trackJSON.outputFormatting = [.sortedKeys, .prettyPrinted]
        try trackJSON.encode(track).write(to: notesURL)
        noteTracks[part] = track
        if let at = partInfos.firstIndex(where: { $0.part == part }) {
            partInfos[at].notesFile = relative
            partInfos[at].noteConfidence = NoteTrackAssembly.perPartConfidence(track)
        }
    }

    /// The note-track step's fraction for part `index` of `count`. The mixed
    /// shape's band is [0.90, 0.96] exactly as before L-620; a per-voice
    /// set's note lines sit above the split's slice, in [0.93, 0.96).
    static func noteTrackFraction(index: Int, count: Int, perVoice: Bool) -> Double {
        let low = perVoice ? ProgressBand.voiceSplitHigh : ProgressBand.assemblingLow
        let span = perVoice ? ProgressBand.perVoiceNoteSpan : 0.06
        return low + span * Double(index) / Double(max(count, 1))
    }

    /// An engine error's own message; anything else, its name.
    static func failureMessage(_ error: Error) -> String {
        if let engineError = error as? EngineError {
            switch engineError {
            case .importFailed(let text): return text
            case .unsupportedFormat(let text): return text
            case .separationFailed(let text): return text
            case .modelMissing(let text): return text
            case .contractViolation(let text): return text
            }
        }
        return String(describing: error)
    }

    /// Global progress bands (C-8). The separating band is owned by the
    /// separator (DemucsEngine's driver band is (0.05, 0.90)).
    enum ProgressBand {
        static let decodeLow: Double = 0.00
        static let decodeHigh: Double = 0.05
        static let separatingLow: Double = 0.05
        static let separatingHigh: Double = 0.90
        static let assemblingLow: Double = 0.90
        static let assemblingHigh: Double = 1.00
        // L-620 · the per-voice split's slice of the assembling band (a
        // per-voice set only): the isolation runs in [0.90, voiceSplitHigh)
        // and the per-voice note lines in [voiceSplitHigh, 0.96).
        static let voiceSplitLow: Double = 0.90
        static let voiceSplitHigh: Double = 0.93
        static let perVoiceNoteSpan: Double = 0.03
    }

    /// The decode band, exposed for the mapping above (kept in one place so
    /// the orchestrator and its tests cannot drift apart).
    static var decodeBand: (low: Double, high: Double) {
        (ProgressBand.decodeLow, ProgressBand.decodeHigh)
    }
}
