import SwiftUI

// PitchNotes app entry — J-001 app shell v0. Replaces Leto's bootstrap stub
// (same path; at the M0 merge this file is the surviving version).
// Five-tab shell per Docs/UX.md §2: Learn, Library, Theory, Ear, Settings.
@main
struct PitchNotesApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // L-630 (D-65): the import's processing-task launch handler MUST be
        // registered before the app finishes launching, or every later request
        // is refused. The registration ASKS iOS for time; it is never a
        // promise of any.
        ImportContinuationCenter.shared.registerProcessingTask()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                // VoiceOver: announce the shell as a coherent whole, tabs are
                // individually labeled in RootTabView.
                .accessibilityLabel("PitchNotes")
                // L-630 (D-65): the scene reaches the import from HERE, so an
                // import asks iOS for time whichever tab is in front.
                .onChange(of: scenePhase) { phase in
                    ImportContinuationCenter.shared.scenePhaseChanged(phase)
                }
        }
    }
}
