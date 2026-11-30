# PocketVPhone

**Choose an IPSW → create a virtual device automatically → run it locally on an iPhone or iPad.**

That is the product goal. People should not need a prepared VM, terminal commands, a manually chosen cloudOS image, or a particular physical device model to start. The guest model comes from the firmware, independently of the host. Supporting more firmware should expand the same flow.

**Status — 2026-11-30:** first implementation of the IPSW entry point, based on Monolith `v0.3.0-beta.1`. Portable metadata tests pass, including reading a real iPad mini IPSW. The iOS app has **not** been built or run in this project. Universal firmware boot compatibility is not established.

## The app flow

1. On a new installation, open **Install → IPSW → Choose IPSW**.
2. PocketVPhone reads `BuildManifest.plist` to identify the OS version, exact build, model, and board. Renaming a file does not change its identity. Archives covering multiple distinct supported models offer a model picker; Wi-Fi/cellular aliases share a profile.
3. Tap **Create and Run**. The app supplies the local file to Monolith's existing on-device preparation, patching, restore, and system-installation pipeline. It selects companion cloudOS automatically using the upstream catalog. Additional downloads and an internet connection can still be required.
4. On completion, the app opens the new guest's session. If the final installation stages fail after restore, **Retry the last steps** retains the request to run the guest when complete.

The host still needs working JIT, sufficient memory and storage, and a sideloaded app. Those requirements cannot be removed by accepting an IPSW.

## Compatibility

“Universal” describes the intended user flow, not a claim that arbitrary Apple firmware already boots. IPSWs contain device-specific components; the engine needs a matching guest profile and working patches for that OS build.

- The local-file path discovers iPhone and iPad profiles from `VPhoneGuestDevice`, rather than a hardcoded iPad mini guest. These installs are explicitly **experimental**.
- Product and board identity must both match. An unknown device is reported rather than silently treated as a different iPhone.
- Existing accessory installers retain their upstream availability. Detecting an Apple TV or watch archive does not enable its unfinished installer.
- Prepared guest import remains available as a development diagnostic. It is not the main user setup flow.
- No guest/model/build combination has been boot-verified in PocketVPhone yet. Keep catalog recognition, successful preparation, successful restore, and successful boot as separate results.

## Source and build

This directory is a working Monolith checkout with its Git history, license, third-party notices, and original source layout preserved. The base commit is `71944c679ffe6bffdbe11ced90e5dbe4e100adeb`. [Upstream README](docs/UPSTREAM-README.md), [licensing](docs/licensing.md), [pinned sources](upstream-lock.json).

## GitHub build

In **Actions → Build PocketVPhone IPA → Run workflow**, start a build from `main`. The workflow uses the standard `xcode-27` arm64 runner and uploads **PocketVPhone-ipa** on success. Extract `PocketVPhone.ipa` from the artifact and re-sign it with your sideloading tool.

The app and installer are built from this repository's source. Build dependencies include pinned Husk and patched StikJIT. Guest installation assets come from the matching Monolith release, verified against the SHA-256 in `upstream-lock.json`; their license files are retained. The upstream app executable is not reused. The build rejects an IPA missing guest resources.

A green build establishes compilation and packaging. JIT, guest creation and successful boot still need physical-device tests.

The physical test target is an iPad mini 7, A17 Pro, running iPadOS 27.0; the secondary target is an iPhone 15. This Linux development host can test portable Swift code and inspect firmware. Building the app requires **a Mac with Xcode 27+, xcodegen, and the upstream Husk/vphone build resources**.

On that Mac, follow the upstream dependency setup, then build from this directory:

```sh
ios/scripts/fetch_deps.sh
tools/build_ios_restore.sh
make ios-lib
HENGE_IPA_OUT="$PWD/build/PocketVPhone.ipa" ios/scripts/package_ipa.sh
```

The installer requires bundled vphone resources. Set `HUSK` and `VPHONE_RESOURCES` as described in the upstream build scripts when their source checkouts are outside the defaults. A resource-less IPA cannot create these guests. Internal Xcode target names remain `Henge`; the display name and bundle identifier are PocketVPhone's.

## Linux checks

Requires Python 3 and a Swift 6+ compiler (`SWIFTC=/path/to/swiftc` if needed). The check script also discovers an installed swiftly toolchain.

```sh
python3 tools/check.py
python3 tools/check.py --ipsw /absolute/path/to/firmware.ipsw
```

These commands compile and exercise the app's actual portable metadata/board-selection logic, optionally read one manifest from a real IPSW, and syntax-parse the changed iOS files. They do not restore a guest or modify the source IPSW. Apple SDK typechecking, signing, JIT, and on-device boot remain separate validation gates.

See [current evidence and next gates](docs/pocketvphone-progress.md). Firmware, VM disks, pairing records and signing material stay outside version control.
