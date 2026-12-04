import Foundation
import AVFoundation
import MediaPlayer
import EngineCore
import PitchLogic
import os

// MixerPlayer (J-203) — the AVAudioEngine path under MixerModel's pure
// logic. One AVAudioPlayerNode per manifest lane (C-2.2 stem naming, resolved
// via parts[].stemFile so MockEngine WAV bundles and P-204 ALAC bundles play
// IDENTICALLY — AVAudioFile decodes both). Stems are precomputed files: seek
// is an instant scheduleSegment at a frame offset, never a re-decode (UX §11
// A.1.2). Gain changes glide over ~15 ms (MixerModel.glideSamples) — no
// zipper noise (A.1.3).
//
// Background/lock-screen: MPRemoteCommandCenter + MPNowPlayingInfoCenter are
// wired here; UIBackgroundModes [audio] has been in project.yml since the M0
// scaffold (L-003 ba3182a) — X-021 was filed on a stale premise (the key was
// already there; resolved-as-no-op per Leto's review sweep 2 / D-33 session),
// so playback has continued and lock-screen transport worked in every build.
// The runtime detection below STAYS as a drift guard — if the key ever
// disappears from the built plist, playback degrades to foreground-only with
// an honest notice (no crash, no promise we can't keep).
//
// D-12 honesty: the FOCUS preset attenuates (−12 dB), it does not solo; the
// UI labels carry that distinction (MixerView).

@MainActor
final class MixerPlayer: ObservableObject {

    /// UI-facing mirror of the transport (position ticks at ~10 Hz).
    @Published private(set) var transport: TransportModel
    @Published private(set) var mixer: MixerModel
    @Published private(set) var isEngineReady = false
    /// Honest degrade note while X-021 is pending (lock-screen step).
    @Published private(set) var backgroundNotice: String?

    let song: LibrarySong

    private var engine: AVAudioEngine?
    private var players: [Part: AVAudioPlayerNode] = [:]
    private var files: [Part: AVAudioFile] = [:]
    private var ticker: Timer?
    private var lastGainTargets: [Part: Double] = [:]
    /// Per-lane glide generation — a stale ramp must never overwrite a
    /// newer target (L-625).
    private var gainGenerations: [Part: Int] = [:]
    private let logger = Logger(subsystem: "com.pitchnotes", category: "mixer")

    // MARK: - The audio clock (the position's source of truth)
    //
    // THE POSITION COMES FROM THE AUDIO, NOT FROM A WALL-CLOCK TICKER. The
    // old path advanced the position by a FIXED `dt: 0.1` per timer fire, so
    // every late timer fire (a busy main thread, a scroll, a modal) LOST
    // time: the seeker fell behind the song and then jumped — the human's
    // report ("the song continues playing but the seeker does not move
    // well"). The position is now measured from the player node's own render
    // timeline, which IS the audio clock.
    //
    // `scheduleAnchor_s` is the song position at the last schedule; the
    // elapsed time since then is measured from the node's timeline (the
    // authoritative source), reconciled with the host clock at the anchor so
    // the very first tick after a schedule does not jump backwards.
    private var scheduleAnchor_s: Double = 0
    private var scheduleHost_s: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    private var anchorSampleTime: Double?
    private var anchorSampleRate: Double = 44_100
    private var anchorHostElapsed: TimeInterval = 0
    /// Every schedule bumps this; a segment completion from an OLDER schedule
    /// is ignored. Without it, `node.stop()` (which fires the old segment's
    /// completion handler) re-armed the schedule and the audio restarted in
    /// a loop — the human's "the song... starts restarts/looping".
    private var scheduleGeneration: Int = 0
    /// THE CLOCK NODE — the ONE lane whose render timeline is the position's
    /// source of truth. It is chosen ONCE (the first lane in contract order)
    /// so the anchor and the elapsed time always come from the SAME node's
    /// timeline; mixing two nodes' timelines would jitter the position.
    private var clockPart: Part?

