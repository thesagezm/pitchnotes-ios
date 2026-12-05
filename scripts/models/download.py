#!/usr/bin/env python3
"""Model manifest download tool (L-005).

Reads Models/manifest.json, validates its schema, downloads the requested
entry, verifies SIZE + SHA256, caches it, and prints the local path.

Exit codes:
  0  success
  1  manifest missing / schema invalid
  2  entry not found
  3  download failed (network / HTTP)
  4  verification failed (size or sha256 mismatch)
  5  --verify-only: the canonical file is not in --cache-dir (nothing to verify)

Usage:
  python3 -I scripts/models/download.py --validate-only
  python3 -I scripts/models/download.py --entry test-blob
  python3 -I scripts/models/download.py --entry test-blob --url <override-url> --cache-dir <dir>
  python3 -I scripts/models/download.py --entry htdemucs --cache-dir <dir> --verify-only

--url overrides the manifest URL for one run (CI D-2 placeholder points at the
committed test blob's raw URL until HF repo thesagezm/pitchnotes-models exists).

--verify-only (L-629) never downloads: the canonical file must ALREADY be in
--cache-dir with the manifest's size AND sha256. CI uses it on the weights
EMBEDDED in the archived .app, so the thing that ships is the thing that gets
hashed — by the same verifier that checked the download.
"""

import argparse
import hashlib
import json
import shutil
import sys
import urllib.error
import urllib.request
from pathlib import Path

CHUNK = 8192
REQUIRED_FIELDS = {
    "name": str,
    "version": str,
    "url": str,
    "sha256": str,
    "size": int,
    "license": str,
    "runtime": str,
    "io": dict,
}


def fail(code: int, message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    sys.exit(code)


def validate_manifest(manifest: object, source: str) -> list:
    if not isinstance(manifest, dict):
        fail(1, f"{source}: top level must be an object")
    if manifest.get("schemaVersion") != 1:
        fail(1, f"{source}: schemaVersion must be 1")
    models = manifest.get("models")
    if not isinstance(models, list) or not models:
        fail(1, f"{source}: 'models' must be a non-empty array")
    names = set()
    for i, entry in enumerate(models):
        where = f"{source}: models[{i}]"
        if not isinstance(entry, dict):
            fail(1, f"{where}: entry must be an object")
        for field, expected in REQUIRED_FIELDS.items():
            if field not in entry:
                fail(1, f"{where}: missing required field '{field}'")
            if entry[field] is None or not isinstance(entry[field], expected):
                fail(1, f"{where}: field '{field}' must be {expected.__name__}")
        sha = entry["sha256"]
        if len(sha) != 64 or any(c not in "0123456789abcdef" for c in sha.lower()):
            fail(1, f"{where}: 'sha256' must be 64 hex chars")
        if entry["size"] < 0:
            fail(1, f"{where}: 'size' must be >= 0")
        if entry["name"] in names:
            fail(1, f"{where}: duplicate model name '{entry['name']}'")
        names.add(entry["name"])
    return models


def load_manifest(path: Path) -> list:
    if not path.is_file():
        fail(1, f"manifest not found: {path}")
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        fail(1, f"{path}: unreadable manifest ({exc})")
    return validate_manifest(raw, str(path))


def verification_error(path: Path, entry: dict, label):
    """SIZE + SHA256 against the manifest. Returns the problem, or None when
    the file IS what the manifest names. One verifier for both the download
    and the --verify-only check on an embedded copy; `label` is what the
    message names (the URL for a download, the path for an embedded copy)."""
    actual = path.stat().st_size
    if actual != entry["size"]:
        return f"size mismatch for {label}: expected {entry['size']}, got {actual}"
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != entry["sha256"].lower():
        return f"sha256 mismatch for {label}: expected {entry['sha256']}, got {digest}"
    return None


def fetch(entry: dict, cache_dir: Path, url_override: str) -> Path:
    url = url_override or entry["url"]
    cache_dir.mkdir(parents=True, exist_ok=True)
    dest = cache_dir / f"{entry['name']}-{entry['sha256'][:16]}"

    if dest.is_file() and dest.stat().st_size == entry["size"]:
        print(f"cached: {dest}")
        return dest

    part = dest.with_suffix(".part")
    try:
        with urllib.request.urlopen(url, timeout=60) as response:
            with part.open("wb") as out:
                while True:
                    chunk = response.read(CHUNK)
                    if not chunk:
                        break
                    out.write(chunk)
    except (urllib.error.URLError, OSError) as exc:
        part.unlink(missing_ok=True)
        fail(3, f"download failed ({url}): {exc}")

    problem = verification_error(part, entry, url)
    if problem:
        part.unlink(missing_ok=True)
        fail(4, problem)

    shutil.move(str(part), str(dest))
    print(f"downloaded + verified: {dest} ({entry['size']} bytes)")
    return dest


def verify_cached(entry: dict, cache_dir: Path) -> Path:
    """--verify-only: the canonical file must already be there — nothing is
    downloaded, and a missing file is its own failure (exit 5), distinct from
    a file that is present but is not what the manifest names (exit 4)."""
    dest = cache_dir / f"{entry['name']}-{entry['sha256'][:16]}"
    if not dest.is_file():
        fail(5, f"{dest} is missing — nothing to verify for '{entry['name']}'")
    problem = verification_error(dest, entry, dest)
    if problem:
        fail(4, problem)
    # NOT "verified: <path>" — that is a substring of the download line the
    # spike runners parse. This mode prints its own, unmistakable prefix.
    print(f"verify-only OK: {dest} ({entry['size']} bytes)")
    return dest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--manifest", default="Models/manifest.json",
                        help="path to manifest.json (default: Models/manifest.json)")
    parser.add_argument("--entry", help="model name to download")
    parser.add_argument("--url", help="override the entry's URL for this run (D-2 placeholder)")
    parser.add_argument("--cache-dir", default="Models/downloads",
                        help="cache directory (default: Models/downloads, gitignored)")
    parser.add_argument("--validate-only", action="store_true",
                        help="validate the manifest schema and exit")
    parser.add_argument("--verify-only", action="store_true",
                        help="do not download: the canonical file must already be in --cache-dir "
                             "with the manifest's size AND sha256 (exit 5 when it is missing)")
    args = parser.parse_args()

    models = load_manifest(Path(args.manifest))
    if args.validate_only:
        print(f"manifest OK: {len(models)} entr{'y' if len(models) == 1 else 'ies'} validated")
        return

    if not args.entry:
        parser.error("--entry is required unless --validate-only is given")
    if args.verify_only and args.url:
        parser.error("--url has no meaning with --verify-only (nothing is downloaded)")
    matches = [m for m in models if m["name"] == args.entry]
    if not matches:
        fail(2, f"entry '{args.entry}' not in {args.manifest} (have: {', '.join(m['name'] for m in models)})")

    if args.verify_only:
        verify_cached(matches[0], Path(args.cache_dir))
        return
    fetch(matches[0], Path(args.cache_dir), args.url)


if __name__ == "__main__":
    main()
