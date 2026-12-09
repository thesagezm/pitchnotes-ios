import Foundation
import SwiftUI
import UniformTypeIdentifiers
import EngineCore
import PitchLogic

// ImportModel (J-201) — the import flow's state machine (UX §5.1, folded onto
// C-8's three stages): pick → setup → staged import (decode → separate →
// assemble) → done, with cooperative cancel and every error state from
// ImportFailure.cause. NEVER blocks the main thread: all engine + file work
// runs in the import Task; the main actor only receives progress snapshots
// and state transitions.
//
// Interruption safety: a cancelled or killed import leaves no partial bundle
// (engine removes staging per C-2.2); if iOS CLOSES the app mid-import the
// process is gone and the UI is idle on relaunch — nothing partial ever
// appears. A merely SUSPENDED process keeps the Task where it froze and may
// carry on when iOS resumes it (not device-verified, D-51 §5).
//
// L-630 (D-65): the import sheet can be PUT AWAY while the import keeps
// running — a dismissal no longer cancels. The pure decisions are PitchLogic's
// `ImportContinuation`; the Library banner is the way back.

@MainActor
final class ImportModel: ObservableObject {

    // MARK: - Phase

    enum Phase: Equatable {
        case idle
        /// Setup screen for the picked file (title prefill, size, format).
        case setup(SetupInfo)
        case running
        /// Cancel was tapped; the engine is finishing its cooperative unwind.
        case cancelling
        case completed(title: String)
        case failed(ImportError)
    }

    struct SetupInfo: Equatable {
        let url: URL
        let title: String
        let sizeBytes: Int64
        let formatLabel: String
    }

    @Published private(set) var phase: Phase = .idle {
        didSet {
            // L-630 (D-65): a phase change is the one moment an import starts
            // or stops being alive — the continuation center asks iOS for time
            // only while one is.
            ImportContinuationCenter.shared.importInFlightChanged(isImportInFlight)
        }
    }
    @Published private(set) var progress: ImportProgress?
    /// Wall-clock start of the running import (elapsed display; nil when idle).
    @Published private(set) var importStartedAt: Date?
    /// Engine-build honesty counters (C-8 violations observed at the UI).
    @Published private(set) var progressViolations: Int = 0
    @Published private(set) var thermalAdvice: ImportThermalGate.Advice = .none
    /// Recent imports (newest first; the "recent imports list" AC).
    @Published private(set) var recentRecords: [BundleRecord] = []
    /// L-630 (D-65): true while the import sheet is PUT AWAY — with the import
    /// still running, or with an outcome that arrived out of sight still
    /// waiting to be seen. The Library banner stands in for the sheet.
    @Published private(set) var isImportHidden = false