    init(song: LibrarySong) {
        self.song = song
        let parts = song.manifest.parts.map(\.part)
        // The default focus is the lane the singer cares about (a voice part,
        // else the VOCALS stem, else the first lane) — NOT simply the first
        // lane, which for a two-stem bundle is the INSTRUMENTAL. That put the
        // voice 12 dB back while the accompaniment stayed forward.
        self.mixer = MixerModel(parts: parts, focusTarget: MixerModel.preferredFocusTarget(parts))
        var t = TransportModel(duration_s: song.manifest.duration_s)
        t.setLoop(start_s: 0, end_s: song.manifest.duration_s) // default A/B = whole song
        t.clearLoop()
        self.transport = t
        // The audio background mode ships in the plist (since M0); if a future
        // build drops the key, the lock-screen step of the device demo
        // (UX §10.2) degrades with this honest notice rather than silently
        // failing.
        if !Self.hasBackgroundAudioMode {
            backgroundNotice = "Background playback activates once the app gains the audio background mode (X-021) — foreground playback is fully functional."
        }
    }

    static var hasBackgroundAudioMode: Bool {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
        return modes?.contains("audio") ?? false
    }

    var resolvedDuration: Double { song.manifest.duration_s }

    // MARK: - Engine lifecycle

    func prepare() {
        guard engine == nil else { return }
        let newEngine = AVAudioEngine()
        let mixerNode = newEngine.mainMixerNode

        guard let bundleDir = song.bundleDirectory else { return }
        for partInfo in song.manifest.parts {
            let url = bundleDir.appendingPathComponent(partInfo.stemFile)
            guard FileManager.default.fileExists(atPath: url.path) else {
                logger.error("stem missing: \(partInfo.stemFile, privacy: .public)")
                continue
            }
            do {
                let file = try AVAudioFile(forReading: url)
                let node = AVAudioPlayerNode()
                newEngine.attach(node)
                newEngine.connect(node, to: mixerNode, format: file.processingFormat)
                players[partInfo.part] = node
                files[partInfo.part] = file
            } catch {
                logger.error("stem decode failed \(partInfo.stemFile, privacy: .public): \(error)")
            }
        }
        engine = newEngine
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try newEngine.start()
            isEngineReady = true
            // THE CLOCK NODE: the first lane in the manifest's order is the
            // position's source of truth. Chosen ONCE so the anchor and the
            // elapsed time always come from the same node's timeline.
            clockPart = song.manifest.parts
                .sorted { $0.part.sortOrder < $1.part.sortOrder }
                .first { players[$0.part] != nil }?.part
            // THE DISPLAYED dB AND THE RENDERED GAIN MUST AGREE FROM THE
            // FIRST FRAME (the human's report: "it shows the vocals at
            // −2 dB but they are normally loud... once I start moving the
            // slider it works correctly"). The nodes start at volume 1.0, so
            // without this the app DISPLAYED the focus preset's attenuation
            // while the AUDIO played every lane at full level — the slider
            // only "started working" because moving it was the first thing
            // that applied a gain. Applying the model's gains here makes the
            // two agree from the first frame.
            applyAllGains()
            logger.notice("mixer engine started, lanes=\(self.players.count) (CPU log follows)")
        } catch {
            logger.error("engine start failed: \(error)")
            isEngineReady = false
        }
    }

    func teardown() {
        stopTicker()
        for node in players.values { node.stop() }
        engine?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        engine = nil
        players.removeAll()
        files.removeAll()
        isEngineReady = false
    }

    // MARK: - Transport

    func play() {
        prepare()
        guard isEngineReady else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        // Playing from the very end would schedule an empty segment and the
        // user would hear nothing — restart from the top instead (the
        // transport's own end-of-song stop left the position at the end).
        if transport.position_s >= transport.duration_s - 0.05 {
            transport.seek(to: 0)
        }
        scheduleAll(from: transport.position_s)
        transport.state = .playing
        startTicker()
        updateNowPlaying()
        logger.notice("play @ \(self.transport.position_s)")
    }

    func pause() {
        transport.state = .paused
        // Freeze position: players stop (positions re-schedule on resume).
        for node in players.values { node.stop() }
        stopTicker()
        updateNowPlaying()
    }

    /// Moves the playhead.
    ///
    /// The SEEK IS NOT A RESCHEDULE-AND-RESTART: the audio is re-scheduled
    /// only when the song is actually PLAYING, and the re-schedule starts the
    /// segment at the new position (the old code re-scheduled on every
    /// Slider frame, which is what the user heard as a restart).
    func seek(to seconds: Double) {
        transport.seek(to: seconds)
        if transport.state == .playing {
            scheduleAll(from: transport.position_s)
        }
        updateNowPlaying()
    }

    /// SCRUB — the drag preview.
    ///
    /// A drag fires the Slider's `set` on EVERY frame. Re-scheduling the
    /// audio on each of them restarts every lane's segment sixty times a
    /// second — the audible stutter the user reported. So the drag only
    /// MOVES THE PLAYHEAD (the UI follows the finger); the audio is
    /// re-scheduled ONCE, when the finger lifts (`commitScrub`).
    func scrub(to seconds: Double) {
        transport.seek(to: seconds)
    }

    /// COMMIT — the drag ended. The audio jumps to the scrubbed position
    /// once, and only once.
    func commitScrub() {
        if transport.state == .playing {
            scheduleAll(from: transport.position_s)
        }
        updateNowPlaying()
    }

    /// Arms an A/B region around the current position (drag-to-loop's audio
    /// counterpart; the notation entry point is UX A.2.4).
    ///
    /// L-624 (the human's device trip, items 4.6/4.8/4.9 — "the region loop
    /// only loops the seeker/slider the audio itself does not loop… the loop
    /// off function/button is not working… it currently cannot play with loop
    /// off… the loop is basically funtioning as a play or pause button").
    ///
    /// **THE ROOT CAUSE:** the old toggle changed the UI MODEL only — the
    /// already-scheduled audio segment was never re-cut. Arming the loop
    /// while playing therefore left the audio running to the end of the file
    /// while the slider wrapped at the loop's end (the UI-only wrap in
    /// `TransportModel.setPosition`) — "only the slider loops". Clearing the
    /// loop left the TRUNCATED segment in force, so playback did not resume
    /// until the human dragged the slider (a drag re-schedules) — "loop off
    /// occurs only when I manually move the slider" and "it cannot play with
    /// loop off".
    ///
    /// **THE FIX: the toggle re-cuts the AUDIO schedule, in BOTH
    /// directions.** Arming cuts the segment at the loop's end (and the
    /// segment's completion handler re-arms it at the loop's start — the
    /// region really loops); clearing cuts it to the end of the file again.
    func toggleLoopAroundCurrent() {
        // THE DECISION IS PURE (and pinned by the logic tests): arm a
        // ten-second region around the current position, or release it.
        transport.toggleLoopAroundCurrent()
        // THE AUDIO MUST FOLLOW THE TRANSPORT. Without this the model's loop
        // state and the audio's schedule disagree — and the slider lies
        // about what is playing.
        if transport.state == .playing {
            scheduleAll(from: transport.position_s)
        }
        updateNowPlaying()
    }

    /// The ticker: it READS the audio clock and publishes the position. It
    /// does NOT advance the position by a fixed wall-clock step — that drift
    /// is what the user saw (the seeker and the song disagreeing).
    func tick() {
        guard transport.state == .playing else { return }
        if let position = audioClockPosition() {
            transport.setPosition(position)
        }
        if transport.state == .stopped {
            for node in players.values { node.stop() }
            stopTicker()
        }
    }

    /// The song position measured from the AUDIO (the player node's own
    /// render timeline), relative to the last schedule's anchor.
    ///
    /// nil when no lane can report a time yet (the node has not rendered) —
    /// the caller then leaves the position alone rather than guessing.
    private func audioClockPosition() -> Double? {
        guard let clockPart, let node = players[clockPart] else { return nil }
        guard let nodeTime = node.lastRenderTime,
              let playerTime = node.playerTime(forNodeTime: nodeTime) else { return nil }
        let sampleRate = playerTime.sampleRate
        guard sampleRate > 0 else { return nil }
        let sample = Double(playerTime.sampleTime)
        if anchorSampleTime == nil {
            // The FIRST reading anchors the timeline: the host clock says
            // how long ago the schedule happened, the node's sample count
            // says how far the audio has travelled since.
            anchorSampleTime = sample
            anchorSampleRate = sampleRate
            anchorHostElapsed = CFAbsoluteTimeGetCurrent() - scheduleHost_s
            return scheduleAnchor_s + anchorHostElapsed
        }
        let elapsed = (sample - (anchorSampleTime ?? sample)) / anchorSampleRate
        return scheduleAnchor_s + anchorHostElapsed + elapsed
    }

    // MARK: - Mixing (MixerModel values applied verbatim)

    /// Intent entry points: the view forwards intent, MixerModel decides,
    /// gains glide onto the player nodes. (MixerModel is a value type; the
    /// view must not mutate it through the private(set) getter.)

    func setFader(_ value: Double, for part: Part) {
        mixer.setFader(value, for: part)
        applyAllGains()
    }

    /// L-625 (the human's device trip, item 4.3/4.4 — "pressing mute for one
    /// track mutes both tracks").
    ///
    /// **THE PURE MODEL WAS RIGHT; THE AUDIO LAYER WAS THE BUG.** The old
    /// code re-applied ONLY the changed lane's gain. **But muting the SOLOED
    /// lane silently DISARMS the solo** (a muted lane is not an *effective*
    /// solo), which changes EVERY OTHER lane's resolved gain — and those
    /// lanes were never re-applied, so they stayed at the solo's zero ⇒
    /// **TOTAL SILENCE.** The same class of bug in the other direction: a
    /// fader move on a solo-silenced lane never brought it back.
    ///
    /// **THE FIX: any change that can alter ANOTHER lane's resolved gain
    /// re-applies ALL lanes' gains.** (`applyAllGains` skips the lanes whose
    /// gain did not actually change, so this is still cheap.)
    func setMuted(_ muted: Bool, for part: Part) {
        mixer.setMuted(muted, for: part)
        applyAllGains()
    }

    func setSoloed(_ soloed: Bool, for part: Part) {
        mixer.setSoloed(soloed, for: part)
        applyAllGains() // solo/mute of one lane changes OTHER lanes' gains too
    }

    func applyFocus(to target: Part?) {
        mixer.applyFocus(to: target)
        applyAllGains()
    }

    func applyAllVoices() {
        mixer.applyAllVoices()
        applyAllGains()
    }

    private func lane(for part: Part) -> MixerLane? {
        mixer.lanes.first { $0.part == part }
    }

    /// Applies one lane's resolved gain, with the ~15 ms stepped glide
    /// (A.1.3) so a change never zippers.
    ///
    /// TWO GUARDS (both added for the device trip):
    ///   · **A lane whose gain did not change is SKIPPED** — the mixer now
    ///     re-applies all lanes whenever one lane's change can touch the
    ///     others, and re-gliding unchanged lanes would be noise.
    ///   · **A stale glide step is DISCARDED** — each lane's glide carries a
    ///     generation, so a second change cannot be overwritten by the first
    ///     change's still-running ramp (the old code could leave a lane at
    ///     the PREVIOUS target).
    func applyLaneGain(_ lane: MixerLane?) {
        guard let lane, let node = players[lane.part] else { return }
        let target = mixer.resolvedGain(for: lane.part)
        if let last = lastGainTargets[lane.part], abs(last - target) < 1e-6 {
            return // already there
        }
        let current = lastGainTargets[lane.part] ?? Double(node.volume)
        lastGainTargets[lane.part] = target
        let generation = (gainGenerations[lane.part] ?? 0) + 1
        gainGenerations[lane.part] = generation
        // ~15 ms stepped glide (A.1.3): 8 × 2 ms via the deterministic envelope.
        //
        // THE RAMP RUNS ON THE MAIN ACTOR (a Task, not a bare
        // DispatchQueue callback) so it can read this @MainActor class's
        // generation counter without a concurrency complaint — and so a
        // LATER change can cancel it: a stale ramp must never overwrite a
        // newer target (the old code could leave a lane at the PREVIOUS
        // target).
        let steps = MixerModel.glideSamples(from: current, to: target)
        Task { @MainActor [weak self, weak node] in
            for (index, value) in steps.enumerated() {
                if index > 0 {
                    try? await Task.sleep(nanoseconds: 2_000_000) // 2 ms per step
                }
                guard let self, let node else { return }
                // A LATER change owns this lane now — this ramp is stale.
                guard self.gainGenerations[lane.part] == generation else { return }
                node.volume = Float(value)
            }
        }
    }

    func applyAllGains() {
        for lane in mixer.lanes { applyLaneGain(lane) }
    }

    // MARK: - Scheduling (instant seek: precomputed files, frame offsets)

    private func scheduleAll(from position_s: Double) {
        // EVERY schedule is a new generation. The segment-completion handler
        // captures its generation and only re-arms if it is STILL the current
        // one. `node.stop()` fires the PREVIOUS segment's completion handler
        // — without this guard that stale handler re-scheduled the audio and
        // the song restarted in a loop (the human's "starts restarts/looping"
        // while the song kept playing).
        scheduleGeneration += 1
        let generation = scheduleGeneration
        scheduleAnchor_s = position_s
        scheduleHost_s = CFAbsoluteTimeGetCurrent()
        anchorSampleTime = nil
        anchorHostElapsed = 0

        // WITH A LOOP ARMED, THE SEGMENT ENDS AT THE LOOP'S END — not at the
        // end of the file. The old path scheduled the WHOLE remaining file
        // and only checked for a wrap when the file ran out, so an armed A/B
        // region played straight through the region and then jumped back:
        // the audio and the region disagreed, which is what the user heard as
        // "the song continues playing but the seeker does not move well".
        let loopEnd = transport.loop.map { min($0.upperBound, transport.duration_s) }

        for (part, node) in players {
            guard let file = files[part] else { continue }
            node.stop()
            let sampleRate = file.processingFormat.sampleRate
            let startFrame = AVAudioFramePosition(position_s * sampleRate)
            guard startFrame >= 0, startFrame < file.length else { continue }
            let endFrame = loopEnd.map {
                min(AVAudioFramePosition($0 * sampleRate), file.length)
            } ?? file.length
            guard endFrame > startFrame else { continue }
            let remaining = AVAudioFrameCount(endFrame - startFrame)
            node.scheduleSegment(file, startingFrame: startFrame, frameCount: remaining, at: nil) {
                // Segment played out (or was stopped). ONLY the CURRENT
                // generation may re-arm, and ONLY when a loop is armed.
                DispatchQueue.main.async { [weak self] in
                    guard let self,
                          self.scheduleGeneration == generation,
                          self.transport.state == .playing,
                          let loop = self.transport.loop else { return }
                    self.scheduleAll(from: loop.lowerBound)
                }
            }
            node.play()
        }
    }

    // MARK: - Lock-screen transport (degrades without X-021)

    private func updateNowPlaying() {
        let info: [String: Any] = [
            MPMediaItemPropertyTitle: song.manifest.title,
            MPNowPlayingInfoPropertyPlaybackRate: transport.state == .playing ? 1.0 : 0.0,
            MPMediaItemPropertyPlaybackDuration: transport.duration_s,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: transport.position_s,
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let pos = event as? MPChangePlaybackPositionCommandEvent {
                Task { @MainActor in self?.seek(to: pos.positionTime) }
                return .success
            }
            return .commandFailed
        }
    }

    // MARK: - Ticker (UI position only; audio timing stays in AVFoundation)

    private func startTicker() {
        stopTicker()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }
}
