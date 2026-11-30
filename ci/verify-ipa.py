#!/usr/bin/env python3
"""Reject an IPA missing its executable, JIT helper, or guest creation assets."""
import hashlib
from pathlib import Path
import plistlib
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PREFIX = "Payload/Henge.app/"


def digest(handle):
    value = hashlib.sha256()
    for block in iter(lambda: handle.read(1024 * 1024), b""):
        value.update(block)
    return value.digest()


def main():
    with zipfile.ZipFile(sys.argv[1]) as archive:
        if archive.testzip() is not None:
            raise SystemExit("IPA contains a damaged ZIP member")
        info = plistlib.loads(archive.read(PREFIX + "Info.plist"))
        assert info["CFBundleIdentifier"] == "com.pocketvphone.app", "Wrong app bundle identifier"
        assert info["CFBundleDisplayName"] == "PocketVPhone", "Wrong app display name"
        for name in ["Henge", "henge-jit.js", "PlugIns/HengeJITHelper.appex/HengeJITHelper",
                     "Frameworks/StikJIT.framework/StikJIT"]:
            assert archive.getinfo(PREFIX + name).file_size > 0, f"Missing or empty: {name}"
        resources = ROOT / "work/vphone-resources"
        count = 0
        for source in resources.rglob("*"):
            if source.is_file():
                name = PREFIX + "VPhoneResources/" + source.relative_to(resources).as_posix()
                with source.open("rb") as expected, archive.open(name) as actual:
                    assert digest(actual) == digest(expected), f"Changed resource: {name}"
                count += 1
        assert count >= 6, "No verified guest resources available"
    print(f"PASS: PocketVPhone IPA bundle and {count} guest resource files verified")


if __name__ == "__main__":
    main()