    @Published var isImportPickerPresented = false
    /// Editable display title (prefilled from the filename at pick time).
    @Published var setupTitle = ""
    /// Which engine the LAST import ran on (J-208) — the import screen shows
    /// it, so a mock demo can never be mistaken for a real separation
    /// (D-12 honesty; Leto 21:55Z §1c: the M2 gate requires the REAL path).
    @Published private(set) var engineKind: ImportEngineKind = .mock
    /// What the NEXT import will do, BEFORE it runs (J-208, session 6): the
    /// real engine compiled in? the weights on the device? The demo script
    /// (UX §10.2 step 0) reads the badge BEFORE the import, so this must not
    /// wait for an import to have happened.
    @Published private(set) var availability: ImportEngineAvailability = .mockOnly
    /// The import-pass metrics of the LAST import (J-206): separation RTF,
    /// peak resident footprint, thermal start→end. nil until an import has
    /// run (never zeros — "not measured" must not read as "measured 0").
    @Published private(set) var metrics: ImportDeviceMetrics?
    /// The peak footprint seen SO FAR (live during the import).
    @Published private(set) var livePeakResidentBytes: UInt64?
    /// The user's two import choices (L-611 + L-612), loaded from the
    /// device-local store at launch and persisted on every change.
    ///
    /// `removeInstruments` = FALSE is the BYPASS (no separation runs — the
    /// song is imported as one vocal track, exactly as recorded).
    /// `thermalRegulatorEnabled` = FALSE switches off the between-window
    /// thermal waits (the import runs at full speed; iOS still protects the
    /// device on its own).
    @Published var importSettings: ImportSettings
    /// The instrument-removal mode of the LAST import — so the done screen
    /// can say what actually happened ("Imported as-is — no separation was
    /// run") instead of leaving the human to guess (D-12 honesty).
    @Published private(set) var lastImportInstrumentRemoval: InstrumentRemovalMode = .remove
    /// L-613: what the LAST import produced for the NOTE TRACKS — the parts
    /// that carry `notes/<PART>.json`, or the honest reason there are none
    /// (the basic-pitch weights were not on this device). The done screen
    /// says it; it never shows a note-track badge for a bundle that has
    /// none (D-12 honesty).
    @Published private(set) var lastImportNoteTracks: ImportNoteTracks = .modelNotInstalled
    /// L-620: what the LAST import did with the VOICES — `.notRequested` for
    /// the mixed set, the split's summary when it ran, and the honest REASON
    /// when a per-voice set was chosen and the split could not run (the
    /// bundle is then the mixed shape). The done screen says it; it never
    /// shows a split badge for a bundle that was not split (D-12 honesty).
    @Published private(set) var lastImportVoiceSplit: VoiceSplitOutcome = .notRequested

    // FLAC has no static UTType member (UniformTypeIdentifiers ships
    // .mp3/.wav/.mpeg4Audio/.aiff); the system-declared UTI is org.xiph.flac,
    // which AVAudioFile decodes natively. .audio keeps the picker usable if
    // the identifier is ever unavailable.
    static let flac = UTType("org.xiph.flac") ?? .audio
    static let supportedTypes: [UTType] = [.mp3, flac, .wav, .mpeg4Audio, .aiff]

    private var store: BundleStore?
    private var importTask: Task<Void, Never>?
    private var tracker = ImportProgressTracker()
    /// The separation pass, measured from the C-8 stage stream (J-206).
    /// See `SeparationTimer` for why the number comes from the progress
    /// events and not from wrapping the `separate()` call.
    private var separationTimer = SeparationTimer()
    /// The thermal state at the band edges (the AC: thermal at start/end of
    /// the separation pass). Sampled on the band transitions, not per event.
    private var thermalAtSeparationStart: ThermalLevel = .nominal
    private var thermalAtSeparationEnd: ThermalLevel = .nominal
    private var scopedURL: URL?
    private var thermalObserver: NSObjectProtocol?
    /// The import-pass metrics collector (J-206) — samples the resident
    /// footprint while the import runs.
    private let metricsCollector = ImportMetricsCollector()
    /// The engine seam (J-208): the app resolves the REAL engine when it is
    /// compiled in and its weights are on disk; previews/tests inject the
    /// mock explicitly.
    ///
    /// **nil = resolve AT IMPORT TIME** (J-208, session 6): the weights can
    /// arrive after the app launched — that IS the demo flow (Settings →
    /// Models → Download → Import). Resolving once at launch froze the
    /// decision at launch: on a real build the import failed with "the model
    /// is not on this device yet" although the human had just downloaded it,
    /// and on a mock-only build the import silently ran the MOCK with the
    /// weights sitting on the device (the exact D-12 failure Leto ruled
    /// against). So an injected factory wins (previews/tests), and the
    /// shipping resolution happens per import.
    private let injectedEngineFactory: ImportEngineFactory?

