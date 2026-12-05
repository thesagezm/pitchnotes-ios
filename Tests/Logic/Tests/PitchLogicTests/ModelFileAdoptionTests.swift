import XCTest
@testable import PitchLogic

// ModelFileAdoption tests (L-628 — the human's checklist item 7.2, D-64
// ruling 5). The Models screen's document picker feeds a file the HUMAN chose
// through the SAME SHA256 trust anchor the download uses: a match is cached
// under the canonical name, anything else is refused and never cached.

final class ModelFileAdoptionTests: XCTestCase {

    /// The bytes of "the manifest's model".
    private var modelBytes: Data { Data("the model the manifest names".utf8) }

    /// The digest of "the manifest's model" — produced by the real hasher.
    private var modelDigest: String { SHA256.hexDigest(of: modelBytes) }

    /// A different file (same length, different bytes — size alone cannot
    /// tell them apart).
    private var otherDigest: String { SHA256.hexDigest(of: Data("the model the manifest NAMES".utf8)) }

    private func entry(
        _ name: String = "basic-pitch",
        sha256: String? = nil,
        file: String = "basic-pitch/nmp.onnx"
    ) -> ModelManifestEntry {
        ModelManifestEntry(
            name: name,
            url: URL(string: "https://huggingface.co/thesagezm/pitchnotes-models/resolve/main/\(file)")!,
            sha256: sha256 ?? modelDigest)
    }

    // MARK: - The decision (the same comparison the download makes)

    func testTheManifestDigestIsAcceptedUnderTheCanonicalName() {
        let decision = ModelFileAdoption.decide(computedSHA256: modelDigest, entry: entry())
        XCTAssertEqual(decision, .accept(cacheFileName: "basic-pitch-\(modelDigest.prefix(16))"))
    }

    func testTheCanonicalNameIsTheCachesOwnScheme() {
        // The file must land where the ENGINE's locator looks — the same
        // `<name>-<sha256[:16]>` rule `ModelCache.cachedURL(for:)` uses.
        let model = entry()
        guard case .accept(let fileName) =
                ModelFileAdoption.decide(computedSHA256: modelDigest, entry: model)
        else { return XCTFail("the manifest's own digest must be accepted") }
        XCTAssertEqual(fileName, ModelCacheNaming.fileName(name: model.name, sha256: model.sha256))
    }

    func testAUppercaseManifestAnchorStillMatches() {
        // `SHA256.matches` is case-insensitive; the cached name is spelled the
        // way the cache spells it for that entry (the manifest's own text).
        let upper = entry(sha256: modelDigest.uppercased())
        guard case .accept(let fileName) =
                ModelFileAdoption.decide(computedSHA256: modelDigest, entry: upper)
        else { return XCTFail("an uppercase anchor is still the same anchor") }
        XCTAssertEqual(fileName, ModelCacheNaming.fileName(name: upper.name, sha256: upper.sha256))
    }

    func testADifferentFileIsRefused() {
        XCTAssertNotEqual(otherDigest, modelDigest, "the two fixtures must be different files")
        let decision = ModelFileAdoption.decide(computedSHA256: otherDigest, entry: entry())
        XCTAssertEqual(decision, .refuse(expected: modelDigest, actual: otherDigest))
    }

    func testAMalformedTrustAnchorNeverAccepts() {
        // A missing or malformed anchor is never a silent pass — the file is
        // refused even if the digest "matches" the malformed text.
        for anchor in ["", "abc", String(modelDigest.dropLast()), "zz" + String(modelDigest.dropFirst(2))] {
            let decision = ModelFileAdoption.decide(
                computedSHA256: anchor, entry: entry(sha256: anchor))
            if case .accept = decision {
                XCTFail("a malformed anchor (\(anchor)) must never accept a file")
            }
        }
    }

    func testAMalformedComputedDigestIsRefused() {
        let decision = ModelFileAdoption.decide(
            computedSHA256: "not-a-digest", entry: entry())
        XCTAssertEqual(decision, .refuse(expected: modelDigest, actual: "not-a-digest"))
    }

