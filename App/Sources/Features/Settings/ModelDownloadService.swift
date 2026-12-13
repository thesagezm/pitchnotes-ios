import Foundation
import PitchLogic

// ModelDownloadService (J-207) — the on-device half of the AGENTS §0 rail:
// fetch the model ONCE, verify it, cache it, then work offline forever.
//
// D-72 (superseding D-64 ruling 4 / L-629): the DEFAULT build ships NO
// weights — the human's ruling is that the IPA should not be made bigger
// than it needs to be, so each model is downloaded from the Models section
// (where its source link is shown) and cached after its SHA256 matches the
// manifest. The bundle is still checked, SECOND, so a build that deliberately
// ships a weight set still works.
//
// What it does NOT do (hard rails):
//   · no telemetry, no server, no upload — the fetch is a plain HTTPS GET of
//     the project Hugging Face mirror URL that the MANIFEST names;
//   · no second copy of the manifest — the app reads the bundled
//     `Models/manifest.json` (X-207: Leto's project.yml one-liner) and parses
//     it with the SHARED pure parser (PitchLogic `ModelManifest`), the same
//     shape `SwiftF0ModelStore.locateModel` reads;
//   · no silent pass — a download that cannot be verified is DELETED, never
//     cached, and the failure is stated verbatim in the UI (D-12 honesty).
//
// The cache scheme is the EXISTING one (`<name>-<sha256[:16]>`, the scheme
// `scripts/models/download.py` writes and `SwiftF0ModelStore.modelURL(for:
// sha256:in:)` reproduces), so the engine can locate the file with the same
// helper the CI parity jobs use. The cache ROOT is the app's Application
// Support directory (never Caches — iOS may purge Caches, and the AGENTS §0
// rail says the model must not be needed again).

// MARK: - Cache locations

/// Where the app keeps verified model files.
enum ModelCache {

    static let downloadsFolderName = "Models/downloads"

