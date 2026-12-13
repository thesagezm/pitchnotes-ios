import SwiftUI
import PitchLogic
import os
import UniformTypeIdentifiers

// J-204 Settings v1 screens: Storage (per-song + total + cleanup), Licenses
// (LicensesCatalog — every shipped dep, honest tiers), Models (honest
// status list). Store I/O off main; D-12 honesty in every status row.

// MARK: - Storage (M2 bundle management)

@MainActor
final class StorageModel: ObservableObject {
    @Published private(set) var rows: [StorageRow] = []
    @Published private(set) var totalBytes: Int64 = 0
    @Published private(set) var strayStagingCount: Int = 0
    @Published private(set) var isLoading = true
    /// L-618: the ONE progress state — nil when nothing is running. The
    /// delete-all and the clean-up are long operations (each one walks the
    /// disk), so they run ON this state and the screen renders
    /// `LongOperationProgressView` over it.
    @Published private(set) var operation: LongOperationProgress?
    @Published var statusMessage: String?

    struct StorageRow: Identifiable {
        let id: String
        let title: String
        let bytes: Int64
        let isImported: Bool
    }

    private var store: BundleStore?

    /// True while an operation runs — the screen disables the buttons.
    var isBusy: Bool { operation?.isRunning == true }

    func load() {
        isLoading = rows.isEmpty
        // A load that runs WHILE another operation owns the indicator does
        // not steal it (the delete's bar stays the one on screen) — and it
        // never clears an indicator it did not start.
        let ownsIndicator = !isBusy
        if ownsIndicator {
            var progress = LongOperationProgress()
            progress.begin(title: LongOperationCopy.loadingStorage)
            operation = progress
        }
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (BundleStore?, [StorageRow], Int64, Int) in
                guard let store = try? BundleStore.makeDefault() else { return (nil, [], 0, 0) }
                let records = store.scan()
                let songRows = records.map {
                    StorageRow(id: $0.id, title: $0.title,
                               bytes: store.bytesOnDisk(forID: $0.id), isImported: true)
                }
                return (store, songRows, store.totalBytesOnDisk(), store.strayStagingDirectoryCount())
            }.value
            store = result.0
            rows = result.1
            totalBytes = result.2
            strayStagingCount = result.3
            isLoading = false
            if ownsIndicator { operation = nil }
        }
    }

    /// Deletes every imported bundle (the imported songs only — the engine's
    /// own files are untouched).
    ///
    /// L-618: this is a LONG operation (it walks every bundle on disk), so it
    /// shows a DETERMINATE progress bar ("Deleted 3 of 12 songs…") and the
    /// buttons stay disabled while it runs.
    func deleteAll() {
        guard let store else { return }
        guard !isBusy else { return }
        var progress = LongOperationProgress()
        progress.begin(title: LongOperationCopy.deletingAllSongs, determinate: true)
        operation = progress

        Task {
            let outcome = await Task.detached(priority: .userInitiated) { () -> (String?, Int) in
                do {
                    let records = store.scan()
                    let total = records.count
                    for (index, record) in records.enumerated() {
                        try store.delete(id: record.id)
                        let done = index + 1
                        await MainActor.run {
                            self.reportDeleteProgress(done: done, total: total)
                        }
                    }
                    return (nil, total)
                } catch {
                    return ("Delete-all stopped at an error: \(error)", 0)
                }
            }.value
            statusMessage = outcome.0 ?? deletedAllMessage(outcome.1)
            operation = nil
            load()
        }
    }

    /// The delete-all's per-bundle progress (the main actor owns the state).
    private func reportDeleteProgress(done: Int, total: Int) {
        guard var progress = operation else { return }
        guard progress.isRunning else { return }
        let fraction = total > 0 ? Double(done) / Double(total) : 1
        progress.advance(to: fraction,
                         detail: LongOperationCopy.deletedSongs(done, of: total))
        operation = progress
    }

    /// The outcome line — the honest count (0 songs is not "all deleted").
    private func deletedAllMessage(_ total: Int) -> String {
        total == 0
            ? "There were no imported songs to delete."
            : "All \(total) imported song\(total == 1 ? "" : "s") deleted."
    }

    /// Removes the staging directories of interrupted imports.
    ///
    /// L-618: a long operation too (it walks the staging root) — it shows an
    /// INDETERMINATE indicator, because the count of directories it will
    /// find is only known once the walk is over.
    func clearStrayStaging() {
        guard let store else { return }
        guard !isBusy else { return }
        var progress = LongOperationProgress()
        progress.begin(title: LongOperationCopy.cleaningUpInterrupts)
        operation = progress

        Task {
            let removed = await Task.detached(priority: .userInitiated) {
                store.clearStrayStagingDirectories()
            }.value
            statusMessage = removed == 0
                ? "No interrupted imports to clean up."
                : "Removed \(removed) interrupted import\(removed == 1 ? "" : "s")."
            operation = nil
            load()
        }
    }
}

