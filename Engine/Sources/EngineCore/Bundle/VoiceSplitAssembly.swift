import Foundation

// L-620 · The per-voice SPLIT's assembly — the bridge between one posterior
// and a bundle's worth of voice stems.
//
// WHAT IT DOES, in order:
//   1. the per-part note tracks — P-303's assignment over the posterior, the
//      code that already exists and is tested (`VoiceTrackAssembly`);
//   2. the stems — `PitchTrackedIsolation`, masked by THOSE tracks (the piano
//      roll is the mask's plan: what the notes say is what the stem keeps);
//   3. each stem written as a PCM WAV under the import's scratch directory.
//      The orchestrator's encoder turns them into ALAC like any other staged
//      stem, and the scratch directory goes away with the import — there is
//      no new cleanup path to get wrong.
//
// IT RETURNS NIL when no voice of the set has a note. A split with nothing to
// split by is not a split: with an empty plan every lane would be the whole
// mix at the unvoiced floor. The caller falls back to the VOCALS shape.
//
// THE HONESTY (AGENTS §11): a stem made here is a best-effort separation with
// audible bleed. The numbers that say how good it is are the synthetic-voice
// measurements in `PitchTrackedIsolationTests`; nothing here measures real
// audio, and nothing is device-verified (D-51 §5).

/// The per-voice split's assembly (L-620).
public enum VoiceSplitAssembly {

    /// What one run produced.
    public struct Output: Sendable {
        /// The staged voice stems — one PCM WAV per voice, mono, at the vocal
        /// stem's sample rate, song-aligned.
        public let stems: [Part: URL]
        /// The per-part note tracks the stems were masked by — the same
        /// tracks the bundle's `notes/<PART>.json` carry.
        public let tracks: [Part: NoteTrack]
        /// The facts for the done screen.
        public let summary: VoiceSplitSummary

        public init(stems: [Part: URL], tracks: [Part: NoteTrack], summary: VoiceSplitSummary) {
            self.stems = stems
            self.tracks = tracks
            self.summary = summary
        }
    }

    public enum AssemblyError: Error, Equatable, Sendable {
        /// The posterior is not `frameCount` rows of 88 bins.
        case malformedPosterior(frameCount: Int, valueCount: Int)
    }

    /// The directory, under the import's scratch, the staged stems go to.
    public static let scratchName = "voice-split"

    /// Assign the posterior to the voice set and split the vocal stem by the
    /// tracks that come out.
    ///
    /// - Parameters:
    ///   - posterior: the model's multi-f0 posterior over `vocalsStem`.
    ///   - voiceSet: the user's voice set.
    ///   - vocalsStem: the separator's staged vocal stem (the PCM WAV; a
    ///     stereo stem is folded to mono by the reader — D-8 wants voice
    ///     stems mono anyway).
    ///   - duration: the song's duration — the phrase grid's length.
    ///   - workDir: the import's scratch directory.
    ///   - checkpoint: called while the isolation runs (progress, cancel).
    /// - Returns: nil when no voice of the set has a note.
    /// - Throws: `AssemblyError.malformedPosterior` for a posterior that is
    ///   not frame-major 88-bin data; the reader's and the writer's own
    ///   errors; `CancellationError` when the surrounding task is cancelled.
    public static func run(posterior: VoicePosterior,
                           voiceSet: VoiceSetPreset,
                           vocalsStem: URL,
                           duration: Double,
                           workDir: URL,
                           checkpoint: @escaping PitchTrackedIsolation.Checkpoint) async throws -> Output? {
        guard posterior.isValid else {
            throw AssemblyError.malformedPosterior(frameCount: posterior.frameCount,
                                                    valueCount: posterior.salience.count)
        }
        let parts = voiceSet.parts
        let tracks = VoiceTrackAssembly.tracks(salience: posterior.salience,
                                               frameCount: posterior.frameCount,
                                               parts: parts,
                                               duration: duration)
        guard tracks.contains(where: { !$0.value.notes.isEmpty }) else { return nil }

        let content = try PCMWaveReader.read(url: vocalsStem)
        let sampleRate = Double(content.sampleRate)
        let options = PitchTrackedIsolationOptions.standard(sampleRate: sampleRate)
        let timeline = VoicePitchTimeline(tracks: tracks)

        // The isolation is one long synchronous pass. It runs in a task of
        // its own (the C-8 precedent: a seam that blocks for a while must not
        // block the caller's task), and the caller's cancellation reaches it
        // through its checkpoint.
        let work = Task.detached(priority: .userInitiated) { () throws -> [Part: [Float]] in
            try PitchTrackedIsolation.isolate(samples: content.samples,
                                              sampleRate: sampleRate,
                                              timeline: timeline,
                                              parts: parts,
                                              options: options,
                                              checkpoint: checkpoint)
        }
        let lanes = try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
        // A caller cancelled while the pass was finishing its last frames
        // (past the last checkpoint) still stops here — before anything is
        // written.
        try Task.checkCancellation()

        let directory = workDir.appendingPathComponent(scratchName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var stems: [Part: URL] = [:]
        for part in parts {
            guard let lane = lanes[part] else { continue }
            let url = directory.appendingPathComponent("\(part.rawValue).wav")
            try PCMWavWriter.write(url: url, samples: lane,
                                   sampleRate: content.sampleRate, channels: 1)
            stems[part] = url
        }

        var noteCounts: [Part: Int] = [:]
        var unisonNoteCounts: [Part: Int] = [:]
        var meanConfidence: [Part: Double] = [:]
        for part in parts {
            let track = tracks[part]
            noteCounts[part] = track?.notes.count ?? 0
            unisonNoteCounts[part] = track?.notes.filter(NoteTrackMetadata.isUnison).count ?? 0
            meanConfidence[part] = track.map(VoiceTrackAssembly.meanConfidence(of:)) ?? 0
        }
        let summary = VoiceSplitSummary(voiceSet: voiceSet,
                                        parts: parts,
                                        noteCounts: noteCounts,
                                        unisonNoteCounts: unisonNoteCounts,
                                        meanConfidence: meanConfidence,
                                        isolationVersion: PitchTrackedIsolation.version)
        return Output(stems: stems, tracks: tracks, summary: summary)
    }
}
