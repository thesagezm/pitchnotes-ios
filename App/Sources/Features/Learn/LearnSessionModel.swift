import SwiftUI
import Combine
import PitchLogic
import EngineCore
import PlaybackKit

// LearnSessionModel (J-402) — the learner session's runtime model: the UX
// §5.4 state machine (the PURE machine lives in PitchLogic and is
// unit-tested; this class drives it with real events and renders the phase).
//
// THE CONTRACT WIRING (all composed here, once, at session setup):
//   · the grading reference is the C-14 composition — the correction overlay
//     wins (CorrectionResolver), else the score-informed track, else the
//     heuristic track — and the session RECORDS which one graded
//     (`GradingReferenceInfo`);
//   · the latency offset is J-403's resolver output (manual wins; a loopback
//     is route-bound; uncalibrated is the honest zero) and goes into the
//     C-20 environment the grader consumes;
//   · the grading itself is J-401's `SessionGrader` (C-18 SessionResult out).
//
// THE SESSION CLOCK (the J-402 wire-in): a `SessionFrameProducing` source
// stamps frames on the SESSION-LOCAL grid (t = 0 at run start, frozen on
// pause); the reference begins at t = countIn_s (beats are 1 s — the ticker's
// convention), or t = countIn_s + runStartView_s for a weak-phrase retry
// (UX §12.4: the run re-runs in ACTIVE from the first queued phrase's start).
// The model translates frames to REFERENCE-ALIGNED time at ingest — exactly
// once, here — so the pure machine, the markers and the grader all share one
// clock (the C-20 latency mapping applies on top).
//
// THE TRANSPORT (P-402/X-402, the real path): a `ReferencePlaybackEngine`
// over the bundle's stems under the session's ONE PlaybackEnvironment — the
// SAME values the grader's C-20 transform consumes, so the player and the
// grader cannot disagree (D-33). The machine drives it: ACTIVE begins at the
// count-in's end (or immediately for count-in 0), PAUSED freezes it, a
// resume/restarted-phrase plays from the position the STREAM owns
// (`latestFrameT_s` — audio and frames stay glued). Bundle time for every
// play position comes from `SessionEnvironment.bundleTime(forViewTime:)` —
// the C-20 map's ONE inverse, never a second mapping. The focus mix is UX
// §5.3's: the sung part 100%, everything else −12 dB (softened, not removed).
//
// THE DEMO PATH renders DemoSinger's synthetic stream (labelled DEMO at
// every UI surface — it is not a human singer, AGENTS §11) with NO transport
// (the roll is the reference). THE REAL PATH also consumes the C-6.0 causal
// ribbon behind `RibbonSessionFrameProducer`; P-401's aligned SwiftF0 batch
// becomes the grade input at `grade()`'s documented seam when it lands (zero
// model/UI change).
//
// MAIN-THREAD RULE (the J-402 AC): frames arrive on the audio queue and are
// handed over non-blocking; grading runs detached and lands on the main
// actor once — the ribbon never blocks.

@MainActor
final class LearnSessionModel: ObservableObject {

    /// The §5.4 tail: the session ends this long after the last note ends.
    static let tail_s = 1.0

    // MARK: Published session state

    @Published private(set) var phase: SessionPhase = .ready
    @Published private(set) var markers: [Int: SessionFeedback.Marker] = [:]
    @Published private(set) var phraseBanner: String?
    @Published private(set) var result: SessionResult?
    @Published private(set) var errorMessage: String?
    /// The history row failed to save (J-404): the grade still stands — the
    /// results screen says the session is not in the history, never fakes it.
    @Published private(set) var historySaveError: String?
    /// An interruption (call/backgrounding) paused this session — the banner
    /// says so; the user resumes explicitly.
    @Published private(set) var pausedByInterruption = false

    // MARK: L-619 — the scrolling note highway (the bars, the trace, the playhead)

