# Linux 6.6 for zeus on the HyperOS vendor: design

Date: 2026-12-10 · Status: approved

## Intent

MeizIshanDev wants to daily-drive a ColorOS 17 port on the Xiaomi 12 Pro
(`zeus`) with a 6.6 kernel instead of 5.10. The reason is future proofing: they
report that Android 18 betas have dropped 5.10 (their information, not checked
here). The HyperOS vendor stays, because swapping in an AOSP vendor risks
breaking more on the ColorOS side.

## Goals
- A 6.6 kernel for zeus, built on GitHub, not on the (slow) PC.
- It runs under the existing HyperOS vendor, `OS3.0.2.0.VLBCNXM`.
- `zeus_vrrd` works on it.
- Every build, change, test and failure is logged.
- MeizIshanDev writes every commit message.
- A tested way back to 5.10 before anything is flashed.

## Non-goals
- MIUI/HyperOS-only kernel extras (millet, migt, metis, mi_schedule and similar).
- Other devices. Public releases or support.
- ColorOS-specific kernel features (DoraCore's oplus ports). Possible later.

## Anti-goals
- "It boots" being treated as done while calls, charging, sleep or the
  fingerprint reader are broken.
- Debugging a new ROM and a new kernel at the same time.
- Private data or proprietary blobs in the repo (partition backups, vendor
  files, the `zeus_vrrd` source, serial numbers).

## What we know (checked 2026-12-10)

Phone, read over adb:
- HyperOS 4 (Android 17) on 5.10.209, vendor `OS3.0.2.0.VLBCNXM`, VNDK 31,
  slot A, bootloader unlocked, KernelSU root.
- Panel `l2_38_0c_0a`. Touch `fts`, haptics `aw8697`, speaker amps `cs35l41`,
  NFC `sn-nci`, fingerprint `goodix_fod6`, Wi-Fi `qca6490`.
- `super` is 9,126,805,504 bytes and has no `system_dlkm` partition. The fstab in
  the packaged `vendor_boot` has no `system_dlkm` entry.

Kernel source, `RisingOS-Revived-devices`, branch `rising-zeus-6.6`:
- `android_kernel_xiaomi_sm8450` (6.6.163), `-modules` and `-devicetrees`.
- Its developer ships it on zeus. Their changelog reports working deep sleep and
  says charging, display, audio and camera were carried over. That is with their
  own vendor, not HyperOS's.
- It includes a port of Xiaomi's `mi_disp`: `/dev/mi_display/disp_feature` and the
  `mi_display` sysfs nodes. Our scan found about 20 HyperOS vendor components
  that use this interface.
- Missing from that port: the `disp_count` node. `zeus_vrrd`, `libdisplaycount.so`
  and the displayfeature service use it.
- It defines all 8 of the panel's modes: 1, 10, 24, 30, 40, 60, 90 and 120 Hz.

The build recipe `android_kernel_xiaomi_sm8450-build-6.6` is not in the RisingOS
org. `cupid-development` has it (branch `lineage-24.0-6.6`).

## Approaches considered
- **A. HyperOS vendor, kernel made compatible (chosen by MeizIshanDev).** Keeps
  the ColorOS adaptation already done on this vendor. Cost: we find and fix each
  interface that changed between 5.10 and 6.6. No one was found running this
  exact combination.
- B. A 6.6-ready AOSP vendor under ColorOS. Proven on the Xiaomi 12 with a
  OnePlus 13 base, but rejected: it would break more on the OS side.
- C. Stay on 5.10. Works today and remains the fallback, but doesn't meet the goal.

Kernel source: RisingOS rather than DoraCore, because it is developed on zeus and
has the Xiaomi display interface. DoraCore's 6.6 branch does not.

## Design

### Repo: `MeizIshanDev/zeus-kernel-6.6`
Public, so standard GitHub Actions runners are free. It holds no blobs:

```
.github/workflows/build.yml   manual "Run workflow" button
sources.lock                  each source repo + exact commit
patches/<repo>/*.patch        our changes, one purpose per file
scripts/                      sync, build, pack, check
.devcontainer/                codespace for editing patches
docs/                         this design
LOG.md                        what was built, changed, tested, and the result
```

- Sources are cloned at pinned commits, then our patches are applied. This keeps
  the repo small and shows exactly what is ours. Upstream credit is in the README.
- Full builds run on Actions. Codespaces on this account have at most 32 GB of
  disk, and the existing 6.6 workflow creates a 32 GB swap file alone, so the
  codespace is only for editing and small checks.
- Workflows never commit. Claude stages changes, says what's in them, and asks
  MeizIshanDev for the message.
- KernelSU-Next stays enabled, as in the source (the phone already uses KernelSU).

### What a build produces
`boot.img`, `vendor_boot.img`, `dtbo.img`, `vendor_dlkm.img`, the build log, the
kernel config and SHA-256 sums. All four images come from one build and are only
used together.

- The workflow can't contain the phone's ramdisks (they are proprietary), so it
  outputs the kernel, dtb, dtbo and modules. A small script then packs the final
  images on the PC from the local base images. This is light work.
- **No `system_dlkm` partition.** Its modules go into `vendor_dlkm` and the
  dependency list is regenerated. `super` and the fstab keep their layout;
  `vendor_dlkm` just gets bigger (about 28 MiB to roughly 70–100 MiB).

### Making HyperOS's vendor work on 6.6
Fix things in the kernel where possible. Change a vendor file only when the kernel
can't reasonably provide the old behaviour, and list each such change in `LOG.md`.

| Area | Known difference | First move |
|---|---|---|
| Display counter | `disp_count` missing | Port it from the 5.10 `mi_disp` code |
| DSP (audio, sensors, camera) | 6.6 trees wait for `/dev/fastrpc-*`; HyperOS opens `/dev/adsprpc-smd`, `/dev/cdsprpc-smd` | Check the driver, then provide the old names |
| Secure world (fingerprint, DRM, keys) | AOSP needed a new `libminkdescriptor` for the changed `smcinvoke` interface | Compare both interfaces, add compatibility |
| `shsusrd` (network) | Crashed with the old version | Reproduce first |
| Audio, display, media, GPU, camera HALs | AOSP moved to newer ones; whether the old ones still run is unknown | Test each, fix from logs |
| `pd-mapper` | Moved into the kernel | Run only one of the two |
| SELinux | New nodes lack labels | Add rules from logged denials; final result must be enforcing |
| Boot | Async disk scanning shuffles `sdX` names | `scsi_mod.scan=sync` |

The secure-world row matters most: if Keymaster fails, `/data` can't be
decrypted. The first test must not let the phone format or upgrade data.

### `zeus_vrrd`
With `disp_count` added, the current daemon may work as it is. Test that first and
rewrite only what fails. The kickoff counter format
(`panel_kickoff_count=`) has to match.

## Order of work
Each step has to pass before the next starts.

1. **Repo and stock build.** Build the RisingOS source unchanged.
   Pass: green build, 6.6 in the image, no unresolved module symbols, every module
   our hardware needs is present.
2. **Way back.** Write and rehearse the restore steps with the 5.10 images.
   Pass: the phone boots 5.10 again after a deliberate restore.
3. **6.6 on the HyperOS 4 install already on the phone.** It has the same vendor
   version as the port, so kernel problems show up without ColorOS in the mix.
   Pass: boots and decrypts data, then the checklist below.
4. **ColorOS 17 on 5.10.** The existing port, with a known kernel.
   Pass: boots and is usable.
5. **ColorOS 17 on 6.6.** Combine 3 and 4, then `zeus_vrrd`.
   Pass: the checklist again.

Step 4 doesn't depend on 1–3, so it can happen whenever the port is ready.

### Daily-driver checklist
Calls and VoLTE, SMS, mobile data, Wi-Fi, Bluetooth audio, GPS, NFC, fingerprint
(screen on and off), auto-brightness, all refresh rates, always-on display, every
camera, video recording, speakers and mics, haptics, wired and wireless charging
at normal speed, USB, DRM video, deep sleep overnight, 24 hours without a random
reboot, SELinux enforcing.

## Way back
- Every partition except `super` and `userdata` is backed up off the phone and
  checked by SHA-256. A `super` image is kept separately.
- Recovery on zeus boots with the kernel from `boot`, so a bad 6.6 kernel can take
  recovery down too. The restore order is therefore: bootloader fastboot first
  (`boot`, `vendor_boot`, `dtbo` back to 5.10), then recovery or fastbootd for
  `vendor_dlkm`. To be proven in step 2.
- `persist`, `modemst1/2`, `fsg` and `fsc` are never flashed as part of testing.
- Each flash is confirmed with MeizIshanDev first, and the target is checked to be
  zeus.

## Risks
- Nobody was found running 6.6 under a HyperOS 3 vendor built for 5.10. Camera,
  secure world or audio could take long to fix, or need a newer vendor file.
- The RisingOS branch moves. Pinned commits protect us; updates are deliberate.
- No date is promised. 6.6 may not be daily-driver ready in December.

## My calls (correct any)
- Repo name and public visibility.
- Patches on pinned sources, instead of forking three large repos.
- `system_dlkm` folded into `vendor_dlkm`.
- KernelSU-Next kept.
- Testing on HyperOS 4 before ColorOS.

## Left to the builder
- Exact runner setup, caching and disk clean-up.
- Script languages and layout.
- How each compatibility fix is implemented.
