import Foundation

// ModelFileLocator (L-629, D-64 ruling 4) — WHERE the app finds a model's
// VERIFIED file: BUNDLED FIRST, then the on-device cache.
//
// THE HUMAN'S RULING: "add all necessary weights in the app for now" — the
// app must work offline from the FIRST launch, with no download step. The
// weights still never enter git: CI downloads each one at BUILD time,
// verifies it against the manifest's SHA256 (once as a download, once more
// INSIDE the archived .app) and embeds it in the app bundle. So a bundled
// file is one the manifest already vouches for.
//
// THE ONE NAMING SCHEME: a bundled file carries the SAME canonical name as a
// cached one — `<name>-<sha256[:16]>` — because the name is derived from the
// manifest entry alone. That is what makes the lookup self-checking: the app
// asks for the name the manifest IMPLIES, so a bundled file from an older
// manifest (an older sha) is simply not found, and nothing is trusted on the
// strength of a bare model name.
//
// BUNDLED FIRST because the bundled copy is the one verified for THIS build
// and it cannot be evicted; the cache (Application Support) is the fallback a
// download or a human-chosen file fills (L-628). Nothing here reads a file —
// the decision is pure, and the caller injects `fileExists`.

/// Where a model's verified file is.
public enum ModelFileLocator {

    /// A verified model file and where it is.
    public enum Location: Equatable {
        /// Inside the app bundle — embedded by CI and verified against the
        /// manifest at build time. Rides with the build; never downloaded.
        case bundled(URL)
        /// In the app's on-device cache — a one-time download, or a file the
        /// human chose (L-628); verified when it was cached.
        case cached(URL)

        /// The file, wherever it is.
        public var url: URL {
            switch self {
            case .bundled(let url), .cached(let url): return url
            }
        }
    }

    /// The folder reference `project.yml` embeds: the bundle gets
    /// `<App>/bundled/<name>-<sha256[:16]>`.
    public static let bundledFolderName = "bundled"

    /// The path a model's bundled copy has under a bundle root — whether or
    /// not it is there.
    public static func bundledURL(for entry: ModelManifestEntry, in bundleRoot: URL) -> URL {
        bundleRoot.appendingPathComponent(bundledFolderName, isDirectory: true)
            .appendingPathComponent(ModelCacheNaming.fileName(name: entry.name, sha256: entry.sha256))
    }

    /// Find a model's verified file: the BUNDLED copy first, then the one in
    /// `cacheDirectory`, then nil (the model is not on this device).
    ///
    /// - Parameters:
    ///   - bundleRoot: the app bundle's resource root, or nil when there is
    ///     no bundle to look in (a preview, a test).
    ///   - fileExists: injected so the rule is testable without a filesystem.
    public static func locate(
        _ entry: ModelManifestEntry,
        bundleRoot: URL?,
        cacheDirectory: URL,
        fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) -> Location? {
        if let bundleRoot {
            let bundled = bundledURL(for: entry, in: bundleRoot)
            if fileExists(bundled) { return .bundled(bundled) }
        }
        let cached = ModelCacheNaming.cachedURL(
            name: entry.name, sha256: entry.sha256, in: cacheDirectory)
        return fileExists(cached) ? .cached(cached) : nil
    }
}

/// The Models screen's copy for a bundled model (unit-tested with the rule —
/// the repo rule).
public enum ModelFileLocatorCopy {

    /// The row's status when the bundled copy is present — never "Downloaded"
    /// (nothing was), and never "clean": bundling changes nothing about a
    /// weight set's tier (D-46), and the row keeps its manifest license line.
    public static let bundledStatus =
        "Bundled with this build — verified against the manifest checksum when the app was built."

    /// The section note when this build carries its weights.
    public static let bundledNote =
        "This build carries its model weights, each verified against the manifest checksum when "
        + "the app was built — so PitchNotes works offline from the first launch. A model this "
        + "build does not carry can be downloaded once or taken from a file you choose; either "
        + "way its checksum is verified before anything is cached."
}