    /// The reference notes as the highway draws them (the transformed view
    /// axis) — rebuilt when a verdict lands, because the bars carry it.
    @Published private(set) var highwayNotes: [SessionHighway.HighwayNote] = []
    /// The live pitch trace (the singer's line) — a ROLLING buffer: the
    /// trail behind the playhead only. The FULL history stays in
    /// `liveFrames` (the grader's input); the trace is a view of it.
    @Published private(set) var highwayTrace: [SessionHighway.TracePoint] = []
    /// The playhead's position (the reference's "now").
    @Published private(set) var highwayPlayhead_s: Double = 0
    /// The trace point counter (the trace points' identity).
    private var highwayTraceIndex = 0
    /// The C-19 config the LIVE trace is decided with — CACHED: the trace is
    /// decided on every live frame, and the settings store (UserDefaults +
    /// JSON) must not be read 62 times a second. Refreshed per run and
    /// whenever the session's own picks change.
    private var traceConfig: GradingConfig = GradingConfig()

    // The READY sheet's controls (§5.4).
    @Published var selectedPart: Part {
        didSet {
            guard oldValue != selectedPart else { return }
            // L-619: the highway's bars follow the sung part.
            refreshHighwayNotes()
        }
    }
    @Published var tolerancePreset: Int = 50 {    // ±50 / ±25 / ±10 (C-19 stops)
        didSet { traceConfig = effectiveConfig }
    }
    @Published var octaveEquivalence: Bool = true {
        didSet { traceConfig = effectiveConfig }
    }
    @Published var countIn_beats: Int = 4         // 0 / 2 / 4 (C-19 bounds [0, 8])
    @Published private(set) var latencyBadge: LatencyResolver.Badge = .uncalibrated

    /// The machine (published via `phase`).
    private(set) var machine = SessionStateMachine()

    // MARK: The composed session facts

    let songTitle: String
    let bundleId: String
    let isDemo: Bool
    /// The engine's tracks (never mutated — C-11 rule 1).
    private let rawTracks: [Part: NoteTrack]
    private let bundleDirectory: URL?
    /// The manifest's `tuning_cents` (D-22) and the user's J-205 override —
    /// composed through TuningPolicy into the C-20 environment's tuningCents.
    private let detectedTuningCents: Int
    private let tuningOverride: TuningOverride?
    /// The C-14 composition, resolved once per run (retry re-resolves —
    /// UX §12.4: a correction made since the last attempt applies).
    private(set) var composed: [Part: NoteTrack] = [:]
    private(set) var gradingReference: GradingReferenceInfo =
        GradingReferenceInfo(source: .heuristic)
    private var resolvedLatency_ms: Int = 0

    /// The live frames of the CURRENT run, reference-aligned (t = 0 at the
    /// reference's start; the count-in offset was removed at ingest).
    private var liveFrames: [PitchFrame] = []
    /// The newest ingested frame's reference-aligned time (the restart-phrase
    /// rewind target). nil while no frame has arrived (e.g. no mic).
    private var latestFrameT_s: Double?

    // The run's clock facts (re-derived per run — start AND retry).
    private var countInDuration_s: Double = 0
    private var referenceEnd_s: Double = 0
    private var tailFired = false
    /// The ticker's ACTIVE-phase seconds (frozen on pause — the session clock).
    private var activeSeconds = 0

    /// The live-frame source of the current run (demo synth or the real
    /// ribbon). nil until start/retry arms it, or when the mic failed.
    private var frameProducer: SessionFrameProducing?
    /// The REAL path's reference transport (P-402/X-402): the bundle's stems
    /// under the session's ONE PlaybackEnvironment. nil for the demo path and
    /// when the stems cannot open (the session runs roll-only, honestly).
    private var transport: ReferencePlaybackEngine?
    /// Interruption/route observers (J-102's controller reused for its
    /// notification glue; a session model owning one is cheap and confined).
    private let sessionAudio = AudioSessionController()
    /// The 1 Hz session ticker: count-in beats during COUNT-IN, the tail
    /// deadline check during ACTIVE. Paused with the session.
    private var ticker: Timer?
    /// THIS run's reference window start (view time): 0 for a start or a
    /// [Retry all]; the first queued weak phrase's start for [Retry weak
    /// phrases] (UX §12.4 — the run re-runs in ACTIVE from there, count-in
    /// intact). Consumed by armRun; the ingest translation and the
    /// transport's first play position both derive from it.
    private var runStartView_s: Double = 0
    /// The next run's window start, set by the retry actions before armRun.
    private var pendingRunStartView_s: Double?