struct StorageScreen: View {
    @StateObject private var model = StorageModel()
    @State private var confirmDeleteAll = false

    var body: some View {
        List {
            Section {
                HStack {
                    Image(systemName: "internaldrive").accessibilityHidden(true)
                    Text("\(ByteCountFormatter.string(fromByteCount: model.totalBytes, countStyle: .file)) used by PitchNotes")
                        .fontWeight(.semibold)
                }
                .accessibilityElement(children: .combine)

                Button {
                    model.clearStrayStaging()
                } label: {
                    Label("Clean up interrupted imports", systemImage: "arrow.triangle.2.circlepath.trash")
                }
                .disabled(model.strayStagingCount == 0 || model.isBusy)
                .accessibilityHint(model.strayStagingCount == 0
                    ? "Nothing to clean up"
                    : "\(model.strayStagingCount) interrupted import(s) on disk")

                Button(role: .destructive) {
                    confirmDeleteAll = true
                } label: {
                    Label("Delete all imported songs", systemImage: "trash")
                }
                .disabled(model.rows.isEmpty || model.isBusy)
            } footer: {
                Text("Bundles are deletable cache — your original files in Files/ Music are never touched. Re-importing costs minutes, so nothing is evicted automatically (LRU policy copy: derived caches only).")
            }

            // L-618: EVERY long operation on this screen shows its progress
            // (the load, the delete-all, the clean-up) and the buttons above
            // stay disabled while one runs.
            if let operation = model.operation {
                Section {
                    LongOperationProgressView(progress: operation)
                }
            }

            if let message = model.statusMessage {
                Section {
                    Text(message).font(Token.Fonts.caption)
                }
            }

            Section("Songs") {
                if model.rows.isEmpty {
                    Text("No imported songs yet.").font(Token.Fonts.caption)
                        .foregroundStyle(Color.pnTextSecondary)
                }
                ForEach(model.rows) { row in
                    HStack {
                        Text(row.title)
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: row.bytes, countStyle: .file))
                            .font(Token.Fonts.numeric)
                            .foregroundStyle(Color.pnTextSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(row.title), \(ByteCountFormatter.string(fromByteCount: row.bytes, countStyle: .file))")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle("Storage")
        .onAppear { model.load() }
        .confirmationDialog("Delete all imported songs?", isPresented: $confirmDeleteAll,
                            titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { model.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every imported song and its stems are removed from this iPhone. Original files are not touched.")
        }
    }
}

// MARK: - Licenses (J-204 AC: every shipped dep + its license)

struct LicensesView: View {
    var body: some View {
        List {
            Section {
                Text("Everything PitchNotes ships is permissively licensed; weights' provenance is stated honestly (Tier B is NOT certified clean; Tier C weights are study-only for commercial distribution — the basic-pitch ICASSP-2022 weights are trained on NC datasets and no sign-off can promote them, D-46). Study-only repos are never linked or copied.")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
            shippedSection
            notShippedSection
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle("Licenses")
    }

    private var shippedSection: some View {
        Section("Shipped (or shipping at the M2 gate)") {
            ForEach(LicensesCatalog.shipped) { entry in
                licenseRow(entry)
            }
        }
    }

    private var notShippedSection: some View {
        Section("Not shipped for commercial distribution (study-only / pending sign-off / Tier C weights)") {
            ForEach(LicensesCatalog.entries.filter { !$0.ships }) { entry in
                licenseRow(entry)
            }
        }
    }

    private func licenseRow(_ entry: LicenseEntry) -> some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s1) {
            HStack {
                Text(entry.name).font(Token.Fonts.body).fontWeight(.semibold)
                Spacer()
                Text(entry.tier == .tierB ? "TIER B" : entry.tier.rawValue.uppercased())
                    .font(Token.Fonts.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(entry.tier == .tierB ? Color.octaveWarn : Color.pnTextSecondary)
            }
            Text(entry.role).font(Token.Fonts.caption)
            Text("\(entry.license) · ships: \(entry.shipsIn)")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(Token.Fonts.caption)
                    .foregroundStyle(entry.tier == .tierB ? Color.octaveWarn : Color.pnTextSecondary)
            }
        }
        .padding(.vertical, Token.Spacing.s1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.name), \(entry.license), ships \(entry.shipsIn)")
    }
}

// MARK: - Models (honest status list + one-time downloads, J-207)

/// The Models screen's state: the shipped-model list (honest descriptions)
/// plus the ONE-TIME DOWNLOADS the manifest drives (J-207, D-34 GAP 2).
///
/// D-12 honesty rules for this screen:
///   · a model that is not downloaded says so — no "ready" that means nothing;
///   · a download that cannot be verified NEVER turns into a cached file;
///   · when the manifest is not bundled in this build the screen says exactly
///     that (it never pretends a download is possible).
@MainActor
final class ModelsScreenModel: ObservableObject {

    struct DownloadRow: Identifiable {
        let id: String
        let name: String
        let sizeText: String
        let licenseText: String?
        var statusText: String
        var isCached: Bool
        /// L-629: the weights ride inside this build (`<App>/bundled/`), so
        /// there is nothing to download — and the row says "Bundled", never
        /// "Downloaded".
        var isBundled: Bool
        var isBusy: Bool
        /// L-618: the fraction of a DOWNLOAD. **nil = indeterminate** — the
        /// "use the file from Files" path cannot say how far along it is
        /// (it reads and checksums the file), so it shows a spinner, never a
        /// bar frozen at 0%.
        var progress: Double?
        /// L-628: the file the manifest lists for this model ("nmp.onnx") — a
        /// HINT for the picker, never a gate (the checksum decides).
        let expectedFile: String?
        /// D-72: WHERE this model is fetched from — the manifest entry's own
        /// `url` (the project Hugging Face repo's resolve link). The row
        /// shows it as a tappable link next to the Download button, so the
        /// human can see the source of a model instead of trusting a bare
        /// button. It is the same URL the app downloads from; the checksum
        /// still decides whether the bytes are this model.
        let sourceURL: URL
        /// The source shown to the human (the host + path, not a bare
        /// "https://…" — the URL is long and the row is narrow).
        var sourceText: String
    }

    @Published private(set) var downloadRows: [DownloadRow] = []
    @Published private(set) var manifestBundled = false
    /// D-72: true when this build carries at least one of the manifest's
    /// weights. The DEFAULT build carries none (the human's ruling — the
    /// IPA should not be made bigger than it needs to be), so the screen
    /// describes the one-time download and shows each row's SOURCE LINK.
    @Published private(set) var weightsBundled = false
    @Published private(set) var manifestNote: String = ""
    @Published var statusMessage: String?

    private let service = ModelDownloadService()
    private var entries: [ModelManifestEntry] = []

    /// L-628: the document picker is up (the binding `.fileImporter` drives).
    @Published var isFilePickerPresented = false

    /// The model the picker is choosing a file for. The row's button records
    /// it BEFORE the picker presents: a modifier sits on a view, not on a row,
    /// so the screen carries ONE picker and the target tells the rows apart.
    private var pickerTarget: String?

    func load() {
        let entries = ModelCache.manifestEntries()
        self.entries = entries
        manifestBundled = !entries.isEmpty
        let location = ModelCache.bundledManifestLocation()
        // D-72: the DEFAULT build carries no weights — the screen describes
        // the one-time download and shows each row's source link. A build
        // that deliberately ships a weight says THAT instead.
        let anyBundled = entries.contains { ModelCache.bundledURL(for: $0) != nil }
        weightsBundled = anyBundled
        manifestNote = entries.isEmpty
            ? "This build has no bundled model manifest, so no model can be downloaded or used from a file — there is no checksum to verify one against."
            : (location.map { "Manifest: \($0). " } ?? "")
                + (anyBundled
                   ? ModelFileLocatorCopy.bundledNote
                   : ModelFileLocatorCopy.downloadNote)
        downloadRows = entries.map { entry in
            let bundled = ModelCache.bundledURL(for: entry) != nil
            let cached = FileManager.default.fileExists(atPath: ModelCache.cachedURL(for: entry).path)
            return DownloadRow(
                id: entry.name,
                name: entry.name,
                sizeText: ModelCacheNaming.sizeDescription(bytes: entry.sizeBytes),
                licenseText: entry.license,
                statusText: bundled
                    ? ModelFileLocatorCopy.bundledStatus
                    : (cached ? "Downloaded and verified — cached on this device."
                              : ModelFileLocatorCopy.missingStatus),
                isCached: cached,
                isBundled: bundled,
                isBusy: false,
                progress: 0,
                expectedFile: ModelFileAdoptionCopy.expectedFile(for: entry),
                sourceURL: entry.url,
                sourceText: ModelFileLocatorCopy.sourceText(for: entry.url))
        }
    }

    /// Download one model (one-time; the app needs a connection only here).
    func download(_ name: String) {
        guard let entry = entries.first(where: { $0.name == name }) else { return }
        setBusy(name, busy: true, progress: 0)
        statusMessage = nil
        Task {
            let outcome = await service.download(entry: entry) { [weak self] fraction in
                self?.setProgress(name, fraction)
            }
            finish(name: name, outcome: outcome)
        }
    }

    /// The row's "Use file from Files" button (L-628): open the REAL document
    /// picker for this model. WHAT the human may pick is not restricted by
    /// name or extension — the manifest's checksum decides whether the file
    /// IS this model.
    func chooseFile(for name: String) {
        guard let entry = ModelManifest.entry(named: name, in: entries) else { return }
        pickerTarget = entry.name
        isFilePickerPresented = true
    }

    /// The picker's result. A dismissed picker says nothing; a file the human
    /// chose is verified exactly the way a download is.
    func handleFilePickerResult(_ result: Result<[URL], Error>) {
        // The target is consumed ONCE — a late second callback must not adopt
        // the same pick twice.
        guard let name = pickerTarget else { return }
        pickerTarget = nil
        switch ModelFileAdoption.pick(from: result) {
        case .dismissed:
            break
        case .failed(let reason):
            statusMessage = ModelFileAdoptionCopy.couldNotOpenMessage(reason)
        case .file(let url):
            adopt(name: name, fileAt: url)
        }
    }

    /// Adopt the chosen file for a model — ONLY after the checksum matches.
    ///
    /// L-618: this path cannot report a fraction (it copies and checksums the
    /// file), so its indicator is INDETERMINATE — a spinner, not a bar
    /// frozen at 0%.
    private func adopt(name: String, fileAt url: URL) {
        guard let entry = ModelManifest.entry(named: name, in: entries) else { return }
        setBusy(name, busy: true, progress: nil)
        setStatusText(name, LongOperationCopy.readingModelFile)
        statusMessage = nil
        Task {
            let outcome = await service.adopt(fileAt: url, entry: entry)
            finishAdoption(entry: entry, picked: url, outcome: outcome)
        }
    }

    private func setBusy(_ name: String, busy: Bool, progress: Double?) {
        guard let index = downloadRows.firstIndex(where: { $0.id == name }) else { return }
        downloadRows[index].isBusy = busy
        downloadRows[index].progress = progress
    }

    /// The row's status line (what the row says while it works).
    private func setStatusText(_ name: String, _ text: String) {
        guard let index = downloadRows.firstIndex(where: { $0.id == name }) else { return }
        downloadRows[index].statusText = text
    }

    private func setProgress(_ name: String, _ fraction: Double) {
        guard let index = downloadRows.firstIndex(where: { $0.id == name }) else { return }
        downloadRows[index].progress = fraction
        downloadRows[index].statusText = "Downloading… \(Int(fraction * 100))%"
    }

    private func finish(name: String, outcome: ModelDownloadService.Outcome) {
        setBusy(name, busy: false, progress: nil)
        guard let index = downloadRows.firstIndex(where: { $0.id == name }) else { return }
        switch outcome {
        case .alreadyCached:
            downloadRows[index].isCached = true
            downloadRows[index].statusText = "Downloaded and verified — cached on this device."
            statusMessage = "\(name) is already on this device."
        case .downloaded:
            downloadRows[index].isCached = true
            downloadRows[index].statusText = "Downloaded and verified — cached on this device."
            statusMessage = "\(name) downloaded and verified. Airplane mode works from here on."
        case .verificationFailed(let expected, let actual):
            downloadRows[index].statusText = "Verification failed — the file did not match the manifest checksum and was NOT cached."
            statusMessage = "Checksum mismatch for \(name) (expected \(expected), got \(actual)). Nothing was cached — please try again."
        case .failed(let message):
            downloadRows[index].statusText = "Download failed."
            statusMessage = message
        }
    }

    /// The end of the FILE route (L-628). It says what happened to the file
    /// the human picked — never "downloaded" (nothing was), and never that
    /// the model is clean: the license line on the row stays the manifest's
    /// (D-46 — importing a file does not change a weight set's tier).
    private func finishAdoption(
        entry: ModelManifestEntry, picked: URL, outcome: ModelDownloadService.Outcome
    ) {
        let name = entry.name
        setBusy(name, busy: false, progress: nil)
        guard let index = downloadRows.firstIndex(where: { $0.id == name }) else { return }
        switch outcome {
        case .alreadyCached, .downloaded:
            downloadRows[index].isCached = true
            downloadRows[index].statusText = ModelFileAdoptionCopy.cachedStatus
            statusMessage = ModelFileAdoptionCopy.cachedMessage(name: name)
        case .verificationFailed(let expected, let actual):
            // When the file is ANOTHER manifest model, say which row it
            // belongs to (basic-pitch is the file "nmp.onnx" — the names do
            // not match by eye).
            let actuallyIs = ModelFileAdoption.identify(computedSHA256: actual, in: entries)?.name
            downloadRows[index].statusText = ModelFileAdoptionCopy.refusedStatus
            statusMessage = ModelFileAdoptionCopy.refusedMessage(
                fileName: picked.lastPathComponent, name: name,
                expected: expected, actual: actual,
                expectedFile: ModelFileAdoptionCopy.expectedFile(for: entry),
                actuallyIs: actuallyIs)
        case .failed(let message):
            downloadRows[index].statusText = ModelFileAdoptionCopy.failedStatus
            statusMessage = message
        }
    }
}

struct ModelsScreen: View {
    @StateObject private var downloads = ModelsScreenModel()

    // D-72: nothing model-shaped is SHIPPED in the IPA any more — the
    // weights are downloaded once, from the Models section below, and the
    // rows below that section are the ones that can be fetched. The static
    // list says what each engine IS; the download rows say where its weights
    // come from. (The vendored C code — the MPM/YIN ribbon — is still IN the
    // binary; it has no weights to download.)
    private let models: [(name: String, size: String, status: String, note: String)] = [
        ("SwiftF0", "~60 KB", "Download below (M1)", "Grading-grade pitch stream."),
        ("MPM/YIN ribbon (vendored C)", "code only", "In the app (M1)", "Live tuner, zero lookahead."),
        ("Silero VAD", "~2 MB", "Download below (M1)", "Live voice-activity gating."),
        ("htdemucs fp16 ggml", "84 MB (83,994,361 B)", "Download below (M2 — manifest live, P-201 REVIEW)",
         "Two-stem separation (D-32.6 Retrobear fallback path, SHA256 trust anchor 72b17c42…df0064, re-verified byte-identical on upload). Tier B: \(LicensesCatalog.tierBProvenanceLine)"),
        ("basic-pitch", "230 KB (230,444 B)", "Download below (M3)", "Multi-f0 note transcription."),
        ("RMVPE (optional)", "~180 MB", "Optional download (labeled)", "User-selected heavy alternative."),
    ]

    var body: some View {
        List {
            Section {
                // D-72: the sentence follows what THIS build actually
                // carries. The default build carries NO weights — the human's
                // ruling: they are downloaded from the Models section, not
                // preinstalled, because a preinstalled set makes the IPA
                // bigger than it needs to be.
                Text(downloads.weightsBundled
                     ? "This build carries some of its model weights — each is verified against the manifest's SHA256 when the app is built, and none of them is in git. The rest are downloaded once from the project model repo. Airplane mode works end to end (AGENTS hard constraint 1)."
                     : "The weights are NOT installed with the app: each one is downloaded once from the project Hugging Face repo (each row links its source), verified (SHA256), cached, and NEVER needed again — airplane mode works end to end (AGENTS hard constraint 1). Model files never enter git, so the IPA stays small.")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
            Section("Manifest") {
                ForEach(models, id: \.name) { model in
                    VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                        HStack {
                            Text(model.name).font(Token.Fonts.body).fontWeight(.semibold)
                            Spacer()
                            Text(model.size).font(Token.Fonts.numeric)
                                .foregroundStyle(Color.pnTextSecondary)
                        }
                        Text(model.status).font(Token.Fonts.caption)
                        if !model.note.isEmpty {
                            Text(model.note).font(Token.Fonts.caption)
                                .foregroundStyle(Color.pnTextSecondary)
                        }
                    }
                    .padding(.vertical, Token.Spacing.s1)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(model.name), \(model.size), \(model.status)")
                }
            }
            Section("One-time downloads") {
                Text(downloads.manifestNote)
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
                ForEach(downloads.downloadRows) { row in
                    VStack(alignment: .leading, spacing: Token.Spacing.s1) {
                        HStack {
                            Text(row.name).font(Token.Fonts.body).fontWeight(.semibold)
                            Spacer()
                            Text(row.sizeText).font(Token.Fonts.numeric)
                                .foregroundStyle(Color.pnTextSecondary)
                        }
                        Text(row.statusText).font(Token.Fonts.caption)
                        // D-72: WHERE this model comes from — the source link
                        // the human asked for. It is the SAME url the app
                        // downloads from (the manifest entry's own), so the
                        // human can check where the bytes come from instead
                        // of trusting a bare button.
                        Link(destination: row.sourceURL) {
                            Label(row.sourceText, systemImage: "link")
                                .font(Token.Fonts.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .accessibilityLabel("Source for \(row.name): \(row.sourceText)")
                        // L-628: which file to look for in the picker (a hint
                        // — the checksum is what decides).
                        if !row.isCached, !row.isBundled, let expectedFile = row.expectedFile {
                            Text("Manifest file: \(expectedFile)")
                                .font(Token.Fonts.caption)
                                .foregroundStyle(Color.pnTextSecondary)
                        }
                        if let license = row.licenseText {
                            Text(license).font(Token.Fonts.caption)
                                .foregroundStyle(Color.pnTextSecondary)
                        }
                        if row.isBusy {
                            // L-618: a DOWNLOAD reports its fraction (a
                            // determinate bar); the "file from Files" path
                            // cannot, so it gets the honest SPINNER.
                            if let fraction = row.progress {
                                ProgressView(value: fraction)
                                    .progressViewStyle(.linear)
                                    .accessibilityLabel("Downloading \(row.name)")
                                    .accessibilityValue("\(Int(fraction * 100)) percent")
                            } else {
                                ProgressView()
                                    .accessibilityLabel("Working on \(row.name)")
                                    .accessibilityValue("in progress")
                            }
                        }
                        // L-629: a bundled weight is already on the device —
                        // no buttons (and its status says "Bundled", never
                        // "Downloaded").
                        if !row.isCached, !row.isBundled {
                            HStack(spacing: Token.Spacing.s3) {
                                Button("Download") { downloads.download(row.id) }
                                    .buttonStyle(.bordered)
                                    .disabled(row.isBusy)
                                    .accessibilityHint("Downloads once from the project model repo — the source link above shows exactly where from — then verifies the checksum.")
                                Button("Use file from Files") { downloads.chooseFile(for: row.id) }
                                    .buttonStyle(.borderless)
                                    .disabled(row.isBusy)
                                    .accessibilityHint("Opens the Files picker. Choose the file the manifest lists for this model; its checksum is verified before anything is cached.")
                            }
                        }
                    }
                    .padding(.vertical, Token.Spacing.s1)
                    .accessibilityElement(children: .contain)
                }
                if let message = downloads.statusMessage {
                    Text(message)
                        .font(Token.Fonts.caption)
                        .foregroundStyle(Color.pnTextSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle("Models")
        .onAppear { downloads.load() }
        // L-628: ONE picker for every row (a modifier sits on a view, not on a
        // row). Model files are .onnx / .bin / extension-less weights, so the
        // picker offers every file and the manifest's SHA256 is the gate —
        // never the file's name or extension.
        .fileImporter(
            isPresented: $downloads.isFilePickerPresented,
            allowedContentTypes: [UTType.data],
            allowsMultipleSelection: false
        ) { downloads.handleFilePickerResult($0) }
    }
}

// MARK: - Grading settings (J-405, UX §6.4 / C-19)

/// The grading settings' runtime model: reads once, autosaves on change.
/// THE HONESTY: the store saves as ONE payload; a weights set that does not
/// sum to 1.0 ± 0.001 is REFUSED at save (C-19 — never normalized) and the
/// screen says so; every persisted config is gradable.
@MainActor
final class GradingSettingsModel: ObservableObject {
    @Published var settings: GradingSettings = .default
    @Published var saveError: String?
    private var loaded = false

    /// The live weights sum (the screen shows it next to the sliders).
    var weightSum: Double { settings.weights.sum }
    var weightsAreValid: Bool {
        abs(weightSum - 1.0) <= GradingConfig.weightSumTolerance
    }

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        settings = GradingSettingsStore.load()
    }

    /// Autosave — called from the views' onChange. A refused save surfaces
    /// the honest reason; nothing is silently rewritten.
    func save() {
        do {
            try GradingSettingsStore.save(settings)
            saveError = nil
        } catch {
            saveError = "The weights are \(String(format: "%.3f", weightSum)) — they must sum to 1.0. Nothing was saved: the scoring refuses a config it cannot grade honestly (C-19)."
        }
    }

    func resetDefaults() {
        GradingSettingsStore.clear()
        settings = .default
        saveError = nil
    }
}

/// Settings → Grading — the scoring tunables (C-19). Every control is
/// bounded BY the contract ranges (the UI cannot produce a value the grader
/// would clamp — a hand-edited plist still meets the clamp-and-report rail
/// at the grading path).
struct GradingSettingsScreen: View {
    @StateObject private var model = GradingSettingsModel()

    var body: some View {
        Form {
            toleranceSection
            scoringFeelSection
            weightsSection
            honestyFooter
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle("Grading")
        .onAppear { model.loadIfNeeded() }
        .onDisappear { model.save() }
    }

    private var toleranceSection: some View {
        Section("Tolerance & octaves") {
            Picker("Tolerance", selection: Binding(
                get: { model.settings.toleranceCents },
                set: { model.settings.toleranceCents = $0; model.save() })) {
                Text("±50").tag(50)
                Text("±25").tag(25)
                Text("±10").tag(10)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Grading tolerance in cents")
            .accessibilityHint("How far from the reference pitch still counts as in tune.")

            Toggle("Forgive octave errors", isOn: Binding(
                get: { model.settings.octaveEquivalence },
                set: { model.settings.octaveEquivalence = $0; model.save() }))
                .accessibilityHint("An exact octave from the reference still counts as the note.")
        }
    }

    private var scoringFeelSection: some View {
        Section("Scoring feel") {
            boundedSlider(title: "Vibrato tolerance",
                          hint: "The accepted swing around a note's mean pitch (vibrato is not error).",
                          value: Binding(get: { Double(model.settings.vibratoExtentCents) },
                                         set: { model.settings.vibratoExtentCents = Int($0.rounded()); model.save() }),
                          range: doubleRange(GradingConfig.vibratoExtentCentsRange),
                          unit: "¢")
            boundedSlider(title: "Onset grace",
                          hint: "The glide into a note's start is not scored.",
                          value: Binding(get: { Double(model.settings.onsetGrace_ms) },
                                         set: { model.settings.onsetGrace_ms = Int($0.rounded()); model.save() }),
                          range: doubleRange(GradingConfig.onsetGrace_msRange),
                          unit: " ms")
            boundedSlider(title: "Breath gate",
                          hint: "Quieter than this is silence, not a sung pitch.",
                          value: Binding(get: { model.settings.breathGate_db },
                                         set: { model.settings.breathGate_db = $0; model.save() }),
                          range: GradingConfig.breathGate_dbRange,
                          unit: " dB")
            boundedSlider(title: "Golden note bonus",
                          hint: "The multiplier on UltraStar-marked (*) notes.",
                          value: Binding(get: { model.settings.goldenNoteBonus },
                                         set: { model.settings.goldenNoteBonus = $0; model.save() }),
                          range: GradingConfig.goldenNoteBonusRange,
                          unit: "×")
        }
    }

    private var weightsSection: some View {
        Section {
            boundedSlider(title: "Pitch weight",
                          hint: "How much being in tune matters.",
                          value: Binding(get: { model.settings.weights.pitch },
                                         set: { model.settings.weights.pitch = $0; model.save() }),
                          range: 0...1, unit: "")
            boundedSlider(title: "Timing weight",
                          hint: "How much starting the note on time matters.",
                          value: Binding(get: { model.settings.weights.timing },
                                         set: { model.settings.weights.timing = $0; model.save() }),
                          range: 0...1, unit: "")
            boundedSlider(title: "Sustain weight",
                          hint: "How much holding the note in tune matters.",
                          value: Binding(get: { model.settings.weights.sustain },
                                         set: { model.settings.weights.sustain = $0; model.save() }),
                          range: 0...1, unit: "")
            HStack {
                Text("Weights sum")
                Spacer()
                Text(String(format: "%.3f", model.weightSum))
                    .font(Token.Fonts.numeric)
                    .foregroundStyle(model.weightsAreValid ? Color.pnTextSecondary : Color.octaveWarn)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Weights sum \(String(format: "%.3f", model.weightSum))")
            if !model.weightsAreValid {
                Text("The weights must sum to 1.0. Until they do, nothing is saved and the scoring refuses the config — it is never silently renormalized (C-19).")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.octaveWarn)
            }
            if let error = model.saveError {
                Text(error).font(Token.Fonts.caption).foregroundStyle(Color.octaveWarn)
            }
            Button("Reset grading to defaults") { model.resetDefaults() }
                .accessibilityHint("Restores the contract defaults for every grading setting.")
        } header: {
            Text("Grade weights")
        } footer: {
            Text("The three shares must total 1.0.")
        }
    }

    private var honestyFooter: some View {
        Section {
            Text("Your grading settings travel with every session result — a grade is always honest about the terms it was graded on. Nothing here can widen the tolerance past ±50 or hide an unassessable note (C-19).")
                .font(Token.Fonts.caption)
                .foregroundStyle(Color.pnTextSecondary)
        }
    }

    /// One bounded slider with its live value (the C-19 bounds are the
    /// range — the UI cannot leave the contract surface).
    private func boundedSlider(title: String, hint: String,
                               value: Binding<Double>, range: ClosedRange<Double>,
                               unit: String) -> some View {
        VStack(alignment: .leading, spacing: Token.Spacing.s1) {
            HStack {
                Text(title).font(Token.Fonts.body)
                Spacer()
                Text("\(formatted(value.wrappedValue, for: range))\(unit)")
                    .font(Token.Fonts.numeric)
                    .foregroundStyle(Color.pnTextSecondary)
            }
            Slider(value: value, in: range)
                .accessibilityLabel(title)
                .accessibilityValue("\(formatted(value.wrappedValue, for: range))\(unit)")
            Text(hint).font(Token.Fonts.caption).foregroundStyle(Color.pnTextSecondary)
        }
        .padding(.vertical, Token.Spacing.s1)
        .accessibilityElement(children: .combine)
    }


    /// A C-19 integer range as the slider's Double range (there is no
    /// Double(ClosedRange<Int>) initializer — the conversion is explicit).
    private func doubleRange(_ range: ClosedRange<Int>) -> ClosedRange<Double> {
        Double(range.lowerBound)...Double(range.upperBound)
    }

    private func formatted(_ value: Double, for range: ClosedRange<Double>) -> String {
        // Integer ranges show whole values; float ranges one decimal.
        let isInteger = range.lowerBound.rounded() == range.lowerBound
            && range.upperBound.rounded() == range.upperBound
            && range.upperBound - range.lowerBound >= 10
        return isInteger ? "\(Int(value.rounded()))" : String(format: "%.1f", value)
    }
}

/// Settings → Guide level & count-in (J-405 §6.4 tail): the session chrome
/// the scoring does NOT read as difficulty — plus the two C-19 keys that do
/// reach the config (guideLevel, countIn_beats, metronome).
struct GuideAndTimingScreen: View {
    @StateObject private var model = GradingSettingsModel()

    var body: some View {
        Form {
            Section("Session help") {
                Picker("Guide level", selection: Binding(
                    get: { model.settings.guideLevel },
                    set: { model.settings.guideLevel = $0; model.save() })) {
                    ForEach(GradingConfig.GuideLevel.allCases, id: \.self) { level in
                        Text(level.display).tag(level)
                    }
                }
                .accessibilityHint("What the session shows while you sing — the four levels are the contract's vocabulary.")
            }
            Section("Count-in & metronome") {
                Picker("Count-in beats", selection: Binding(
                    get: { model.settings.countIn_beats },
                    set: { model.settings.countIn_beats = $0; model.save() })) {
                    Text("Off").tag(0)
                    Text("2 beats").tag(2)
                    Text("4 beats").tag(4)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Default count-in beats")
                Toggle("Metronome", isOn: Binding(
                    get: { model.settings.metronome },
                    set: { model.settings.metronome = $0; model.save() }))
                    .accessibilityHint("A click during the session. Off by default (C-19).")
            }
            Section("Feedback") {
                Toggle("Haptics", isOn: Binding(
                    get: { model.settings.haptics },
                    set: { model.settings.haptics = $0; model.save() }))
                    .accessibilityHint("A tick when a note's verdict lands. A feedback preference — never a grading input.")
            }
            Section {
                Text("Defaults for new sessions; the launcher can still pick a different tolerance, octave mode or count-in for one session.")
                    .font(Token.Fonts.caption)
                    .foregroundStyle(Color.pnTextSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pnBackground)
        .navigationTitle("Guide & timing")
        .onAppear { model.loadIfNeeded() }
        .onDisappear { model.save() }
    }
}

extension GradingConfig.GuideLevel {
    /// The plain-language label per C-19 string (the raw value is the JSON).
    var display: String {
        switch self {
        case .ribbonPlusNotes: return "Ribbon + notes"
        case .ribbon: return "Ribbon only"
        case .notes: return "Notes only"
        case .none: return "Minimal (grade only)"
        }
    }
}