    /// The cache root: `Application Support/PitchNotes/Models/downloads`.
    static func rootDirectory() -> URL {
        let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return support
            .appendingPathComponent("PitchNotes", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
            .appendingPathComponent("downloads", isDirectory: true)
    }

    /// The cached path of a model, under the EXISTING naming scheme.
    static func cachedURL(for entry: ModelManifestEntry) -> URL {
        ModelCacheNaming.cachedURL(
            name: entry.name, sha256: entry.sha256, in: rootDirectory())
    }

    /// The bundled copy of a model, or nil when this build does not carry it.
    ///
    /// D-72: the DEFAULT build carries none (the human's ruling — the
    /// weights are downloaded from the Models section, not preinstalled, so
    /// the IPA stays small). A build that deliberately ships a weight set
    /// puts it in `<App>/bundled/` under the same canonical name the cache
    /// uses, and it is checked SECOND — after the cache.
    static func bundledURL(for entry: ModelManifestEntry) -> URL? {
        guard let root = Bundle.main.resourceURL else { return nil }
        let url = ModelFileLocator.bundledURL(for: entry, in: root)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The model's VERIFIED file, or nil when it is not on this device.
    ///
    /// CACHE FIRST (D-72): a one-time download, or a file the human chose
    /// (L-628). Then the bundle — a copy that rode inside the app and was
    /// verified against the manifest when it was built, for a build that
    /// ships one. Both are found under the name the manifest implies
    /// (`ModelFileLocator`), so a file from an older manifest is never
    /// picked up.
    static func verifiedModelURL(named name: String) -> URL? {
        guard let entry = manifestEntries().first(where: { $0.name == name }) else { return nil }
        return ModelFileLocator.locate(
            entry, bundleRoot: Bundle.main.resourceURL, cacheDirectory: rootDirectory())?.url
    }

    /// The manifest entries from the BUNDLED manifest (X-207). Returns an
    /// empty array when the manifest is not bundled in this build — the UI
    /// then says so honestly instead of pretending a download is possible.
    ///
    /// The lookup is LAYOUT-AGNOSTIC on purpose (J-207, session 6): XcodeGen
    /// can land `Models/manifest.json` either at the bundle ROOT (a single
    /// file in `sources:`) or under a `Models/` subfolder (a directory in
    /// `sources:`), and both are legitimate ways for Leto to wire X-207. A
    /// false negative here would say "this build has no bundled model
    /// manifest" while the file is sitting in the bundle — so both shapes are
    /// tried, in an explicit order.
    static func manifestEntries() -> [ModelManifestEntry] {
        guard let data = bundledManifestData() else { return [] }
        return (try? ModelManifest.entries(from: data)) ?? []
    }

    /// The bundled manifest's bytes, or nil when this build ships no manifest.
    static func bundledManifestData() -> Data? {
        if let url = Bundle.main.url(forResource: "manifest", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            return data
        }
        guard let root = Bundle.main.resourceURL else { return nil }
        for url in ModelManifestLocator.candidateURLs(in: root) {
            if let data = try? Data(contentsOf: url) { return data }
        }
        return nil
    }

    /// Where the manifest was found, relative to the bundle root ("manifest.json"
    /// / "Models/manifest.json"), or nil when this build ships no manifest.
    /// Surfaced in the Models screen so a demo can show WHICH layout the build
    /// uses instead of guessing.
    static func bundledManifestLocation() -> String? {
        guard let root = Bundle.main.resourceURL else { return nil }
        if Bundle.main.url(forResource: "manifest", withExtension: "json") != nil {
            return "manifest.json"
        }
        guard let url = ModelManifestLocator.locate(in: root) else { return nil }
        return ModelManifestLocator.relativePath(of: url, in: root)
    }
}

// MARK: - Download service

/// Fetches + verifies + caches model files.
struct ModelDownloadService {

    enum Outcome: Equatable {
        /// Already cached and verified earlier.
        case alreadyCached(URL)
        /// Downloaded — or adopted from a file the human chose (L-628) —
        /// verified and cached.
        case downloaded(URL)
        /// The file was downloaded or picked but did NOT match the manifest's
        /// SHA256 — deleted, never cached.
        case verificationFailed(expected: String, actual: String)
        /// The download itself failed (offline, server, disk), or the picked
        /// file could not be copied or read.
        case failed(String)
    }

    /// The shared session (injectable for tests).
    var session: URLSession = .shared

    /// Download one manifest entry, verify it, and cache it.
    ///
    /// - Parameter progress: called with the fraction downloaded (0…1). The
    ///   callback is main-actor isolated, so the UI can touch its state
    ///   directly.
    func download(
        entry: ModelManifestEntry,
        progress: @escaping @MainActor (Double) -> Void = { _ in }
    ) async -> Outcome {
        let destination = ModelCache.cachedURL(for: entry)
        if FileManager.default.fileExists(atPath: destination.path) {
            return .alreadyCached(destination)
        }
        do {
            let temporary = try await fetch(entry: entry, progress: progress)
            defer { try? FileManager.default.removeItem(at: temporary) }

            let digest = try SHA256.hexDigest(ofFileAt: temporary)
            guard SHA256.matches(computed: digest, expected: entry.sha256) else {
                // D-12: a file that does not match the trust anchor is NOT
                // cached. The temporary copy is removed by the defer above.
                return .verificationFailed(expected: entry.sha256.lowercased(), actual: digest)
            }
            try FileManager.default.createDirectory(
                at: ModelCache.rootDirectory(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: temporary, to: destination)
            return .downloaded(destination)
        } catch is CancellationError {
            return .failed("The download was cancelled.")
        } catch {
            return .failed(Self.describe(error))
        }
    }

    /// Adopt a file the HUMAN CHOSE in the document picker (L-628 — the
    /// human's checklist item 7.2, D-64 ruling 5).
    ///
    /// The picked file is COPIED, never moved: it is the human's file — it
    /// may sit in iCloud Drive. The COPY is hashed (not the original: the
    /// bytes that get cached are the bytes that were verified), and only a
    /// copy that matches the manifest's SHA256 is moved into the cache under
    /// the canonical name. A file that does not match is REFUSED and stated;
    /// the temporary copy is deleted and nothing is cached.
    ///
    /// The security scope is held for the whole operation — for an iCloud file
    /// `startAccessingSecurityScopedResource` is also what downloads it.
    func adopt(fileAt url: URL, entry: ModelManifestEntry) async -> Outcome {
        if FileManager.default.fileExists(atPath: ModelCache.cachedURL(for: entry).path) {
            return .alreadyCached(ModelCache.cachedURL(for: entry))
        }
        // Copying and checksumming are blocking file I/O on up to 84 MB, so
        // they run off the main actor: a detached task always does, whatever
        // the caller's isolation.
        return await Task.detached(priority: .userInitiated) {
            Self.adoptBlocking(fileAt: url, entry: entry)
        }.value
    }

    /// The blocking half of `adopt(fileAt:entry:)`: copy → hash the copy →
    /// move the VERIFIED copy into the cache. The decision itself is the pure
    /// `ModelFileAdoption.decide` — the same comparison the download makes.
    private static func adoptBlocking(fileAt url: URL, entry: ModelManifestEntry) -> Outcome {
        let files = FileManager.default
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let temporary = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("adopt-\(UUID().uuidString).part")
        // Removed on every way out — a refusal leaves no copy behind either.
        defer { try? files.removeItem(at: temporary) }

        do {
            try files.copyItem(at: url, to: temporary)
        } catch {
            return .failed("The file could not be copied: \(error.localizedDescription)")
        }
        let digest: String
        do {
            digest = try SHA256.hexDigest(ofFileAt: temporary)
        } catch {
            return .failed("The file could not be read: \(error.localizedDescription)")
        }

        switch ModelFileAdoption.decide(computedSHA256: digest, entry: entry) {
        case .refuse(let expected, let actual):
            // D-12 / D-64 ruling 5: a file that is not the manifest's model
            // is NOT cached (the temporary copy goes with the defer above).
            return .verificationFailed(expected: expected, actual: actual)
        case .accept(let fileName):
            do {
                try files.createDirectory(
                    at: ModelCache.rootDirectory(), withIntermediateDirectories: true)
                let destination = ModelCache.rootDirectory().appendingPathComponent(fileName)
                if files.fileExists(atPath: destination.path) {
                    try files.removeItem(at: destination)
                }
                try files.moveItem(at: temporary, to: destination)
                return .downloaded(destination)
            } catch {
                return .failed(
                    "The file was verified but could not be cached: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Internals

    /// Stream the URL to a temporary file (never 84 MB in memory).
    private func fetch(
        entry: ModelManifestEntry,
        progress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        let (bytes, response) = try await session.bytes(from: entry.url)
        let expected = entry.sizeBytes ?? 0
        var written: Int64 = 0
        let temporary = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("model-\(UUID().uuidString).part")
        FileManager.default.createFile(atPath: temporary.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temporary)
        defer { try? handle.close() }
        var buffer: [UInt8] = []
        buffer.reserveCapacity(64 * 1024)
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 64 * 1024 {
                try handle.write(contentsOf: Data(buffer))
                written += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if expected > 0 {
                    let fraction = min(Double(written) / Double(expected), 1)
                    await MainActor.run { progress(fraction) }
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: Data(buffer))
            written += Int64(buffer.count)
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            try? FileManager.default.removeItem(at: temporary)
            throw URLError(.badServerResponse)
        }
        await MainActor.run { progress(1) }
        return temporary
    }

    private static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet:
                return "No internet connection. PitchNotes needs a connection only for this one-time model download — after that it works in airplane mode."
            case .timedOut:
                return "The download timed out. Try again on a better connection."
            default:
                return "The download failed: \(urlError.localizedDescription)"
            }
        }
        return "The download failed: \(error.localizedDescription)"
    }
}