    init(rawTracks: [Part: NoteTrack], bundleDirectory: URL?,
         title: String, bundleId: String, isDemo: Bool = false,
         detectedTuningCents: Int = 0, tuningOverride: TuningOverride? = nil) {
        self.rawTracks = rawTracks
        self.bundleDirectory = bundleDirectory
        self.songTitle = title
        self.bundleId = bundleId
        self.isDemo = isDemo
        self.detectedTuningCents = detectedTuningCents
        self.tuningOverride = tuningOverride
        // The part the session starts on — the FIRST part that carries
        // reference notes, in C-1 DISPLAY order (the launcher's chip can
        // move it).
        //
        // L-623 (the human's device trip, item 5.1): the OLD line was
        // `Part.allCases.filter(\.isSingableVoice).first { rawTracks[$0] !=
        // nil } ?? .bass` — TWO bugs in one line. (1) `Part.vocals` is not a
        // singable voice, so a real two-stem import (whose only note track is
        // `notes/VOCALS.json`) matched NOTHING and the session fell back to
        // `.bass`, which has no track ⇒ `recompose()` produced an empty
        // reference ⇒ the session graded silence. (2) `Part.allCases` is the
        // enum's DECLARATION order (bass first), NOT the contract's display
        // order, so a four-voice bundle defaulted to BASS.
        self.selectedPart = SessionPartChoice.defaultPart(tracks: rawTracks) ?? .bass
        // J-405: the session's controls START from the stored settings (the
        // launcher's per-session picks still win).
        let stored = GradingSettingsStore.load()
        self.tolerancePreset = stored.toleranceCents
        self.octaveEquivalence = stored.octaveEquivalence
        self.countIn_beats = stored.countIn_beats
        recompose()
        refreshLatency()
        // L-619: the live trace's config (the didSet does not fire during
        // init) — one read of the settings, not one per frame.
        self.traceConfig = effectiveConfig
        // …and the highway's bars, so the READY screen already shows the
        // notes the singer is about to sing.
        refreshHighwayNotes()
    }

    // MARK: The C-14 composition (overlay → score-informed → heuristic)

    /// Re-composes the grading reference for the selected part and records
    /// WHICH reference it is. Called at init and at every retry (a correction
    /// made since the last attempt applies — UX §12.4).
    func recompose() {
        guard rawTracks[selectedPart] != nil else {
            composed = [:]
            gradingReference = GradingReferenceInfo(source: .heuristic)
            return
        }
        // The overlay (C-14 case 1) when one exists on disk for this part.
        if let bundleDirectory {
            let store = CorrectionStore(bundleDirectory: bundleDirectory)
            if case let .loaded(loaded) = store.loadResult(),
               let overlay = loaded.partOverlays[selectedPart], !overlay.isEmpty {
                let effective = CorrectionResolver.resolve(raw: rawTracks,
                                                           overlays: loaded.partOverlays)
                composed = effective.tracks
                gradingReference = GradingReferenceInfo(.overlay)
                return
            }
        }
        // Cases 2/3: the score-informed decision belongs to the review the
        // user already made (J-304's `ScoreReview.reference`); the session
        // consumes its OUTCOME through the composed tracks the app holds —
        // the demo path has no score, so the heuristic track is the honest
        // reference and the UI says so.
        composed = rawTracks
        gradingReference = GradingReferenceInfo(source: .heuristic)
    }

    /// The C-20 environment every consumer shares (markers, grader, loop
    /// spans): J-403's resolved latency + D-22's resolved tuning.
    var currentEnvironment: SessionEnvironment {
        SessionEnvironment(
            latencyOffset_ms: resolvedLatency_ms,
            tuningCents: TuningPolicy.resolvedCents(detected: detectedTuningCents,
                                                    override: tuningOverride))
    }

