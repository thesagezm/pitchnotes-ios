import XCTest
@testable import PitchLogic

// ModelFileLocator tests (D-72, superseding L-629 / D-64 ruling 4). The app
// finds a model's verified file in its ON-DEVICE CACHE first, then in the app
// bundle (a build that deliberately ships one) — and a file is only found
// under the name the manifest implies, so an older manifest's weights are
// never trusted on the strength of a bare model name.
//
// The human's ruling (D-72): the weights are NOT preinstalled — they are
// downloaded from the Models section, so the IPA is not made bigger than it
// needs to be.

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

    private func cachedPath() -> URL {
        ModelCacheNaming.cachedURL(name: "htdemucs", sha256: sha, in: cache)
    }

    // MARK: - The bundled path

    func testTheBundledPathIsTheFolderReferencePlusTheCanonicalName() {
        // A build that ships a weight set puts it in `<App>/bundled/`
        // (D-72 keeps the one canonical place, even though the DEFAULT build
        // ships none).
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

    func testTheCachedCopyWinsWhenBothExist() {
        // D-72: the CACHE first — the default build's source is the one-time
        // download, and a download the human made is never second-guessed.
        let bundled = ModelFileLocator.bundledURL(for: entry(), in: bundle)
        let cached = cachedPath()
        XCTAssertEqual(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([bundled, cached])),
            .cached(cached))
    }

    func testTheBundleIsUsedWhenNothingWasDownloaded() {
        // A build that deliberately ships a weight set still works: with
        // nothing in the cache, the bundled copy is found.
        let bundled = ModelFileLocator.bundledURL(for: entry(), in: bundle)
        XCTAssertEqual(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([bundled])),
            .bundled(bundled))
    }

    func testTheCacheIsUsedWhenNothingIsBundled() {
        let cached = cachedPath()
        XCTAssertEqual(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([cached])),
            .cached(cached))
    }

    func testAModelThatIsNowhereIsNil() {
        // A MISSING MODEL IS A STATED STATE: the lookup says "not on this
        // device" (nil), and the UI turns that into "Not downloaded yet."
        // It is never a silent no-op.
        XCTAssertNil(
            ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                    fileExists: exists([])))
    }

    func testWithoutABundleRootTheCacheIsStillConsulted() {
        // A preview or a test has no app bundle — the cache still answers.
        let cached = cachedPath()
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
        let cached = cachedPath()
        let found = ModelFileLocator.locate(entry(), bundleRoot: bundle, cacheDirectory: cache,
                                            fileExists: exists([cached]))
        XCTAssertEqual(found?.url.path, cached.path)
    }

    // MARK: - The honest copy (what the Models screen says)

    func testTheStatusCopyNeverCallsABundledWeightClean() {
        // D-46: where a weight lives changes nothing about a weight set's
        // tier. The status says the checksum was verified — never "clean".
        XCTAssertTrue(ModelFileLocatorCopy.bundledStatus.contains("verified against the manifest checksum"))
        XCTAssertTrue(ModelFileLocatorCopy.bundledStatus.contains("Bundled with this build"))
        for text in [ModelFileLocatorCopy.bundledStatus, ModelFileLocatorCopy.bundledNote] {
            XCTAssertFalse(text.lowercased().contains("clean"), text)
        }
    }

    func testTheMissingStatusSaysItIsNotDownloadedAndPointsAtTheDownload() {
        // D-72: the default build ships no weights, so the row must say the
        // model is NOT here and what to do about it — never "ready", never
        // "bundled".
        XCTAssertTrue(ModelFileLocatorCopy.missingStatus.contains("Not downloaded yet"),
                      ModelFileLocatorCopy.missingStatus)
        XCTAssertTrue(ModelFileLocatorCopy.missingStatus.contains("checksum"),
                      ModelFileLocatorCopy.missingStatus)
        XCTAssertFalse(ModelFileLocatorCopy.missingStatus.lowercased().contains("clean"),
                       ModelFileLocatorCopy.missingStatus)
    }

    func testTheDownloadNoteSaysTheWeightsAreNotInstalledWithTheApp() {
        // The human's ruling, stated in the app: the weights are NOT
        // preinstalled, they are fetched once, verified, and then the app is
        // offline for good.
        let note = ModelFileLocatorCopy.downloadNote
        XCTAssertTrue(note.contains("not installed with the app"), note)
        XCTAssertTrue(note.contains("downloaded once"), note)
        XCTAssertTrue(note.contains("verified"), note)
        XCTAssertTrue(note.contains("airplane mode"), note)
        XCTAssertTrue(note.contains("never enter git") || note.contains("never entered git")
                      || note.contains("Model files never enter git"), note)
    }

    func testTheSourceTextNamesTheHostAndThePathWithoutTheScheme() {
        // D-72: the row shows WHERE a model comes from. The LINK carries the
        // full URL; the TEXT is the host + path, so the human can recognise
        // it on a narrow row.
        let url = URL(string: "https://huggingface.co/thesagezm/pitchnotes-models/resolve/main/swiftf0/model.onnx")!
        let text = ModelFileLocatorCopy.sourceText(for: url)
        XCTAssertEqual(text, "huggingface.co/thesagezm/pitchnotes-models/resolve/main/swiftf0/model.onnx")
        XCTAssertFalse(text.hasPrefix("https://"), text)
        XCTAssertFalse(text.contains(" "), text)
    }

    func testTheSourceTextFallsBackToTheWholeURLWhenThereIsNoHost() {
        let url = URL(string: "file:///tmp/model.onnx")!
        XCTAssertEqual(ModelFileLocatorCopy.sourceText(for: url), url.absoluteString)
    }
}
