#!/usr/bin/env python3
"""Compile portable app logic and inspect a real IPSW without extracting firmware.

This does not build the iOS app; that requires Xcode on a Mac.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipsw", type=Path, help="also read this IPSW's BuildManifest (read-only)")
    args = parser.parse_args()
    compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
    if not compiler:
        candidates = sorted((Path.home() / ".local/share/swiftly/toolchains").glob("*/usr/bin/swiftc"))
        if candidates:
            compiler = str(candidates[-1])
    if not compiler:
        parser.error("Swift 6+ is required; set SWIFTC to its swiftc executable")
    work = ROOT / "work/checks"
    work.mkdir(parents=True, exist_ok=True)
    sources = ROOT / "ios/Henge"
    executable = work / "ipsw-metadata-tests"
    subprocess.run([compiler, str(sources / "IPSWMetadata.swift"),
                    str(ROOT / "tests/IPSWMetadataTests.swift"), "-o", str(executable)], check=True)
    command = [str(executable)]
    if args.ipsw:
        with zipfile.ZipFile(args.ipsw) as archive:
            manifests = [entry for entry in archive.infolist() if entry.filename == "BuildManifest.plist"]
            if len(manifests) != 1 or not 0 < manifests[0].file_size <= 32 << 20:
                parser.error("IPSW must contain exactly one BuildManifest.plist, at most 32 MiB")
            manifest = work / "BuildManifest.plist"
            manifest.write_bytes(archive.read(manifests[0]))
        command.append(str(manifest))
    subprocess.run(command, check=True)
    # Parsing catches Swift syntax errors; Apple SDK typechecking remains a Mac gate.
    subprocess.run([compiler, "-frontend", "-parse", *map(str, [
        sources / name for name in ["IPSWImportView.swift", "DeviceInstaller.swift", "InstallView.swift", "HengeApp.swift"]
    ])], check=True)
    print("PASS: changed iOS Swift files parse (Apple SDK typecheck and device tests pending)")


if __name__ == "__main__":
    main()