    /// The latency badge + applied offset (J-403) for THIS session.
    func refreshLatency() {
        let stored = LatencyCalibration.load()
        let resolved = LatencyResolver.resolve(stored: stored,
                                               currentRouteID: AudioSessionController.currentRouteID)
        latencyBadge = resolved.badge
        resolvedLatency_ms = resolved.offset_ms
    }

    // MARK: The machine's user actions

    func start() {
        guard phase == .ready else { return }
        machine.handle(.start(configuredCountIn_beats: countIn_beats))
        phase = machine.phase
        armRun()
        // Count-in 0 → no ring, straight to ACTIVE (the machine's beginRun):
        // the transport starts now instead of at the ring's end.
        if case .active = phase { enterActive() }
    }

    func pause() { applyPause(interrupted: false) }

    private func applyPause(interrupted: Bool) {
        machine.handle(.pause)
        phase = machine.phase
        frameProducer?.pause()
        transport?.pause() // §5.4: BOTH timelines freeze — the reference with them
        stopTicker()
        pausedByInterruption = interrupted
    }

    func resume() {
        machine.handle(.resume)
        phase = machine.phase
        pausedByInterruption = false
        frameProducer?.resume()
        startTicker()
        if case .active = phase { enterActive() }
    }

    func restartPhrase() {
        // The machine applies this ONLY from PAUSED (a stale event must not
        // rewind a live run) — when the machine ignores it, so does the model.
        guard case .paused = machine.phase else { return }
        machine.handle(.restartPhrase)
        phase = machine.phase
        // A restart out of a paused COUNT-IN lands on .ready (the machine's
        // rule: resumesTo not live) — the run is over, nothing to rewind.
        guard case .active = phase,
              let now = latestFrameT_s,
              let reference = composed[selectedPart],
              let span = SessionFeedback.phraseSpan(containing: now,
                                                    reference: reference,
                                                    environment: currentEnvironment)
        else { return }
        // Rewind to the phrase's start and REDO it honestly: the frames of
        // the abandoned attempt are dropped (a redo never grades the old
        // take against the new one), and the phrase's markers reset.
        let cutoff = span.start - 1e-9
        let environment = currentEnvironment
        liveFrames.removeAll { $0.t >= cutoff }
        for (index, note) in reference.notes.enumerated()
        where environment.transformedTime(note.start_s) >= span.start - 1e-9
              && environment.transformedTime(note.end_s) <= span.end + 1e-9 {
            markers.removeValue(forKey: index)
        }
        frameProducer?.seek(toT_s: span.start + countInDuration_s + runStartView_s)
        latestFrameT_s = span.start
        // The machine returned the session to ACTIVE: the stream AND the
        // transport resume at the phrase's start (the pause had stopped both).
        frameProducer?.resume()
        startTicker()
        enterActive()
    }

    func quit() {
        machine.handle(.quit)
        phase = machine.phase
        tearDownAudio()
        // Discarded: no result, no history row. The discard is the honesty —
        // a session that never graded is never recorded as graded.
        result = nil
    }

    func retryWeakPhrases() {
        guard result != nil else { return }
        machine.handle(.retry(configuredCountIn_beats: countIn_beats))
        phase = machine.phase
        // UX §12.4: the weak retry re-runs in ACTIVE from the FIRST queued
        // phrase's start (count-in intact) — the run's reference window
        // begins there; armRun consumes it.
        pendingRunStartView_s = weakPhrases.first.flatMap { loopSpan(for: $0)?.start }
        armRun() // §12.4: armRun re-reads the reference through C-14
    }

    func retryAll() {
        guard result != nil else { return }
        machine.handle(.retry(configuredCountIn_beats: countIn_beats))
        phase = machine.phase
        pendingRunStartView_s = nil // the whole song re-runs (UX §12.4)
        armRun()
    }