    /// - Parameter engineFactory: nil = the shipping resolution (real engine
    ///   when available, mock otherwise — see `ImportEngineResolver`).
    init(engineFactory: ImportEngineFactory? = nil) {
        self.injectedEngineFactory = engineFactory
        self.importSettings = ImportSettingsStore.load()
        refreshAvailability()
        Task.detached(priority: .userInitiated) { [weak self] in
            let store = try? BundleStore.makeDefault()
            await MainActor.run { [weak self] in
                self?.store = store
                self?.refreshRecentRecords()
            }
        }
        observeThermal()
    }

    /// The factory for THIS import — resolved now, not at launch.
    private func resolveEngineFactory() -> ImportEngineFactory {
        if let injectedEngineFactory { return injectedEngineFactory }
        // L-613: the note-track weights are resolved AT IMPORT TIME too —
        // they can arrive after the app started (Settings → Models). A
        // missing basic-pitch model does NOT block the import (the bundle
        // simply carries no note tracks, and the result line says exactly
        // that — never a fabricated track).
        return ImportEngineResolver.factory(
            modelURL: ModelCache.verifiedModelURL(named: "htdemucs"),
            noteTrackModelURL: ModelCache.verifiedModelURL(named: "basic-pitch"))
    }

    // MARK: - The two optional import choices (L-611 + L-612)

    /// Turns the instrument-removal choice on or off and persists it.
    ///
    /// The choice survives a relaunch (the device-local store) so the human
    /// does not have to re-pick it for every song — and the sheet always
    /// shows the CURRENT value, so the toggle never lies about what the next
    /// import will do.
    func setRemoveInstruments(_ enabled: Bool) {
        importSettings.removeInstruments = enabled
        ImportSettingsStore.save(importSettings)
    }

    /// Turns the thermal regulator on or off and persists it.
    func setThermalRegulatorEnabled(_ enabled: Bool) {
        importSettings.thermalRegulatorEnabled = enabled
        ImportSettingsStore.save(importSettings)
    }

    /// L-620: chooses the song's VOICE SET and persists it.
    ///
    /// The voice set is the USER's call (D-63 §3) — the engine never guesses
    /// a voicing from the mix. The choice sticks across imports (the human
    /// should not have to re-pick it for every song) and the sheet always
    /// shows the CURRENT value, so the picker never lies about what the
    /// next import will do.
    func setVoiceSet(_ voiceSet: VoiceSetPreset) {
        importSettings.voiceSet = voiceSet
        ImportSettingsStore.save(importSettings)
    }

    /// Re-reads the engine availability (compile-time flag + the weights on
    /// disk). Called when the import screen appears — the human's path is
    /// Settings → Models (download) → Import, so the badge must catch up
    /// when they come back.
    func refreshAvailability() {
        let modelPresent = ModelCache.verifiedModelURL(named: "htdemucs") != nil
        availability = ImportEngineAvailability.resolve(
            compiledIn: RealEngineBuild.isCompiledIn,
            modelPresent: modelPresent)
    }

    deinit {
        if let thermalObserver {
            NotificationCenter.default.removeObserver(thermalObserver)
        }
    }

    // MARK: - Picker + setup

