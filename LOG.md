# Log

Newest first. Every build, change, test and failure goes here.

## 2026-12-10: changes for build 2 (not built yet)
- Boot log (`zeus-log` patch): saves the kernel log to the `logdump` partition
  about four times a second, so a boot that hangs can be read back on 5.10 with
  `scripts/read_log.py`. On only with `zeus_log=1`, which `make_images.py` adds.
  It misses anything before the storage driver loads.
  - Uses only the second half of `logdump`, which is blank on the test phone. The first
    half holds an older archive. It won't write over anything it didn't write itself.
  - Needed because pstore was empty after a reboot: this phone does a hard reset.
  - Panics may also be in `minidump`, according to the zeus test report in the
    devicetrees source.
- `phone/bootlog.sh`: saves Android's log from early boot. USB debugging isn't
  available until the phone is unlocked. Not installed or tested yet.
- `disp_count`: same fields and order as the phone's 5.10 kernel. Only the frame count
  and uptime are counted; the other values are kept as written.
- Name: left as it is. To be picked once the kernel boots.
- No log on the screen: the panel needs the display driver to refresh it, so nothing
  can be shown before that loads, and Android takes over the screen after.
- Checked by running both new files on the PC with stand-in kernel functions, and by
  applying the patches to the pinned source. Not compiled for the phone yet.

## 2026-12-10: restore to 5.10 rehearsed: passed
- Flashed the phone's own 5.10 `boot`, `vendor_boot` and `dtbo` from the bootloader,
  then `vendor_dlkm` from fastbootd, all on slot A. HyperOS 4 booted, and all four
  partitions still matched their checksums.
- AVB isn't enabled for `vendor_dlkm` in the fstab, and the bootloader is unlocked, so
  `vbmeta` was left alone.
- `/data` isn't encrypted on this install, so a Keymaster failure on 6.6 shouldn't
  block it. An encrypted install would still carry that risk.
- 6.6 still not flashed or booted.

## 2026-12-10: flashable images from build 1
- Added `scripts/make_images.py`. It makes `boot`, `vendor_boot`, `dtbo` and
  `vendor_dlkm` from a build and the phone's own boot files. Runs on the PC in WSL.
- `boot`: only the kernel changes; the phone's ramdisk is kept as it is.
- `vendor_boot`: new device tree and modules. Recovery uses this ramdisk too, so it
  also gets recovery's 241 modules. Added `scsi_mod.scan=sync` to the command line.
- `vendor_dlkm`: erofs, all modules of the build, the phone's own `build.prop`.
- Sizes: 42.4, 10.7, 2.6 and 33.8 MiB. All four were read back and checked.
- The phone's blocklist skips `llcc_perfmon`, a performance counter. Harmless.
- The test phone's `boot`, `vendor_boot`, `dtbo` and `vbmeta` are the same files as in
  the ColorOS 16 port, so one set of images should suit HyperOS and ColorOS.
- Wrote `docs/restore.md`. Not rehearsed yet.
- First test will be 6.6 on HyperOS 4, with build 1 and without `disp_count`.
- Not flashed or booted.

## 2026-12-10: build 1, unmodified source: passed
- Run: https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/48481283799 (54 minutes)
- Linux 6.6.163 from the commits in `sources.lock`, no patches. KernelSU and SUSFS are
  on in the source.
- `check_payload.py` found no problems: 89 modules for `vendor_boot`, 454 for
  `vendor_dlkm`, all from the same build as the kernel.
- Device tree: the zeus overlay covers the test phone's chip and board IDs
  (msm-id 0x1c9 v2, board-id 0x10008). The stock `dtbo` has three zeus overlays and
  this build has one. It leaves out chip IDs 0x1e2 and 0x228, which this phone isn't.
- Peak use on the runner: about 10.5 GB RAM, 89 GB of disk still free.
- `disp_count`: not in the 5.10 trees we checked for zeus. A GPL version exists in
  Xiaomi sm8350 kernels (`mi_dsi_panel_count.c`), which we can port.
- Not flashed or booted.

| File | SHA-256 |
|---|---|
| `Image` | `7f9f73f002da5db4df830ef22732e646fcf3ccec3b12e2a63901eada0989faed` |
| `dtb` | `959af4d5bf4ca71988a2b00719e4da876f59c723a93f1dd08080a2d93b33a96f` |
| `dtbo.img` | `71e9ee29697f0060dd288b350de7bcb614ca08674417f87bac933cf7c393bb53` |

## 2026-12-10: project set up
- Chose the sources: RisingOS Revived's `rising-zeus-6.6` (Linux 6.6.163). It is
  developed on zeus and already has Xiaomi's `mi_disp` display interface, which the
  HyperOS vendor needs.
- Considered DoraCore's `Rebase-6.6` first. It supports zeus but has no `mi_disp`.
- Decided to keep the HyperOS vendor rather than use an AOSP one.
- Known gap: the source has no `disp_count` node. To be added after the first
  unmodified build.
- The phone has no `system_dlkm` partition, so those modules go into `vendor_dlkm`.
- Nothing flashed.