    /// The shared per-run arming: fresh buffers, the C-14 reference, the
    /// clock facts, the transport, the frame producer, the observers, the
    /// ticker.
    private func armRun() {
        errorMessage = nil
        result = nil
        historySaveError = nil
        markers = [:]
        liveFrames = []
        latestFrameT_s = nil
        tailFired = false
        activeSeconds = 0
        pausedByInterruption = false
        recompose()
        refreshLatency()

        runStartView_s = pendingRunStartView_s ?? 0
        pendingRunStartView_s = nil
        countInDuration_s = Double(machine.configuredCountIn_beats)
        let environment = currentEnvironment
        referenceEnd_s = composed[selectedPart]?.notes
            .map { environment.transformedTime($0.end_s) }.max() ?? 0

        // L-619: the highway's fresh state — the bars (the composed reference
        // on the view axis), an empty trace and the playhead at zero.
        traceConfig = effectiveConfig
        highwayTrace = []
        highwayTraceIndex = 0
        highwayPlayhead_s = 0
        highwayNotes = SessionHighway.notes(reference: referenceTrack(),
                                           environment: environment,
                                           markers: [:])

        tearDownAudio()
        wireSessionObservers()
        armTransport(environment: environment)
        armProducer(environment: environment)
        // A weak retry's DEMO drip starts at the run's window (the rendered
        // stream is absolute; the drip index jumps there). The RIBBON path
        // must NOT seek — its hop clock IS the elapsed session time, and the
        // ingest translation already maps the pre-window frames negative.
        if isDemo, runStartView_s > 0 {
            frameProducer?.seek(toT_s: runStartView_s + countInDuration_s)
        }
        startTicker()
    }

    /// The REAL path's transport (P-402/X-402): one `ReferencePlaybackEngine`
    /// over the bundle's stems under the session's ONE `PlaybackEnvironment` —
    /// the SAME transposition/tempo values the grader consumes through the
    /// C-20 transform (D-33: the player and the grader cannot disagree).
    /// nil for the demo path and when the stems cannot open (honest: the
    /// session runs roll-only — mic, markers and grading are unaffected).
    private func armTransport(environment: SessionEnvironment) {
        transport = nil
        guard !isDemo, let bundleDirectory else { return }
        let stems = Self.stemURLs(in: bundleDirectory)
        guard !stems.isEmpty else { return }
        do {
            let playback = try PlaybackEnvironment(
                transpositionSemitones: environment.transpositionSemitones,
                tempoScale: environment.tempoScale)
            let engine = try ReferencePlaybackEngine(bundleStems: stems, environment: playback)
            Self.applyFocusMix(engine, focus: selectedPart)
            transport = engine
        } catch {
            errorMessage = "The reference audio could not start (\(error.localizedDescription)) — the session runs without playback."
        }
    }

    /// UX §5.3's focus mix: the sung part at full level, everything else
    /// −12 dB (softened, NEVER removed — D-12's bleed honesty; unison
    /// passages cannot be isolated and the caption says so).
    static func applyFocusMix(_ engine: ReferencePlaybackEngine, focus: Part) {
        for part in engine.parts {
            guard let lane = engine.lane(for: part) else { continue }
            lane.node.volume = part == focus ? 1.0 : Self.softenedLaneGain
        }
    }

    /// −12 dB as a linear gain (10^(−12/20) ≈ 0.251) — UX §5.3's
    /// "Focus mix: <part> 100% · others −12dB".
    private static let softenedLaneGain: Float = Float(pow(10.0, -12.0 / 20.0))

    /// The bundle's stem files, read from song.json (the SAME manifest the
    /// Library validated — no second path convention). Parts whose stem file
    /// is missing from disk simply do not play (V2 flagged them upstream).
    static func stemURLs(in bundleDirectory: URL) -> [Part: URL] {
        guard let data = try? Data(contentsOf: bundleDirectory.appendingPathComponent("song.json")),
              let manifest = try? JSONDecoder().decode(SongManifest.self, from: data) else {
            return [:]
        }
        var stems: [Part: URL] = [:]
        for partInfo in manifest.parts {
            let url = bundleDirectory.appendingPathComponent(partInfo.stemFile)
            if FileManager.default.fileExists(atPath: url.path) {
                stems[partInfo.part] = url
            }
        }
        return stems
    }

