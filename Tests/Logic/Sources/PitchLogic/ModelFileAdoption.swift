import Foundation

// ModelFileAdoption (L-628 — the human's checklist item 7.2, D-64 ruling 5) —
// the PURE half of "use a file the human chose".
//
// THE ROOT CAUSE THIS REPLACES: the Models screen's "Use file from Files"
// button never opened a picker. `adoptFromDocuments` SCANNED the app's own
// Documents folder for a file whose SHA256 matched, so the human could never
// choose a file and the button could only say "no file in the Files container
// matches".
//
// WHAT DOES NOT CHANGE — THE TRUST ANCHOR: a picked file is verified against
// the manifest's SHA256 exactly as a download is. A file that does not match
// is REFUSED and stated, never cached. Importing a file therefore cannot make
// an unknown or NC-licensed weight set ship-safe (D-46): the manifest decides
// which models exist, the checksum decides whether the file IS one of them,
// and the row keeps showing the manifest's license line whatever route put
// the file on the device.
//
// The file I/O (copy, hash, move) lives in the app's `ModelDownloadService`;
// everything that can be decided without a filesystem is here, unit-tested.

/// The decisions behind the Models screen's document picker.
public enum ModelFileAdoption {

    /// What a document picker's result carries.
    public enum Pick: Equatable {
        /// The human chose this file.
        case file(URL)
        /// The human dismissed the picker — nothing happened, and the screen
        /// says nothing.
        case dismissed
        /// The picker itself failed (not a dismissal).
        case failed(String)
    }

    /// Whether a picked file may be cached.
    public enum Decision: Equatable {
        /// The file IS the manifest's model: cache it under this name (the
        /// EXISTING `<name>-<sha256[:16]>` scheme the engine's locator uses).
        case accept(cacheFileName: String)
        /// Not the model the manifest names — refuse. NOTHING is cached.
        case refuse(expected: String, actual: String)
    }

    /// Read a document picker's result. A dismissal (a cancelled picker or an
    /// empty selection) is never an error.
    public static func pick(from result: Result<[URL], Error>) -> Pick {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return .dismissed }
            return .file(url)
        case .failure(let error):
            if isDismissal(error) { return .dismissed }
            return .failed(error.localizedDescription)
        }
    }

    /// Is this picker error a DISMISSAL?
    ///
    /// Two spellings are treated as one, because a dismissed picker has been
    /// seen as either: `CancellationError`, and the document picker's own
    /// user-cancelled Cocoa error (NSCocoaErrorDomain 3072 — a literal code,
    /// spelled the way `ImportFailure` spells the file-permission codes: the
    /// named constants are not in scope in this SPM target on CI). Any OTHER
    /// error — a permission failure, an unreadable file — is NOT a dismissal
    /// and is stated.
    public static func isDismissal(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        let ns = error as NSError
        return ns.domain == NSCocoaErrorDomain && ns.code == 3072
    }

    /// The adoption decision: the computed digest of the picked file against
    /// the manifest entry the human is adopting for.
    ///
    /// The SAME comparison the download path makes (`SHA256.matches`), so the
    /// two routes cannot drift: a match is cached under the canonical name,
    /// and anything else — a different file, or a malformed trust anchor — is
    /// refused. A missing or malformed anchor is never a silent pass.
    public static func decide(
        computedSHA256 digest: String, entry: ModelManifestEntry
    ) -> Decision {
        if SHA256.matches(computed: digest, expected: entry.sha256) {
            return .accept(cacheFileName: ModelCacheNaming.fileName(
                name: entry.name, sha256: entry.sha256))
        }
        return .refuse(
            expected: entry.sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            actual: digest.lowercased())
    }

    /// Which manifest model a digest actually belongs to, if any — so a file
    /// picked on the wrong row can be pointed at the right one (`basic-pitch`
    /// is the file `nmp.onnx`; the names do not match by eye).
    public static func identify(
        computedSHA256 digest: String, in entries: [ModelManifestEntry]
    ) -> ModelManifestEntry? {
        entries.first { SHA256.matches(computed: digest, expected: $0.sha256) }
    }
}

/// The user-facing strings of the file-adoption route, unit-tested with the
/// rules above (the repo rule — ImportFlowRules' and LongOperationProgress'
/// precedent).
public enum ModelFileAdoptionCopy {

    /// How much of a digest a message shows: enough to tell two files apart,
    /// never a 64-character run on a phone row.
    private static let digestPrefixLength = 12

    /// The row's status after a picked file was verified and cached. It says
    /// WHAT was verified (the manifest checksum) — never that the file is
    /// "clean" or "safe" (D-46: the license line is the manifest's, whatever
    /// route put the file on the device).
    public static let cachedStatus =
        "Verified against the manifest checksum — cached on this device."

    public static func cachedMessage(name: String) -> String {
        "\(name) verified against the manifest checksum and cached on this device. "
            + "Airplane mode works from here on."
    }

    /// The row's status after a picked file was refused.
    public static let refusedStatus =
        "Verification failed — this is not the file the manifest lists for the model, so it was NOT cached."

    /// The row's status when the picked file could not be opened or copied.
    public static let failedStatus = "The file could not be used."

    /// Why a picked file was refused, in the human's terms: which file, which
    /// model, and what to pick instead.
    ///
    /// - Parameters:
    ///   - fileName: the picked file's name (what the human saw in the picker).
    ///   - name: the manifest model the human was adopting for.
    ///   - expectedFile: the file the manifest lists for that model, if the
    ///     manifest's URL names one.
    ///   - actuallyIs: the manifest model the picked file DOES match, if any.
    public static func refusedMessage(
        fileName: String, name: String,
        expected: String, actual: String,
        expectedFile: String? = nil,
        actuallyIs other: String? = nil
    ) -> String {
        var text = "“\(fileName)” is not \(name): its checksum does not match the manifest "
            + "(expected \(shortDigest(expected)), got \(shortDigest(actual))), "
            + "so it was NOT cached."
        if let expectedFile {
            text += " Choose “\(expectedFile)” — the file the manifest lists for \(name)."
        }
        if let other {
            text += " Its checksum matches \(other) — use it on the \(other) row instead."
        }
        return text
    }

    /// The message when the picker itself failed. A dismissal never reaches
    /// here (`ModelFileAdoption.pick` filters it).
    public static func couldNotOpenMessage(_ reason: String) -> String {
        "The file could not be opened: \(reason)"
    }

    /// The file the manifest lists for a model ("nmp.onnx"), or nil when the
    /// manifest's URL names no file. A HINT, never a gate: the checksum
    /// decides, whatever the picked file is called.
    public static func expectedFile(for entry: ModelManifestEntry) -> String? {
        // A URL that ends in the host (`https://example.com/`) names no file:
        // its last path component reads as empty on Apple's Foundation and as
        // "/" on Linux's — neither is a file name.
        let file = String(entry.url.lastPathComponent.split(separator: "?", maxSplits: 1).first ?? "")
        guard !file.isEmpty, file != "/" else { return nil }
        return file
    }

    /// A digest as a message shows it: the first characters, visibly
    /// truncated.
    public static func shortDigest(_ digest: String) -> String {
        guard digest.count > digestPrefixLength else { return digest }
        return "\(digest.prefix(digestPrefixLength))…"
    }
}