    func handlePickerResult(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            // Dismissing the picker is not an error (C-8 cancellation
            // semantics) — silently reset.
            if ImportFailure.cause(from: error) != .cancelled {
                phase = .failed(ImportFailure.cause(from: error))
            }
        case .success(let urls):
            guard let url = urls.first else { return }
            openSetup(for: url)
        }
    }

    func openSetup(for url: URL) {
        let gotScope = url.startAccessingSecurityScopedResource()
        scopedURL = gotScope ? url : nil // nil scope for app-container files is fine

        let name = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int64 ?? 0
        phase = .setup(SetupInfo(
            url: url,
            title: url.deletingPathExtension().lastPathComponent,
            sizeBytes: size,
            formatLabel: ext.uppercased()))
        setupTitle = url.deletingPathExtension().lastPathComponent
        isImportHidden = false
        refreshThermalAdvice()
    }

    // MARK: - Import lifecycle

    func beginImport() {
        guard case .setup(let info) = phase, let store else { return }

        // Pre-flight: disk budget (fail BEFORE the long job, not at first
        // write).
        //
        // THE VOLUME THAT MATTERS IS THE APP'S OWN CONTAINER (the bundle is
        // written into Application Support/PitchNotes/Bundles). The previous
        // code asked the PICKED FILE's volume how much space was free — a
        // Files/iCloud/external provider reports ITS OWN quota there, not
        // the phone's, so the import refused with "Not enough storage" on a
        // device with gigabytes free (the human's report, 2026-11-30). It
        // also used the OPPORTUNISTIC capacity key, which is a low-water
        // mark the system reserves for purgeable data and can read as near
        // zero on a healthy device. `volumeAvailableCapacityForImportantUsage`
        // is the key that describes what a real import can use.
        //
        // A failed/unknown capacity query → PROCEED (the pre-flight exists
        // to avoid a long job that cannot finish, not to guess); the pure
        // decision (and the source-file rule) lives in PitchLogic's
        // ImportDiskBudget so it is unit-tested.
        if let available = Self.availableCapacityBytes(at: store.root) {
            if case .short(let needed, let avail) = ImportDiskBudget.verdict(
                sourceBytes: info.sizeBytes,
                availableBytes: available,
                measuredOn: .appContainer) {
                phase = .failed(.diskFull(neededBytes: needed, availableBytes: avail))
                stopSecurityScope()
                return
            }
        }

        tracker = ImportProgressTracker()
        separationTimer = SeparationTimer()
        thermalAtSeparationStart = ThermalLevelBridge.current
        thermalAtSeparationEnd = ThermalLevelBridge.current
        progress = nil
        progressViolations = 0
        importStartedAt = Date()
        metrics = nil
        livePeakResidentBytes = nil
        isImportHidden = false
        // J-206: sample the resident footprint for the whole import; the
        // §8 budget is about the PEAK, not the last value.
        metricsCollector.start()
        phase = .running

        // The engine seam (J-208): the app never names a concrete engine at
        // the call site. The REAL engine (post paul→main) THROWS with an
        // actionable message when its weights are missing — it never falls
        // back to the mock silently (D-12 honesty).
        let handle: ImportEngineHandle
        do {
            // Resolved HERE, per import (J-208, session 6): the weights may
            // have arrived since the app launched.
            //
            // The user's two choices ride along (L-611 + L-612): the
            // instrument-removal mode decides WHICH separator is injected
            // (the real one, or the bypass that keeps the source as-is) and
            // the thermal mode decides the pacing table the driver uses.
            handle = try resolveEngineFactory().makeEngine(
                bundleRoot: store.root,
                options: importSettings.importOptions)
        } catch {
            phase = .failed(ImportFailure.cause(from: error))
            stopSecurityScope()
            return
        }
        engineKind = handle.kind
        lastImportInstrumentRemoval = importSettings.instrumentRemovalMode

        let sourceURL = info.url
        let title = setupTitle.isEmpty ? info.title : setupTitle

        importTask = Task { [weak self] in
            guard let self else { return }
            let engine = handle.engine
            engine.setImportProgressHandler { progress in
                // C-8: handler runs on an ARBITRARY queue — hop to main; the
                // tracker (pure) enforces monotonicity on ingest.
                Task { @MainActor [weak self] in
                    guard let self, case .running = self.phase else { return }
                    let enforced = self.tracker.feed(
                        stage: progress.stage, fraction: progress.fraction, detail: progress.detail)
                    self.progress = enforced
                    self.progressViolations =
                        self.tracker.clippedNonMonotonicEvents + self.tracker.rejectedEvents
                    // J-206: the separation band is measured from the stage
                    // stream (the one signal both call shapes share — the
                    // atomic `importSong` path has no app-visible `separate`
                    // call to wrap). The thermal state is sampled exactly at
                    // the band edges (the AC: thermal at start/end).
                    switch self.separationTimer.observe(stage: progress.stage, at: Date()) {
                    case .opened:
                        self.thermalAtSeparationStart = ThermalLevelBridge.current
                    case .closed:
                        self.thermalAtSeparationEnd = ThermalLevelBridge.current
                    case .none:
                        break
                    }
                }
            }
            do {
                // ONE call shape for both engines (J-208, session 7): the
                // seam's `runImport` is the ATOMIC import for the real engine
                // (it owns decode → separate → assemble → atomic publish) and
                // the frozen C-3 pair for the mock. The app never names a
                // concrete engine and never has to know which shape it got.
                let published = try await handle.runImport(sourceURL, title)
                // J-206: the metrics cover the SEPARATION pass (the engine
                // work the §8 budget and the L-204 AC talk about): its wall
                // time (from the stage band), the source duration it
                // separated, and the thermal state at both ends of the pass.
                let peakBytes = metricsCollector.stop()
                self.livePeakResidentBytes = peakBytes
                // HONESTY (D-12): if the band was never observed, there is NO
                // separation number to report — a fabricated 0.0 would read as
                // "infinitely fast" in the RTF line. No metrics at all is the
                // truthful state.
                if let separationWallTime = self.separationTimer.separationWallTime_s {
                    self.metrics = ImportDeviceMetrics(
                        separationWallTime_s: separationWallTime,
                        sourceDuration_s: published.duration_s,
                        peakResidentBytes: peakBytes,
                        thermalAtStart: self.thermalAtSeparationStart,
                        thermalAtEnd: self.thermalAtSeparationEnd,
                        sourceDurationIsEstimate: handle.kind == .mock)
                } else {
                    self.metrics = nil
                }

                // Post-separate bookkeeping OFF the main actor (file I/O):
                // consumer-rule completeness check (C-2.2) + index register.
                // C-9: prefer the producer's id; fall back to the rule-3
                // derivation from a stem URL (verified against song.json, the
                // completion marker — a half-written bundle is never
                // registered).
                let record = try await Task.detached(priority: .utility) { () -> BundleRecord in
                    let resolvedID = BundleIdentityResolver.resolveBundleID(
                        producerID: published.bundleID,
                        stems: published.stems,
                        bundleRoot: store.root)
                    guard let id = resolvedID,
                          store.isCompleteBundle(at: store.root.appendingPathComponent(id, isDirectory: true)) else {
                        throw EngineError.importFailed("completed bundle failed the completeness check")
                    }
                    let bookmark = try? sourceURL.bookmarkData()
                    return BundleRecord(
                        id: id,
                        title: title,
                        sourceFileName: sourceURL.lastPathComponent,
                        sourceBookmark: bookmark,
                        addedAt: Date(),
                        duration_s: published.duration_s)
                }.value
                try await Task.detached(priority: .utility) {
                    try store.register(record)
                }.value

                self.tracker.finish(detail: "done")
                self.progress = self.tracker.snapshot
                // L-613: the note-track outcome, from the DISK TRUTH (the
                // manifest's declarations) — the same way the stems are read.
                self.lastImportNoteTracks = ImportNoteTracks.outcome(
                    parts: published.noteTrackParts,
                    modelInstalled: ModelCache.verifiedModelURL(named: "basic-pitch") != nil)
                // L-620: the voice outcome — the split's summary, or the
                // honest reason the split could not run (the bundle is then
                // the mixed shape). `.notRequested` for the mixed set.
                self.lastImportVoiceSplit = published.voiceSplit
                self.phase = .completed(title: title)
                self.refreshRecentRecords()
                self.stopSecurityScope()
            } catch {
                // C-8: cancellation or error mid-import → staging removed by
                // the engine; NO partial bundle exists to clean up here.
                let cause = ImportFailure.cause(from: error)
                self.livePeakResidentBytes = self.metricsCollector.stop()
                self.phase = cause == .cancelled ? .idle : .failed(cause)
                self.stopSecurityScope()
            }
        }
    }

    /// [Cancel] — cooperative: cancels the Task; the engine throws
    /// CancellationError between chunks and removes its staging dir.
    func cancelImport() {
        guard case .running = phase else { return }
        phase = .cancelling
        importTask?.cancel()
    }

    /// Sheet dismissal / [OK] / [Done] — always resets to idle.
    func reset() {
        importTask?.cancel()
        importTask = nil
        tracker = ImportProgressTracker()
        separationTimer = SeparationTimer()
        progress = nil
        importStartedAt = nil
        livePeakResidentBytes = metricsCollector.stop()
        phase = .idle
        isImportHidden = false
        stopSecurityScope()
    }

    // MARK: - L-630: the sheet goes away, the import stays (D-65)

    /// [Hide] — puts the sheet away; the import KEEPS RUNNING.
    func hideImport() {
        guard isImportInFlight else { return }
        isImportHidden = true
    }

    /// The sheet was dismissed (a swipe, or [Close]). With an import alive
    /// that only hides the sheet — it used to CANCEL the import, which made
    /// the import modal in practice (D-65 §1). With nothing in flight it is
    /// the plain reset it always was.
    func sheetDismissed() {
        // A dismissal this model asked for ([Hide]) is reported by SwiftUI a
        // moment later; by then the import may have ended — its outcome still
        // waits on the banner, so nothing is reset here.
        guard !isImportHidden else { return }
        switch ImportContinuation.sheetDismissal(inFlight: isImportInFlight) {
        case .keepRunning:
            isImportHidden = true
        case .reset:
            reset()
        }
    }

    /// The Library banner's [Show] — brings the sheet back (to its progress,
    /// or to an outcome that arrived out of sight).
    func showImport() {
        isImportHidden = false
    }

    // MARK: - Scene phase (interruption safety)

    /// The free space on the volume that holds the APP's data — the volume
    /// the bundle is written to.
    ///
    /// `volumeAvailableCapacityForImportantUsage` is the honest key here: the
    /// OPPORTUNISTIC key is a low-water value the system keeps for
    /// purgeable data and can read as (near) zero on a device with plenty of
    /// room — which is exactly how the human's import refused with "Not
    /// enough storage" on a phone with free space.
    ///
    /// nil when the query fails — the caller then proceeds and a real write
    /// error surfaces honestly instead of a guessed refusal.
    static func availableCapacityBytes(at url: URL) -> Int64? {
        guard let values = try? url.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let available = values.volumeAvailableCapacityForImportantUsage,
              available >= 0 else { return nil }
        return available
    }

    var isImportInFlight: Bool {
        switch phase {
        case .running, .cancelling: return true
        default: return false
        }
    }

    /// The CURRENT thermal level (the platform-neutral one the pure copy
    /// speaks). Read on demand so the setup sheet's thermal line reflects
    /// the device's state at the moment it is drawn, not a stale sample.
    var currentThermalLevel: ThermalLevel {
        ThermalLevelBridge.current
    }

    // MARK: - Thermal (AGENTS §8)

    private func observeThermal() {
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshThermalAdvice() }
        }
        refreshThermalAdvice()
    }

    private func refreshThermalAdvice() {
        thermalAdvice = ImportThermalGate.advice(for: ThermalLevelBridge.current)
    }

    // MARK: - Recent imports

    func refreshRecentRecords() {
        guard let store else { return }
        recentRecords = store.scan()
    }

    // MARK: - Security scope

    private func stopSecurityScope() {
        if let scopedURL {
            scopedURL.stopAccessingSecurityScopedResource()
            self.scopedURL = nil
        }
    }
}

/// Darwin bridge: ProcessInfo.thermalState → platform-neutral ThermalLevel
/// (the pure gate lives in PitchLogic; P-202's engine pacing consumes the same
/// levels).
enum ThermalLevelBridge {
    static var current: ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .fair
        }
    }
}