    /// The machine entered ACTIVE (a fresh run's beat 0, a resume, or a
    /// paused restart-phrase): the transport plays from the session's
    /// reference-aligned now — the position the STREAM owns (`latestFrameT_s`;
    /// the ticker fallback covers a frame-less mic; a fresh run starts at the
    /// run's reference window start, UX §12.4's weak-retry offset included).
    /// The bundle position is the C-20 map's ONE inverse — never a second
    /// mapping (D-33).
    private func enterActive() {
        guard let engine = transport else { return }
        let viewPosition = latestFrameT_s ?? (runStartView_s + Double(activeSeconds))
        do {
            try engine.play(from: currentEnvironment.bundleTime(forViewTime: viewPosition))
        } catch {
            errorMessage = "The reference playback could not start (\(error.localizedDescription))."
        }
    }

    private func armProducer(environment: SessionEnvironment) {
        guard let reference = composed[selectedPart], !reference.notes.isEmpty else {
            frameProducer = nil
            return
        }
        if isDemo {
            let end = DemoSinger.sessionEnd_s(for: reference,
                                              environment: environment,
                                              countIn_s: countInDuration_s,
                                              tail_s: Self.tail_s)
            let frames = DemoSinger.frames(for: reference,
                                           environment: environment,
                                           countIn_s: countInDuration_s,
                                           sessionEnd_s: end)
            let producer = DemoSessionFrameProducer(frames: frames)
            do {
                try producer.start(into: { [weak self] frame in
                    self?.ingest(frame: frame)
                })
                frameProducer = producer
            } catch {
                frameProducer = nil
                errorMessage = "The demo stream could not start: \(error)"
            }
        } else {
            let producer = RibbonSessionFrameProducer()
            do {
                try producer.start(into: { [weak self] frame in
                    self?.ingest(frame: frame)
                })
                frameProducer = producer
            } catch {
                // Honest: the session runs frame-less — markers never land,
                // grading reports every note not-assessable (no live frames).
                frameProducer = nil
                errorMessage = "Microphone unavailable (\(error.localizedDescription)) — the session runs without live feedback."
            }
        }
    }

    /// The interruption/route hooks (J-102's controller + J-402's policy).
    private func wireSessionObservers() {
        sessionAudio.startObserving()
        sessionAudio.onInterruptionBegan = { [weak self] in
            self?.applyPause(interrupted: true)
        }
        sessionAudio.onInterruptionEnded = {
            // Stay paused — a graded session never auto-resumes into grading.
        }
        sessionAudio.onRouteChange = { [weak self] in
            // A route change stales a loopback calibration (J-403): re-read
            // the latency so the badge shows the honest state immediately.
            self?.refreshLatency()
        }
    }

    /// Releases the audio resources (transport + producer + observers).
    /// Idempotent; does NOT touch results — called on quit, on done, and
    /// from onDisappear.
    func tearDownAudio() {
        frameProducer?.stop()
        frameProducer = nil
        tearDownTransport()
        stopTicker()
        sessionAudio.onInterruptionBegan = nil
        sessionAudio.onInterruptionEnded = nil
        sessionAudio.onRouteChange = nil
        sessionAudio.stopObserving()
    }

    private func tearDownTransport() {
        transport?.pause()
        transport = nil
    }

    // MARK: The audio clock's events

    /// The ticker's tick: a count-in beat during COUNT-IN, the tail check
    /// during ACTIVE (the frame clock drives the precise tail; this is the
    /// pause-aware fallback for the frame-less path).
    private func tickerFired() {
        switch phase {
        case .countIn:
            machine.handle(.countInBeatElapsed)
            phase = machine.phase
            // The ring's last beat lands: COUNT-IN → ACTIVE is where the
            // reference TRANSPORT starts (a fresh run plays from the run's
            // reference window start).
            if case .active = phase { enterActive() }
            if !phase.isLive { stopTicker() }
        case .active:
            activeSeconds += 1
            // The wall seconds ACTIVE has run reach the reference's end
            // (minus this run's window start — a weak retry begins there,
            // UX §12.4) plus the tail.
            let deadline = ((referenceEnd_s - runStartView_s) + Self.tail_s).rounded(.up)
            if !tailFired, Double(activeSeconds) >= deadline {
                tailFired = true
                tailElapsed()
            }
        default:
            stopTicker()
        }
    }