    func testTheRefusalCarriesBothDigestsLowercased() {
        let decision = ModelFileAdoption.decide(
            computedSHA256: otherDigest, entry: entry(sha256: " \(modelDigest.uppercased())\n"))
        XCTAssertEqual(decision, .refuse(expected: modelDigest, actual: otherDigest))
    }

    func testIdentifyFindsTheModelAFileActuallyIs() {
        // Each fixture model has its OWN digest (an earlier cut of this test
        // gave both the same one — "the first match" was then the right
        // answer, and the assertion was the bug).
        let htdemucsDigest = SHA256.hexDigest(of: Data("the separation weights".utf8))
        let htdemucs = entry("htdemucs", sha256: htdemucsDigest,
                             file: "htdemucs/ggml-model-htdemucs-4s-f16.bin")
        let basicPitch = entry()
        XCTAssertEqual(
            ModelFileAdoption.identify(computedSHA256: modelDigest, in: [htdemucs, basicPitch]),
            basicPitch)
        XCTAssertEqual(
            ModelFileAdoption.identify(computedSHA256: htdemucsDigest, in: [htdemucs, basicPitch]),
            htdemucs)
        XCTAssertNil(
            ModelFileAdoption.identify(computedSHA256: otherDigest, in: [htdemucs, basicPitch]),
            "a file matching no manifest model is identified as nothing")
    }

    // MARK: - The picker's result

    func testAPickedFileIsReturned() {
        let url = URL(fileURLWithPath: "/tmp/picked/nmp.onnx")
        XCTAssertEqual(
            ModelFileAdoption.pick(from: .success([url])), .file(url))
    }

    func testAnEmptySelectionIsADismissal() {
        XCTAssertEqual(ModelFileAdoption.pick(from: .success([])), .dismissed)
    }

    func testACancellationErrorIsADismissal() {
        XCTAssertEqual(
            ModelFileAdoption.pick(from: .failure(CancellationError())), .dismissed)
    }

    func testTheDocumentPickersUserCancelledErrorIsADismissal() {
        // NSCocoaErrorDomain 3072 = the document picker's own "user cancelled".
        let cancelled = NSError(domain: NSCocoaErrorDomain, code: 3072)
        XCTAssertTrue(ModelFileAdoption.isDismissal(cancelled))
        XCTAssertEqual(ModelFileAdoption.pick(from: .failure(cancelled)), .dismissed)
    }

    func testAnotherCocoaErrorIsNotADismissal() {
        // 257 = NSFileReadNoPermissionError — a real failure the screen must
        // state, never swallow as a dismissal.
        let denied = NSError(domain: NSCocoaErrorDomain, code: 257,
                             userInfo: [NSLocalizedDescriptionKey: "Permission denied"])
        XCTAssertFalse(ModelFileAdoption.isDismissal(denied))
        XCTAssertEqual(
            ModelFileAdoption.pick(from: .failure(denied)), .failed("Permission denied"))
    }

    // MARK: - The copy (what the human reads)

    func testTheCachedCopyStatesWhatWasVerified() {
        XCTAssertEqual(
            ModelFileAdoptionCopy.cachedMessage(name: "basic-pitch"),
            "basic-pitch verified against the manifest checksum and cached on this device. "
                + "Airplane mode works from here on.")
        XCTAssertTrue(ModelFileAdoptionCopy.cachedStatus.contains("manifest checksum"))
    }

    func testTheRefusalNamesTheFileTheModelAndSaysNotCached() {
        let message = ModelFileAdoptionCopy.refusedMessage(
            fileName: "model.onnx", name: "basic-pitch",
            expected: modelDigest, actual: otherDigest,
            expectedFile: "nmp.onnx")
        XCTAssertTrue(message.hasPrefix("“model.onnx” is not basic-pitch:"), message)
        XCTAssertTrue(message.contains("it was NOT cached"), message)
        XCTAssertTrue(message.contains("Choose “nmp.onnx”"), "the human is told which file to pick: \(message)")
        XCTAssertTrue(message.contains("expected \(modelDigest.prefix(12))…"), message)
        XCTAssertTrue(message.contains("got \(otherDigest.prefix(12))…"), message)
        XCTAssertFalse(message.contains(modelDigest), "a message never prints a full 64-character digest")
    }

