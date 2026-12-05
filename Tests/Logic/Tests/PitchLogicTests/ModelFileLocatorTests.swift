import XCTest
@testable import PitchLogic

// ModelFileLocator tests (L-629, D-64 ruling 4). The app finds a model's
// verified file BUNDLED FIRST, then in its cache — and a bundled file is only
// found under the name the manifest implies, so an older manifest's weights
// are never trusted on the strength of a bare model name.

final class ModelFileLocatorTests: XCTestCase {

    private let sha = "72b17c42d308982ddb5069bc3bf48b81a5aac4cb6516e4366c0fa7cef6df0064"
    private let bundle = URL(fileURLWithPath: "/tmp/PitchNotes.app", isDirectory: true)
    private let cache = URL(fileURLWithPath: "/tmp/Application Support/PitchNotes/Models/downloads",
                            isDirectory: true)

    private func entry(_ sha256: String? = nil) -> ModelManifestEntry {
        ModelManifestEntry(
            name: "htdemucs", url: URL(string: "https://example.com/htdemucs.bin")!,
            sha256: sha256 ?? sha)
    }

    /// `fileExists` over a fixed set of paths — the rule is decided without a
    /// filesystem.
    private func exists(_ paths: [URL]) -> (URL) -> Bool {
        let wanted = Set(paths.map(\.path))
        return { wanted.contains($0.path) }
    }

    // MARK: - The bundled path

    func testTheBundledPathIsTheFolderReferencePlusTheCanonicalName() {
        // project.yml embeds `Models/bundled` as a folder reference, so the
        // bundle holds `<App>/bundled/<name>-<sha256[:16]>`.
        XCTAssertEqual(
            ModelFileLocator.bundledURL(for: entry(), in: bundle).path,
            "/tmp/PitchNotes.app/bundled/htdemucs-72b17c42d308982d")
        XCTAssertEqual(ModelFileLocator.bundledFolderName, "bundled")
    }

    func testABundledFileAndACachedFileShareTheCanonicalName() {
        // ONE naming scheme: the name is derived from the manifest entry, so
        // the bundle, the download and a human-chosen file all agree.
        let model = entry()
        XCTAssertEqual(
            ModelFileLocator.bundledURL(for: model, in: bundle).lastPathComponent,
            ModelCacheNaming.cachedURL(name: model.name, sha256: model.sha256, in: cache)
                .lastPathComponent)
    }

    // MARK: - The precedence

    func testTheBundledCopyWinsWhenBothExist() {
        let bundled = ModelFileLocator.bundledURL(for: entry(), in: bundle)
        let cached = ModelCacheNaming.cachedURL(name: "htdemucs", sha256: sha, in: cache)
        XCTAssertEqual(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([bundled, cached])),
            .bundled(bundled))
    }

    func testTheCacheIsUsedWhenNothingIsBundled() {
        let cached = ModelCacheNaming.cachedURL(name: "htdemucs", sha256: sha, in: cache)
        XCTAssertEqual(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([cached])),
            .cached(cached))
    }

    func testAModelThatIsNowhereIsNil() {
        XCTAssertNil(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([])))
    }

    func testWithoutABundleRootTheCacheIsStillConsulted() {
        // A preview or a test has no app bundle — the cache is the fallback.
        let cached = ModelCacheNaming.cachedURL(name: "htdemucs", sha256: sha, in: cache)
        XCTAssertEqual(
            ModelFileLocator.locate(entry(), bundleRoot: nil, cacheDirectory: cache,
                                    fileExists: exists([cached])),
            .cached(cached))
        XCTAssertNil(
            ModelFileLocator.locate(entry(), bundleRoot: nil, cacheDirectory: cache,
                                    fileExists: exists([cached.deletingLastPathComponent()])),
            "a file that is merely IN the folder is not the model — the exact path is asked for")
    }

    // MARK: - The self-checking name

    func testABundledFileFromAnOlderManifestIsNotFound() {
        // The manifest moved on (a new sha); the build still carries the old
        // file. The lookup asks for the NEW name and must miss — it never
        // falls back to "whatever is called htdemucs".
        let oldSHA = String(sha.reversed())
        let stale = ModelFileLocator.bundledURL(for: entry(oldSHA), in: bundle)
        XCTAssertNil(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([stale])))
    }

    func testAModelNameAloneIsNeverEnough() {
        // A bare `<App>/bundled/htdemucs` (no sha prefix) is NOT the model.
        let bare = bundle.appendingPathComponent("bundled", isDirectory: true)
            .appendingPathComponent("htdemucs")
        XCTAssertNil(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([bare])))
    }

    func testTheLocationHandsBackTheFileItFound() {
        let bundled = ModelFileLocator.bundledURL(for: entry(), in: bundle)
        let found = ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                            fileExists: exists([bundled]))
        XCTAssertEqual(found?.url.path, bundled.path)
    }

    // MARK: - The honest copy (what the Models screen says)

    func testTheStatusCopyNeverCallsABundledWeightClean() {
        // D-46: bundling changes nothing about a weight set's tier. The
        // status says the checksum was verified at build time — never "clean".
        XCTAssertTrue(ModelFileLocatorCopy.bundledStatus.contains("verified against the manifest checksum"))
        XCTAssertTrue(ModelFileLocatorCopy.bundledStatus.contains("Bundled with this build"))
        for text in [ModelFileLocatorCopy.bundledStatus, ModelFileLocatorCopy.bundledNote] {
            XCTAssertFalse(text.lowercased().contains("clean"), text)
        }
    }

    func testTheBundledNoteSaysTheAppWorksOfflineFromTheFirstLaunch() {
        XCTAssertTrue(ModelFileLocatorCopy.bundledNote.contains("first launch"), ModelFileLocatorCopy.bundledNote)
        XCTAssertTrue(ModelFileLocatorCopy.bundledNote.contains("checksum"), ModelFileLocatorCopy.bundledNote)
    }
}