    /// The last note ended and the 1 s tail elapsed (the transport's event).
    func tailElapsed() {
        machine.handle(.sessionTailElapsed)
        phase = machine.phase
        if phase == .done {
            tearDownAudio()
            grade()
        }
    }

    /// A live grading-grade frame from the producer (the audio queue's call;
    /// non-blocking — hop to the main actor for the buffer + marker math).
    nonisolated func ingest(frame: PitchFrame) {
        Task { @MainActor in
            self.buffer(frame)
        }
    }

    private func buffer(_ frame: PitchFrame) {
        // Frames are captured (not graded) during COUNT-IN and ACTIVE; PAUSED
        // holds them (§5.4 — the transport is frozen, so is the stream).
        switch phase {
        case .countIn, .active: break
        default: return
        }
        // THE ONE CLOCK TRANSLATION: session-local t → reference-aligned t
        // (the reference begins at t = countIn_s, or countIn_s +
        // runStartView_s for a weak-phrase retry — UX §12.4).
        var aligned = frame
        aligned.t = frame.t - countInDuration_s - runStartView_s
        liveFrames.append(aligned)
        latestFrameT_s = aligned.t

        let environment = currentEnvironment
        // The frame-clock tail (precise; the ticker is the fallback).
        if case .active = phase, !tailFired,
           aligned.t >= referenceEnd_s + Self.tail_s - 1e-9 {
            tailFired = true
            tailElapsed()
            return
        }
        // The real-time markers (§5.4): when a note's window closes, its dot
        // lands. Cheap: only the not-yet-marked notes are examined.
        let closed = SessionFeedback.closedNoteIndices(
            reference: composed[selectedPart] ?? NoteTrack(part: selectedPart, notes: []),
            environment: environment, atLiveTime_s: aligned.t)
        var markersChanged = false
        for index in closed where markers[index] == nil {
            let note = composed[selectedPart]?.notes.indices.contains(index) == true
                ? composed[selectedPart]!.notes[index] : nil
            guard let note else { continue }
            let inSpan = liveFrames.filter {
                let referenceT = environment.referenceTime(forLiveT: $0.t)
                return referenceT >= note.start_s - 1e-9 && referenceT < note.end_s - 1e-9
            }
            markers[index] = SessionFeedback.marker(for: note, frames: inSpan,
                                                    environment: environment,
                                                    config: effectiveConfig)
            markersChanged = true
        }
        // L-619: the bars carry the verdicts — a note that was hit is green,
        // a miss orange, a note the singer never touched stays EMPTY.
        if markersChanged {
            refreshHighwayNotes()
        }

        // L-619: the highway's LIVE PITCH TRACE — the tuner's decision
        // (`RibbonMapper`) on the session's axes, and the playhead's position.
        // The trace is the singer's line: an unvoiced frame is a GAP, never
        // an interpolated pitch.
        let point = SessionHighway.tracePoint(id: highwayTraceIndex,
                                              frame: aligned,
                                              notes: highwayNotes,
                                              environment: environment,
                                              config: traceConfig)
        highwayTraceIndex += 1
        highwayTrace.append(point)
        // Keep the trail bounded — the singer's line stays visible behind the
        // playhead; the FULL history stays in `liveFrames` (the grader's).
        let cutoff = point.t - SessionHighway.traceTrailSeconds
        while let first = highwayTrace.first, first.t < cutoff {
            highwayTrace.removeFirst()
        }
        highwayPlayhead_s = SessionHighway.playheadTime(for: aligned)
    }

    /// The session's composed reference for the selected part (an empty track
    /// when there is none) — the highway's bars are built from it.
    private func referenceTrack() -> NoteTrack {
        composed[selectedPart] ?? NoteTrack(part: selectedPart, notes: [])
    }

    /// Rebuilds the highway's bars (the part changed, or a verdict landed).
    private func refreshHighwayNotes() {
        highwayNotes = SessionHighway.notes(reference: referenceTrack(),
                                           environment: currentEnvironment,
                                           markers: markers)
    }