    func testTheRefusalPointsAtTheRowTheFileBelongsTo() {
        let pointed = ModelFileAdoptionCopy.refusedMessage(
            fileName: "model.onnx", name: "basic-pitch",
            expected: modelDigest, actual: otherDigest, actuallyIs: "swiftf0")
        XCTAssertTrue(
            pointed.hasSuffix("Its checksum matches swiftf0 — use it on the swiftf0 row instead."),
            pointed)

        let unpointed = ModelFileAdoptionCopy.refusedMessage(
            fileName: "notes.txt", name: "basic-pitch",
            expected: modelDigest, actual: otherDigest)
        XCTAssertFalse(unpointed.contains("row"), unpointed)
        XCTAssertTrue(unpointed.hasSuffix("so it was NOT cached."), unpointed)
    }

    func testTheAdoptionCopyNeverCallsAFileCleanOrSafe() {
        // D-46: a weight set's tier is the manifest's, not the route's. The
        // adoption copy may say the checksum matched — never "clean".
        let strings = [
            ModelFileAdoptionCopy.cachedStatus,
            ModelFileAdoptionCopy.cachedMessage(name: "basic-pitch"),
            ModelFileAdoptionCopy.refusedStatus,
            ModelFileAdoptionCopy.failedStatus,
            ModelFileAdoptionCopy.couldNotOpenMessage("denied"),
            ModelFileAdoptionCopy.refusedMessage(
                fileName: "nmp.onnx", name: "basic-pitch",
                expected: modelDigest, actual: otherDigest,
                expectedFile: "nmp.onnx", actuallyIs: "htdemucs"),
        ]
        for text in strings {
            let lowered = text.lowercased()
            XCTAssertFalse(lowered.contains("clean"), text)
            XCTAssertFalse(lowered.contains("safe"), text)
        }
    }

    func testTheCouldNotOpenMessageCarriesTheReason() {
        XCTAssertEqual(
            ModelFileAdoptionCopy.couldNotOpenMessage("Permission denied"),
            "The file could not be opened: Permission denied")
    }

    func testShortDigestIsVisiblyTruncated() {
        XCTAssertEqual(
            ModelFileAdoptionCopy.shortDigest(modelDigest),
            "\(modelDigest.prefix(12))…")
        XCTAssertEqual(ModelFileAdoptionCopy.shortDigest("abc"), "abc")
    }

    func testExpectedFileIsTheManifestsFileName() {
        XCTAssertEqual(
            ModelFileAdoptionCopy.expectedFile(for: entry()), "nmp.onnx")
        XCTAssertEqual(
            ModelFileAdoptionCopy.expectedFile(for: entry(file: "x/weights.bin?download=true")),
            "weights.bin")
        let folderOnly = ModelManifestEntry(
            name: "x", url: URL(string: "https://example.com/")!, sha256: modelDigest)
        XCTAssertNil(
            ModelFileAdoptionCopy.expectedFile(for: folderOnly),
            "a URL that names no file yields no hint")
    }

    func testAPickedFileKeepsTheModelsOwnCanonicalName() {
        // Whatever the picked file is CALLED, it is cached as the model.
        let picked = URL(fileURLWithPath: "/tmp/iCloud Drive/nmp (1).onnx")
        guard case .file(let url) = ModelFileAdoption.pick(from: .success([picked])) else {
            return XCTFail("a picked file is a file")
        }
        guard case .accept(let fileName) =
                ModelFileAdoption.decide(computedSHA256: modelDigest, entry: entry()) else {
            return XCTFail("the manifest's own digest must be accepted")
        }
        XCTAssertEqual(url.lastPathComponent, "nmp (1).onnx")
        XCTAssertEqual(fileName, "basic-pitch-\(modelDigest.prefix(16))")
    }
}
