import BackgroundTasks
import SwiftUI
import UIKit
import PitchLogic

/// L-630 (D-64 ruling 3, corrected and fixed by D-65) — the ONE place that asks
/// iOS for time while an import is alive. It ASKS. It is never promised
/// anything, and no line in the app says otherwise:
///
///   - LEAVING THE APP with an import alive takes a standard background
///     assertion — a short, system-sized grace. Its expiration hands the
///     assertion back and leaves the import alone: an import is never
///     cancelled because iOS ran out of patience.
///   - WHILE THE PROCESS IS MERELY SUSPENDED: a `BGProcessingTask`. A request
///     is submitted when an import starts. If iOS wakes the app while that
///     import is still alive in memory, the task is HELD until the import
///     ends — that is the time the import gets. If nothing is alive (the
///     process was launched fresh), the time goes straight back: the app
///     never holds a task to look busy.
///
/// WHAT THIS CANNOT DO (said here so nobody assumes it): there is no persisted
/// job. If iOS CLOSES the process, the import is gone and nothing resumes it —
/// a resumable import is the follow-up row L-634. Whether a sideloaded
/// install is ever granted a processing wake is a device fact nobody has
/// measured (D-51 §5); the import must be correct with or without it, and it
/// is. No entitlement is requested (`CODE_SIGN_ENTITLEMENTS` stays empty).
///
/// The decisions are PitchLogic's `ImportContinuation` (tested on Linux); this
/// type only talks to UIKit and BackgroundTasks.
@MainActor
final class ImportContinuationCenter {

    static let shared = ImportContinuationCenter()

    /// The ONE task the app may schedule — the same string as the single
    /// entry of `BGTaskSchedulerPermittedIdentifiers` in project.yml. The
    /// build-ipa verify step pins the plist, and this file, to that identifier.
    static let processingTaskIdentifier = "com.thesagezm.pitchnotes.import-processing"

    private var isImportInFlight = false
    private var backgroundAssertion = UIBackgroundTaskIdentifier.invalid
    private var heldProcessingTask: BGProcessingTask?
    /// Why the last request was refused, if it was (a debugging handle; the
    /// app's words do not depend on it).
    private(set) var lastRequestRefusal: String?

    private init() {}

    // MARK: - Launch

    /// Called from `PitchNotesApp.init` — a launch handler MUST be registered
    /// before the app finishes launching, or every later request is refused.
    func registerProcessingTask() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.processingTaskIdentifier, using: nil
        ) { task in
            // The launch handler is called on the main thread (the
            // BGTaskScheduler contract); the assertion makes that a checked
            // fact instead of an assumption.
            MainActor.assumeIsolated {
                ImportContinuationCenter.shared.processingTaskLaunched(task)
            }
        }
    }

    private func processingTaskLaunched(_ task: BGTask) {
        guard let processing = task as? BGProcessingTask else {
            task.setTaskCompleted(success: false)
            return
        }
        switch ImportContinuation.processingTaskPlan(inFlight: isImportInFlight) {
        case .hold:
            heldProcessingTask?.setTaskCompleted(success: true)
            heldProcessingTask = processing
            processing.expirationHandler = { [weak self] in
                Task { @MainActor [weak self] in self?.processingTaskExpired() }
            }
        case .complete:
            // Nothing is alive in this process and there is no persisted job
            // to pick up. The honest act is to hand the time straight back.
            processing.setTaskCompleted(success: true)
        }
    }

    private func processingTaskExpired() {
        guard let task = heldProcessingTask else { return }
        heldProcessingTask = nil
        // Hand the time back FIRST, and leave the import alone: it was not
        // finished, and cancelling it here would throw away work that is
        // merely frozen. If iOS resumes the process again, it carries on.
        task.setTaskCompleted(success: false)
        if isImportInFlight {
            submitProcessingRequest()
        }
    }

    private func completeHeldProcessingTask() {
        guard let task = heldProcessingTask else { return }
        heldProcessingTask = nil
        task.setTaskCompleted(success: true)
    }

    // MARK: - The import

    /// ImportModel reports its phase: a phase change is the one moment an
    /// import starts or stops being alive.
    func importInFlightChanged(_ inFlight: Bool) {
        guard inFlight != isImportInFlight else { return }
        isImportInFlight = inFlight
        if inFlight {
            submitProcessingRequest()
        } else {
            // The import ended (finished, failed or cancelled): give back
            // every minute iOS was holding for it.
            releaseBackgroundAssertion()
            completeHeldProcessingTask()
        }
    }

    // MARK: - The scene

    /// Called from the app root, so it fires whichever tab is in front.
    func scenePhaseChanged(_ scene: ScenePhase) {
        if scene != .background {
            completeHeldProcessingTask()
        }
        switch ImportContinuation.backgroundTime(
            scene: Self.activity(scene),
            inFlight: isImportInFlight,
            requestHeld: backgroundAssertion != UIBackgroundTaskIdentifier.invalid)
        {
        case .request:
            requestBackgroundAssertion()
        case .release:
            releaseBackgroundAssertion()
        case .leave:
            break
        }
    }

    private static func activity(_ scene: ScenePhase) -> ImportContinuation.SceneActivity {
        switch scene {
        case .active: return .active
        case .inactive: return .inactive
        case .background: return .background
        @unknown default: return .inactive
        }
    }

    // MARK: - Asking iOS

    private func requestBackgroundAssertion() {
        guard backgroundAssertion == UIBackgroundTaskIdentifier.invalid else { return }
        backgroundAssertion = UIApplication.shared.beginBackgroundTask(
            withName: "Import continuation"
        ) { [weak self] in
            // iOS is out of patience. The assertion goes back; the import
            // stays as it is (see processingTaskExpired).
            Task { @MainActor [weak self] in self?.releaseBackgroundAssertion() }
        }
    }

    private func releaseBackgroundAssertion() {
        guard backgroundAssertion != UIBackgroundTaskIdentifier.invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundAssertion)
        backgroundAssertion = UIBackgroundTaskIdentifier.invalid
    }

    private func submitProcessingRequest() {
        let request = BGProcessingTaskRequest(identifier: Self.processingTaskIdentifier)
        request.requiresNetworkConnectivity = false   // 100% offline, always
        request.requiresExternalPower = false         // an import is not a chore
        // No earliest date: the import is alive NOW. The system still picks
        // the moment — the app states no expectation of when.
        request.earliestBeginDate = nil
        do {
            try BGTaskScheduler.shared.submit(request)
            lastRequestRefusal = nil
        } catch {
            // Refused (Background App Refresh off, too many pending requests,
            // the identifier not permitted). The app then has no claim on
            // background time — which is all its words ever said.
            lastRequestRefusal = String(describing: error)
        }
    }
}