    // MARK: The grade (J-401)

    /// The C-19 config this session grades against: the J-405 stored
    /// settings are the BASE (vibrato, onset grace, breath gate, weights,
    /// golden bonus, guide level, metronome), and the launcher's per-session
    /// picks win for tolerance / octave equivalence / count-in.
    var effectiveConfig: GradingConfig {
        var config = GradingSettingsStore.load().asGradingConfig
        config.toleranceCents = tolerancePreset
        config.octaveEquivalence = octaveEquivalence
        config.countIn_beats = countIn_beats
        return config
    }

    /// Grades the buffered session (runs detached; the result lands on the
    /// main actor). Called when the machine reaches DONE.
    ///
    /// THE P-401 SEAM: the grade input is the buffered live stream. When
    /// P-401's aligned SwiftF0 batch lands, ITS frames replace `liveFrames`
    /// here (the aligned-batch producer conforms to SessionFrameProducing;
    /// this method's shape does not change).
    private func grade() {
        let reference = composed[selectedPart]
        let environment = currentEnvironment
        let config = effectiveConfig
        let referenceInfo = gradingReference
        let frames = liveFrames
        let part = selectedPart
        let sessionId = UUID().uuidString
        let createdAt = ISO8601Timestamp.now()
        let id = bundleId
        Task.detached(priority: .userInitiated) { [weak self] in
            // ONE immutable snapshot before the first await. Swift 6 rejects a
            // captured VAR ('self') that is read inside a concurrently-executing
            // closure; `let model = self` binds the weak reference once, so the
            // hops below read a constant. NOTE: this is NOT the same lifetime
            // semantics as using the weak capture directly — the snapshot holds
            // the model alive until grading finishes, so the result still lands
            // if the view is torn down mid-grade (the direct weak capture would
            // silently drop it). That is the behaviour we want.
            let model = self
            do {
                try environment.validatedForGrading()
                let result = try SessionGrader.grade(
                    reference: reference ?? NoteTrack(part: part, notes: []),
                    live: frames,
                    config: config,
                    environment: environment,
                    gradingReference: referenceInfo,
                    sessionId: sessionId,
                    bundleId: id,
                    createdAt: createdAt,
                    sessionStart_s: 0,
                    duration_s: nil)
                await MainActor.run {
                    model?.result = result
                    model?.recordInHistory(result)
                }
            } catch {
                await MainActor.run {
                    model?.errorMessage = "The session could not be graded: \(error)"
                }
            }
        }
    }

    /// Saves the graded session into the local history (J-404). The DEMO
    /// path does NOT record: its grades are synthetic (D-54 §5 — labelled
    /// synthetic numbers are never published as a real singing history).
    private func recordInHistory(_ result: SessionResult) {
        guard !isDemo else { return }
        historySaveError = SessionHistoryWriter.record(result, songTitle: songTitle)
    }

    // MARK: The weak-phrase retry queue (§12.4)

    /// The weak phrases of the finished result (the results screen's queue).
    var weakPhrases: [PerPhraseResult] {
        guard let result else { return [] }
        return WeakPhrasePicker.phrases(in: result)
    }

    /// A weak phrase's loop region — the span the retry plays (and loops)
    /// against. THE P-402 SEAM: the transport consumes this when the audio
    /// loop lands; until then the span is exposed and tested, no fake audio.
    func loopSpan(for phrase: PerPhraseResult) -> (start: Double, end: Double)? {
        guard let result, let reference = composed[selectedPart] else { return nil }
        return WeakPhrasePicker.loopSpan(forPhraseIndex: phrase.phraseIndex,
                                         in: result,
                                         reference: reference,
                                         environment: currentEnvironment)
    }

    // MARK: The session ticker (1 Hz; COUNT-IN beats + the tail fallback)

    private func startTicker() {
        stopTicker()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickerFired() }
        }
        self.ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }
}

// MARK: - Small helpers (device-local, deterministic)

enum ISO8601Timestamp {
    /// A fixed-format UTC timestamp (no locale, no clock skew in the format).
    static func now() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: Date())
    }
}
