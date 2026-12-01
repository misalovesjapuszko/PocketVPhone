# PocketVPhone progress — 2026-12-02

The product target is an IPSW-first app that creates and runs **iOS/iPadOS** guests locally on iPhone/iPad. macOS, watchOS, tvOS and audioOS are outside the product surface. The earlier prepared-guest milestone is retained only as a diagnostic route. Its exporter was inspected and its native sparse packer compiled, but no Linux guest exporter was added.

## Implemented source

| Area | Behavior |
| --- | --- |
| `ios/Henge/IPSWImportView.swift` | Files picker, background manifest inspection, model selection, automatic companion selection, and Create and Run |
| `ios/Henge/IPSWMetadata.swift` | Portable manifest validation and board matching, including alias deduplication |
| `ios/Henge/DeviceInstaller.swift` | Reuses the existing pipeline with a local IPSW; retains Files-provider access throughout installation; supports iPhone/iPad profiles and resuming their final stages |
| `ios/Henge/HengeApp.swift` | New installations open Install; completed local-file installs open their guest session |
| `ios/Henge/InstallView.swift` | IPSW is the only installation path; macOS and accessory catalogs are not surfaced |
| `ios/Henge/Info.plist`, `ios/project.yml` | PocketVPhone display name and app/helper bundle identifiers |
| `ios/Henge/Theme.swift` | Night-navy palette, iris/blue signal gradient, teal live state |
| `tools/make_icon.py` | Original geometric icon; writes flat sizes, Icon Composer layers and SVG |

The new path invokes upstream `MonolithFirmwareCommands` with the selected source's local path, a detected `--device`, and the upstream catalog's companion cloudOS. It does not shell out to Linux or use the user's running Linux restore. It uses the engine's standard phone/tablet patch preset and 4096 MB requested guest memory; actual allocation remains subject to upstream host memory limits. That setting has not been validated on either physical target.

## Verified locally

- Source base: Monolith tag `v0.3.0-beta.1`, commit `71944c679ffe6bffdbe11ced90e5dbe4e100adeb`; original history and notices retained.
- Compiled the actual app metadata source with installed Swift 6.4.1 on x86-64 CachyOS.
- 19 checks passed: XML/binary property lists, exact build, product preservation, board case normalization, model deduplication, multiple distinct models, mismatched board, unknown profiles, required fields, empty fields, and malformed plist data.
- Read the existing local `iPad16,1,iPad16,2_27.0_24A5355q_Restore.ipsw` without extracting firmware. Result: version `27.0`, build `24A5355q`, products `iPad16,1` and `iPad16,2`, boards `j410ap` and `j411ap`.
- All iOS Swift files pass Swift frontend syntax parsing. This is **not Apple SDK typechecking**.
- File pickers use `public.item` with explicit extension validation, so `.ipsw` and `.mobiledevicepairing` files from Files providers are selectable.
- The JIT walkthrough names the built-in helper's availability reason (iOS 26+ helper, iOS 27+ on-device pairing) instead of leaving rows unexplained.
- The sparse packer built from unmodified upstream C on Linux with `_GNU_SOURCE` and 64-bit file offsets. No guest-image round trip or imported guest boot was performed.

## Current external guest

An experimental iPad mini guest is being created separately under `work/devices/ipad-mini-27-beta` in a different local workspace.

At inspection, `.create-state` recorded `sanity`, `bundle`, `firmware`, `gpu-driver`, `prepare`, and `patch`. It did not record restore completion or a successful boot. The user-provided first restore log was interrupted while waiting for restore mode; the second excerpt ended while sending its restore ramdisk. Neither excerpt establishes why the restore stopped or whether the current attempt will complete.

No process was stopped, no restore restarted, and no existing VM file was changed by PocketVPhone work. That experimental firmware is not a universal compatibility baseline.

## Next validation gates

1. Build on a Mac with Xcode and full upstream guest resources. Fix Apple SDK/type/link diagnostics before treating the IPA as usable.
2. On the iPad mini 7, sideload PocketVPhone and establish working JIT. Test local and Files-provider IPSWs, picker cancellation/errors, and new-install navigation.
3. Complete one catalog pairing through the new on-device local-file path. Log preparation, patch, restore and system-install results independently. Verify failed final stages can resume and still open the guest after completion.
4. Reach the lock screen on two separate cold starts. Record host OS/build, app revision, guest model/build, actual guest RAM, boot time, display output, and serial output. Then test touch.
5. Add model/build compatibility evidence incrementally. A recognized manifest or an automatically selected companion is not proof of working firmware patches or a boot.

The iOS build, signing/JIT path, Files-provider lifecycle, restore, resume, auto-launch and physical-device boot have not been executed in this Linux session. No IPA was produced.

## GitHub build setup

The new manual GitHub Actions workflow builds on the standard `xcode-27` arm64 runner. It pins Husk, rebuilds upstream's StikJIT high-address fix, includes verified guest installation resources from Monolith's matching release, builds the app from this checkout, validates the IPA contents, and uploads an artifact. Its token has read-only repository permission. A workflow failure is not considered a completed build.

## Source findings

- [Monolith release](https://github.com/MakrSas/Monolith/releases/tag/v0.3.0-beta.1) documents prepared iPhone guest transfers while in-app iPhone creation remains unfinished.
- Upstream `DeviceInstaller.swift` already performs preparation, boot-chain patching, restore through Monolith's engine and system installation on the host device. Its UI gates iPhone installation as not yet available; this project's local-file path exposes phone/tablet profiles explicitly as experimental.
- Upstream `VPhoneGuestDevice` supplies model, board and display metadata; `VPhoneFirmwareCatalog.recommendedCloudOS` supplies companion choices. PocketVPhone reuses these rather than introducing a second firmware catalog.
- The [Linux creation guide](https://github.com/YahiaAngelo/vphone-linux/blob/5c4e0ec33c0189ee10d484d965848b3b9d37e39f/docs/CREATE-ON-LINUX.md) describes another route to a prepared guest. That route is useful for engine diagnostics, and is separate from the intended end-user setup.
