#!/usr/bin/env python3
"""Reuse the matching upstream release's guest assets, preserving their notices.

Only VPhoneResources is extracted. The upstream app executable is not reused.
"""
import hashlib
import json
from pathlib import Path, PurePosixPath
import shutil
import stat
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
REQUIRED = ("guest-resources.aar", "OpenAVB/OpenAVB.bin", "OpenSEP/OpenSEP.bin",
            "OpenAVB/LICENSE", "OpenSEP/LICENSE", "patches_presets/standard.plist")


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def main():
    pin = json.loads((ROOT / "upstream-lock.json").read_text())["monolith"]["resource_asset"]
    cache = ROOT / "work/ci/Monolith.ipa"
    cache.parent.mkdir(parents=True, exist_ok=True)
    if not cache.exists():
        temporary = cache.with_suffix(".partial")
        request = urllib.request.Request(pin["url"], headers={"User-Agent": "PocketVPhone-build"})
        with urllib.request.urlopen(request, timeout=120) as response, temporary.open("wb") as handle:
            shutil.copyfileobj(response, handle)
        temporary.rename(cache)
    if sha256(cache) != pin["sha256"]:
        raise SystemExit("Pinned resource IPA failed SHA-256 verification; no resources extracted")
    output = ROOT / "work/vphone-resources"
    prefix = pin["zip_prefix"]
    with zipfile.ZipFile(cache) as archive:
        entries = [entry for entry in archive.infolist() if entry.filename.startswith(prefix) and not entry.is_dir()]
        names = {entry.filename[len(prefix):] for entry in entries}
        if not set(REQUIRED) <= names or len(names) != len(entries):
            raise SystemExit("Pinned release has missing or duplicate guest resources")
        for entry in entries:
            relative = PurePosixPath(entry.filename[len(prefix):])
            if relative.is_absolute() or ".." in relative.parts or stat.S_ISLNK(entry.external_attr >> 16):
                raise SystemExit("Unsafe path in upstream resources")
            destination = output.joinpath(*relative.parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(entry) as source, destination.open("wb") as target:
                shutil.copyfileobj(source, target)
    for name in REQUIRED:
        if not (output / name).stat().st_size:
            raise SystemExit(f"Empty guest resource: {name}")
    (output / "RESOURCE-PROVENANCE.json").write_text(json.dumps(pin, indent=2) + "\n")
    print(f"Verified and extracted {len(entries)} upstream resource files to {output}")


if __name__ == "__main__":
    main()
