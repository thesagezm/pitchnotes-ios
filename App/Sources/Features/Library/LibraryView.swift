import SwiftUI
import PitchLogic

/// Library tab (J-002 → X-006 → J-202). Real imported songs ONLY — disk
/// truth via BundleStore.scan() (a bundle exists IFF song.json parses;
/// cancelled imports' *.tmp staging never surfaces). L-617: the MockEngine
/// demo catalog is gone, so an empty library shows an honest empty state.
/// Rows carry duration, part chips, a cappella/confidence badges, on-disk
/// size, import date and swipe-to-delete. Storage totals in the header.
struct LibraryView: View {
    /// The library's state is owned by the shell (L-622) so the Learn tab can
    /// see the same truth — one scan of the disk, one model.
    @ObservedObject var model: LibraryModel
    @StateObject private var importModel = ImportModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var songToDelete: LibrarySong?

    var body: some View {
        Group {
            if model.isLoading {
                // L-618: the library load is a disk walk — it shows its
                // indicator (the copy is the tested one).
                ProgressView(LongOperationCopy.loadingLibrary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.pnBackground)
            } else {
                songList
            }
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    importModel.isImportPickerPresented = true
                } label: {
                    Image(systemName: "plus")
                }
                // L-630 (D-65): the import sheet can be put away while the
                // import runs, so this button is reachable meanwhile — and a
                // second pick would walk over a live import.
                .disabled(importModel.isImportInFlight)
                .accessibilityLabel("Import song")
                .accessibilityHint(importModel.isImportInFlight
                    ? ImportContinuationCopy.anotherImportHint
                    : "Pick an MP3, FLAC, WAV or M4A file to import")
            }
        }
        .fileImporter(
            isPresented: $importModel.isImportPickerPresented,
            allowedContentTypes: ImportModel.supportedTypes,
            allowsMultipleSelection: false
        ) { importModel.handlePickerResult($0) }
        // L-630 (D-65): the sheet is up unless the human put it away — and a
        // dismissal with an import alive no longer cancels it.
        .sheet(isPresented: Binding(
            get: { importModel.phase != .idle && !importModel.isImportHidden },
            set: { if !$0 { importModel.sheetDismissed() } }
        )) {
            ImportFlowSheet(model: importModel)
        }
        .onChange(of: scenePhase) { _ in
            // L-630 (D-65): the scene now reaches the import from the app
            // root (PitchNotesApp → ImportContinuationCenter), so an import
            // asks for background time whichever tab is in front.
            // Coming back from Settings → Models (the human downloaded the
            // weights there): the notice must disappear, and the import
            // sheet's badge must read "Real engine — ready".
            importModel.refreshAvailability()
        }
        // Import completed → disk truth changed → reload (new bundle appears).
        .onChange(of: importModel.phase) { phase in
            if case .completed = phase {
                Task { await model.load() }
            }
        }
        .confirmationDialog(
            "Delete song?",
            isPresented: Binding(
                get: { songToDelete != nil },
                set: { if !$0 { songToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let song = songToDelete { model.delete(song) }
                songToDelete = nil
            }
            Button("Cancel", role: .cancel) { songToDelete = nil }
        } message: {
            Text("“\(songToDelete?.manifest.title ?? "")” and its stems are removed from this iPhone. The original file you imported is not touched.")
        }
    }

    private var songList: some View {
        List {
            // L-630 (D-65): an import whose sheet was put away — its progress
            // while it runs, its outcome until it has been seen.
            if importModel.importBanner.isShown {
                ImportBannerView(model: importModel) { importModel.showImport() }
            }
            if let error = model.loadErrorMessage {
                errorBanner(error)
            }
            // J-207/J-208: the on-demand trigger for the one-time model
            // download — a plain, non-modal notice (never a modal that would
            // interrupt a demo), shown only when this build HAS the real
            // engine and the weights are simply not on the device yet.
            if importModel.availability == .realModelMissing {
                modelNeededBanner
            }
            storageHeader
            if model.songs.isEmpty {
                emptyState
            } else {
                Section("Songs") {
                    ForEach(model.songs) { song in
                        NavigationLink {
                            BundleInspectorView(song: song) { override in
                                model.setTuningOverride(song, override: override)
                            }
                        } label: {
                            SongRow(song: song)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if song.isImported {
                                Button(role: .destructive) {
                                    songToDelete = song
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                // L-618: the delete action is disabled while a
                                // delete runs — a second tap cannot start a
                                // second one.
                                .disabled(model.operation?.isRunning == true)
                                .accessibilityLabel("Delete \(song.manifest.title)")
                            }
                        }
                        .accessibilityLabel(songRowLabel(song))
                        // L-618: the row being deleted shows the indicator.
                        if model.deletingSongID == song.record?.id,
                           let operation = model.operation {
                            LongOperationProgressView(progress: operation)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
    }

    /// The one-time model download notice (J-207) — honest, non-modal, and
    /// gone the moment the weights are on the device.
    private var modelNeededBanner: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                    Text("Separation model not downloaded yet")
                        .font(Token.Fonts.body)
                        .fontWeight(.semibold)
                    Text("Imports need the htdemucs weights (84 MB, one time). Download them in Settings → Models; the checksum is verified and the file is cached for offline use.")
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.pnTextSecondary)
                }
            } icon: {
                Image(systemName: "arrow.down.circle")
                    .font(.title3)
                    .foregroundStyle(Color.pnAccent)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Separation model not downloaded yet. Imports need the htdemucs weights, one time. Download them in Settings, Models. The checksum is verified and the file is cached for offline use.")
    }

    // MARK: - Header, error, empty

    private var storageHeader: some View {
        Section {
            VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                HStack {
                    Image(systemName: "internaldrive")
                        .foregroundStyle(Color.pnTextSecondary)
                        .accessibilityHidden(true)
                    Text("\(model.storageSummary) on device")
                        .font(Token.Fonts.caption)
                        .fontWeight(.semibold)
                    Spacer()
                    if model.allBundlesValid && !model.songs.isEmpty {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Color.inTune)
                            .accessibilityLabel("All bundles pass contract validation")
                    }
                }
                // L-617: the "demo rows below…" line is GONE with the demo
                // rows themselves — every row here is a real import on this
                // iPhone.
            }
            .accessibilityElement(children: .combine)
            .listRowBackground(Color.pnSurfaceElevated)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.octaveWarn)
                Button("Retry") {
                    Task { await model.load() }
                }
                .font(Token.Fonts.caption)
                .fontWeight(.semibold)
            }
            .accessibilityElement(children: .combine)
            .listRowBackground(Color.pnSurfaceElevated)
        }
    }

    private var emptyState: some View {
        Section {
            VStack(spacing: Token.Spacing.s2) {
                Image(systemName: "music.note.list")
                    .font(.largeTitle)
                    .foregroundStyle(Color.pnTextSecondary)
                    .accessibilityHidden(true)
                Text("No songs yet")
                    .font(Token.Fonts.body)
                    .fontWeight(.semibold)
                Text("Tap + to import an MP3, FLAC, WAV or M4A. Everything is processed and stored on this iPhone — nothing leaves it.")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
                    .multilineTextAlignment(.center)
                // L-617: the demo rows are gone, so this screen is what the
                // human sees first — and it must say HOW to get a song onto
                // the phone. The app exposes its Documents folder
                // (`UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace`
                // in project.yml), so a file copied over USB/Finder shows up
                // here too.
                Text("You can also copy a file into this app's folder over USB (Finder → On My iPhone → PitchNotes) and pick it from there.")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Token.Spacing.s3)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Rows

    private func songRowLabel(_ song: LibrarySong) -> String {
        let verdict = song.allReportsValid
            ? "passes contract validation"
            : "fails contract validation"
        var label = "\(song.manifest.title), "
        label += song.manifest.hasInstrumental ? "with instrumental backing, " : "a cappella, "
        label += "\(String(format: "%.1f", song.manifest.duration_s)) seconds, "
        if song.isImported {
            label += "\(ByteCountFormatter.string(fromByteCount: song.bytesOnDisk, countStyle: .file)) on disk, "
        }
        return label + verdict
    }

    private struct SongRow: View {
        let song: LibrarySong

        var body: some View {
            VStack(alignment: .leading, spacing: Token.Spacing.s2) {
                HStack {
                    Text(song.manifest.title)
                        .font(Token.Fonts.body)
                        .fontWeight(.semibold)
                    Spacer()
                    validationBadge
                }
                captionLine
                partChips
            }
            .padding(.vertical, Token.Spacing.s1)
        }

        private var validationBadge: some View {
            let valid = song.allReportsValid
            return Image(systemName: valid ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(valid ? Color.inTune : Color.octaveWarn)
                .accessibilityLabel(valid ? "Contract valid" : "Contract violations")
        }

        @ViewBuilder
        private var captionLine: some View {
            if let record = song.record {
                // Real import: provenance = the imported file + when + size.
                Text("\(record.sourceFileName.isEmpty ? "imported" : record.sourceFileName) · \(record.addedAt, format: .dateTime.day().month().year()) · \(ByteCountFormatter.string(fromByteCount: song.bytesOnDisk, countStyle: .file))")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            } else {
                // L-617: no demo rows any more, so a row without a record can
                // only be a bundle that failed to load — say what it is.
                Text("Could not be read · \(song.manifest.duration_s, specifier: "%.1f")s")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
        }

        private var partChips: some View {
            HStack(spacing: Token.Spacing.s1) {
                aCappellaChip
                // The confidence chip means something only when the bundle
                // carries note tracks. C-2.1 sets meanNoteConfidence to 0.0
                // when there are none (every M2 two-stem bundle), and an
                // amber "conf 0%" on a healthy import would be a false
                // warning (D-12 honesty) — so it is omitted, not shown.
                if song.hasNoteTracks {
                    confidenceChip
                }
                ForEach(song.manifest.parts, id: \.part) { part in
                    Text(part.part.displayName) // C-1 Part (EngineCore) + PitchLogic display names
                        .font(Token.Fonts.caption)
                        .padding(.horizontal, Token.Spacing.s2)
                        .padding(.vertical, 2)
                        .background(Color.pnTrack, in: Capsule())
                }
                if !song.unisonPairs.isEmpty {
                    Text("unison ×\(song.unisonPairs.count)")
                        .font(Token.Fonts.caption)
                        .fontWeight(.semibold)
                        .padding(.horizontal, Token.Spacing.s2)
                        .padding(.vertical, 2)
                        .background(Color.flat.opacity(0.18), in: Capsule())
                        .accessibilityLabel("\(song.unisonPairs.count) unison passages")
                }
            }
        }

        /// D-9: `hasInstrumental == false` → a cappella (no backing track to
        /// mute); `true` → there is an INSTRUMENTAL stem (honest chip).
        private var aCappellaChip: some View {
            let aCappella = !song.manifest.hasInstrumental
            return Text(aCappella ? "a cappella" : "backed")
                .font(Token.Fonts.caption)
                .fontWeight(.semibold)
                .padding(.horizontal, Token.Spacing.s2)
                .padding(.vertical, 2)
                .background((aCappella ? Color.inTune : Color.pnTrack).opacity(0.25), in: Capsule())
                .accessibilityLabel(aCappella ? "A cappella recording" : "Has instrumental backing track")
        }

        /// Mean note confidence from the manifest (C-2.1) — amber under 60%
        /// (bleed-honesty: low-confidence separation, D-12).
        private var confidenceChip: some View {
            let confidence = song.manifest.confidenceSummary.meanNoteConfidence
            let low = confidence < 0.6
            return Text(String(format: "conf %.0f%%", confidence * 100))
                .font(Token.Fonts.caption)
                .fontWeight(low ? .semibold : .regular)
                .padding(.horizontal, Token.Spacing.s2)
                .padding(.vertical, 2)
                .background((low ? Color.octaveWarn : Color.pnTrack).opacity(0.25), in: Capsule())
                .accessibilityLabel("Mean note confidence \(Int(confidence * 100)) percent\(low ? ", low" : "")")
        }
    }
}
