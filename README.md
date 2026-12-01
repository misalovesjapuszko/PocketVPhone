# PocketVPhone

<img src="docs/icon.png" width="112" align="right" alt="PocketVPhone icon">

**Choose an IPSW → create a virtual iPhone or iPad automatically → run it locally on your iPhone or iPad.**

PocketVPhone is an **iOS/iPadOS runner**. That is the whole product: Apple's phone and tablet
firmware in a virtual device on the device in your hand. macOS, watchOS, tvOS and audioOS guests
are not part of the app's surface. People should not need a prepared VM, terminal commands, a
manually chosen cloudOS image, or a particular physical device model to start. The guest model
comes from the firmware, independently of the host. Supporting more firmware expands the same flow.

**Status — 2026-12-01:** IPSW-first app on top of Monolith `v0.3.0-beta.1`. Portable metadata
tests pass, including reading a real iPad mini IPSW. The iOS app has **not** been built or run in
this project. Universal firmware boot compatibility is not established.

## Scope

- **iPhone and iPad firmware only.** The install screen offers one path: choose an IPSW.
- The guest profile is discovered from the firmware (`VPhoneGuestDevice`), not from a hardcoded
  model. Product and board identity must both match; an unknown device is reported rather than
  silently treated as another iPhone.
- Prepared device folders remain available under the **+** menu as a development import. That is
  a diagnostic path, not the setup flow.
- No guest/model/build combination has been boot-verified in PocketVPhone yet. Keep catalog
  recognition, successful preparation, successful restore, and successful boot as separate results.

## The app flow

1. On a new installation, open **Install → Choose IPSW**.
2. PocketVPhone reads `BuildManifest.plist` to identify the OS version, exact build, model, and
   board. Renaming a file does not change its identity. Archives covering multiple distinct
   supported models offer a model picker; Wi-Fi/cellular aliases share a profile.
3. Tap **Create and Run**. The app supplies the local file to the on-device preparation, patching,
   restore, and system-installation pipeline. It selects companion cloudOS automatically using the
   upstream catalog. Additional downloads and an internet connection can still be required.
4. On completion, the app opens the new guest's session. If the final installation stages fail
   after restore, **Retry the last steps** retains the request to run the guest when complete.

The host still needs working JIT, sufficient memory and storage, and a sideloaded app. Those
requirements cannot be removed by accepting an IPSW.

## Requirements and troubleshooting

- **JIT.** The engine needs executable memory, which iOS grants only to an attached debugger.
  Open **Settings → JIT → Set up JIT** and pick a route: StikDebug, TrollStore, a jailbreak, or the
  built-in helper. Built-in JIT needs **iOS 26 or later**; pairing from Settings on the same device
  needs **iOS 27 or later**. On older systems those two rows are intentionally unavailable — use
  StikDebug or TrollStore. The JIT screen now says why a row is unavailable.
- **Pairing file.** The picker accepts any file (`public.item`), not just files the system already
  labels as property lists. Choose the `.mobiledevicepairing` file exported by your computer.
- **Choosing an IPSW.** The picker also accepts any file, then checks that it ends in `.ipsw`, so
  Files providers and external drives no longer show firmware greyed out. A file that is not an
  IPSW is rejected with a plain message before anything is read.
- **Offsets and models.** Experimental installs are marked as such. A recognized firmware does
  not yet promise a boot.
- **Choosing a current IPSW.** ZIP64 firmware is read with libzip first, so a manifest behind
  multi-gigabyte members is found without scanning the archive. If selection still fails, the
  message now names the archive reason instead of `VPhoneArchiveError error 1`.

## Appearance and icon

The UI uses one palette everywhere (`ios/Henge/Theme.swift`): a night-navy page, floating cards,
an iris-to-blue **signal** accent, and a teal live-state colour. Light and System appearances use
the same hues on a cool white page. The one primary action on each screen carries the gradient and
a soft glow.

The app icon is original geometry, drawn by `tools/make_icon.py` with Pillow — a virtual iPhone,
a play mark, and two orbit dots on the same night gradient. There are no bitmaps or image models
in the source; the script writes the PNG sizes `Info.plist` names, a 1024 px store size,
the Icon Composer layers, and `docs/icon.svg`:

```sh
python3 tools/make_icon.py
```

## Source and build

This directory is a working Monolith checkout with its Git history, license, third-party notices,
and original source layout preserved. The base commit is `71944c679ffe6bffdbe11ced90e5dbe4e100adeb`.
[Upstream README](docs/UPSTREAM-README.md), [licensing](docs/licensing.md),
[pinned sources](upstream-lock.json).

## GitHub build

In **Actions → Build PocketVPhone IPA → Run workflow**, start a build from `main`. The workflow uses
the standard `xcode-27` arm64 runner and uploads **PocketVPhone-ipa** on success. Extract
`PocketVPhone.ipa` from the artifact and re-sign it with your sideloading tool.

The app and installer are built from this repository's source. Build dependencies include pinned
Husk and patched StikJIT. Guest installation assets come from the matching Monolith release,
verified against the SHA-256 in `upstream-lock.json`; their license files are retained. The upstream
app executable is not reused. The build rejects an IPA missing guest resources.

A green build establishes compilation and packaging. JIT, guest creation and successful boot still
need physical-device tests.

The physical test target is an iPad mini 7, A17 Pro, running iPadOS 27.0; the secondary target is an
iPhone 15. This Linux development host can test portable Swift code and inspect firmware. Building
the app requires **a Mac with Xcode 27+, xcodegen, and the upstream Husk/vphone build resources**.

On that Mac, follow the upstream dependency setup, then build from this directory:

```sh
ios/scripts/fetch_deps.sh
tools/build_ios_restore.sh
make ios-lib
HENGE_IPA_OUT="$PWD/build/PocketVPhone.ipa" ios/scripts/package_ipa.sh
```

The installer requires bundled vphone resources. Set `HUSK` and `VPHONE_RESOURCES` as described in
the upstream build scripts when their source checkouts are outside the defaults. A resource-less
IPA cannot create these guests. Internal Xcode target names remain `Henge`; the display name and
bundle identifier are PocketVPhone's.

## Linux checks

Requires Python 3 and a Swift 6+ compiler (`SWIFTC=/path/to/swiftc` if needed). The check script
also discovers an installed swiftly toolchain. The icon script needs Pillow
(`python3 -m pip install pillow`).

```sh
python3 tools/check.py
python3 tools/check.py --ipsw /absolute/path/to/firmware.ipsw
python3 tools/make_icon.py
```

These commands compile and exercise the app's actual portable metadata/board-selection logic,
optionally read one manifest from a real IPSW, syntax-parse the changed iOS files, and redraw the
icon. They do not restore a guest or modify the source IPSW. Apple SDK typechecking, signing, JIT,
and on-device boot remain separate validation gates.

See [current evidence and next gates](docs/pocketvphone-progress.md). Firmware, VM disks, pairing
records and signing material stay outside version control.
