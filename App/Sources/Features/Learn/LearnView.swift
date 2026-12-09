import SwiftUI
import PitchLogic
import EngineCore

/// Learn tab — M1: live tuner ribbon (J-101, MockEngine singer demo; the real
/// LivePitchEngine swaps in behind RibbonFrameSource at P-105 with zero view
/// changes). M4 (J-402): the graded session launcher grows around the ribbon —
/// the DEMO path grades the synthetic tracks (labelled); the real-bundle path
/// arrives with the library wiring (the same launcher takes a bundle's
/// `rawTracks` + directory and reads its corrections through C-14).
///
/// L-622 (the human's list): THE DEMOS GO AWAY ONCE THE HUMAN HAS CONFIGURED
/// SOMETHING. The demo session is a FIRST-RUN affordance: it is offered while
/// the library holds no real song, and it disappears the moment an import
/// lands — the demo can never sit next to the human's own work and be
/// mistaken for it.
///
/// L-621 (the human's list): **THE VOCAL RANGES ARE VISIBLE HERE.** The human
/// asked "when am i supposed to see the vocal ranges and calibration??" — the
/// answer is: the ranges are on THIS screen (every voice part's contract
/// range, the same C-6.1 presets the tuner draws and the assignment engine
/// uses), and the per-song calibration lives with the song's piano roll
/// (Library → the song → Piano roll).
struct LearnView: View {
    /// The library's state (owned by the shell — L-622): the demo is offered
    /// only while there is no real song on the phone.
    @ObservedObject var libraryModel: LibraryModel
    @State private var isLauncherPresented = false
    @State private var session: LearnSessionModel?

    /// True while the phone holds no imported song (the first-run state).
    private var hasRealSongs: Bool { !libraryModel.songs.isEmpty }

    var body: some View {
        // L-632 (the human's device report: "texts are overlapping" in the
        // Learn tab). **THE ROOT CAUSE WAS A LAYOUT CRUSH, NOT A FONT:** this
        // column is the tuner + the graded-session card + the vocal-ranges
        // card, and it no longer fits on a phone screen. The column was NOT
        // scrollable, so the only flexible view in it — the ribbon canvas —
        // was squeezed towards ZERO height. With a near-zero height the
        // canvas's semitone spacing collapsed too, so EVERY octave label
        // (C2, C3, C4…) was drawn at the SAME y and the note names were
        // printed on top of each other. The same squeeze pushed the
        // tuner's readout capsule out of the ribbon so it overlapped the
        // controls under it.
        //
        // THE FIX: the column SCROLLS (the content is honestly taller than
        // the screen — the ranges card alone is seven rows), the ribbon has
        // a minimum height (TunerRibbonView), and the canvas refuses to
        // draw labels that would collide. `minHeight: proxy.size.height`
        // keeps the column one screen tall when the content is SHORTER than
        // the screen, so the ribbon still fills the free space.
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: Token.Spacing.s3) {
                    TunerRibbonView()
                    sessionEntry
                    vocalRanges
                }
                .frame(minHeight: proxy.size.height, alignment: .top)
            }
        }
        .sheet(isPresented: $isLauncherPresented) {
            SessionLauncherView(
                rawTracks: MockNoteTracks.demoTracks(),
                bundleDirectory: nil,
                songTitle: "Demo song",
                bundleId: "demo-bundle",
                isDemo: true,
                detectedTuningCents: 0,
                tuningOverride: nil) { model in
                    isLauncherPresented = false
                    session = model
                    model.start()
                }
        }
        .fullScreenCover(item: $session) { model in
            SessionView(model: model) { session = nil }
        }
    }

    // MARK: - The graded session entry

    /// The graded session's entry point.
    ///
    /// L-622: while the library is EMPTY the demo session is the only way to
    /// try the screen (and it is labelled as synthetic, everywhere). Once the
    /// human has imported a song, the demo is GONE and the entry points at the
    /// real work: Library → the song → "Learn this song (graded session)".
    @ViewBuilder
    private var sessionEntry: some View {
        if hasRealSongs {
            VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                Label("Start a graded session", systemImage: "music.mic")
                    .font(Token.Fonts.body)
                    .foregroundStyle(Color.pnTextSecondary)
                Text("Open the Library, tap your song, then tap “Learn this song (graded session)”. It runs over your own track — the demo session is gone once you have a song of your own.")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Token.Spacing.s2)
            .background(Color.pnSurface, in: RoundedRectangle(cornerRadius: Token.Radius.card))
        } else {
            Button {
                isLauncherPresented = true
            } label: {
                Label("Start a graded session (demo)", systemImage: "music.mic")
            }
            .buttonStyle(.borderedProminent)
            Text("This is a DEMO with synthetic notes and a synthetic singer — no song of yours is involved. Import a song and the demo disappears.")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
        }
    }

    // MARK: - The vocal ranges (L-621)

    /// Every voice part's range — the CONTRACT's C-6.1 presets, the same ones
    /// the tuner draws and the voice assignment scores against.
    ///
    /// The human asked where the ranges are: HERE, without hunting. The
    /// per-song calibration (the user's own names and range nudges) is with
    /// the song — the footer says exactly where.
    private var vocalRanges: some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s1) {
            Text("Vocal ranges")
                .font(Token.Fonts.body)
            ForEach(PartRangeChips.all, id: \.part) { range in
                HStack {
                    Text(range.part.displayName)
                        .font(Token.Fonts.caption)
                    Spacer()
                    Text(range.presetName)
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.pnTextSecondary)
                }
            }
            Text("These are the standard ranges. To adjust them for a song (or rename a part), open the song in the Library → Piano roll → ranges. The tuner and the voice assignment use the same ranges.")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Token.Spacing.s2)
        .background(Color.pnSurface, in: RoundedRectangle(cornerRadius: Token.Radius.card))
    }
}

/// Identifiable so the model can drive a fullScreenCover(item:) — the id is
/// the OBJECT's identity (stable for the session's lifetime; not a timestamp).
extension LearnSessionModel: Identifiable {
    // `nonisolated`: the witness touches no isolated state (it only forms the
    // object's identity), but a @MainActor class's default-isolated witness
    // would cross into main-actor-isolated code wherever `Identifiable` is
    // required from a nonisolated context. The conformance stays — the model
    // still drives .fullScreenCover(item:) in LearnView and BundleInspectorView.
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
