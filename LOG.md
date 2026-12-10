# Log

Newest first. Every build, change, test and failure goes here.

## 2026-12-11: sleep doesn't work yet, cause found
- Tested on HyperOS 4 with the build 3 test images, screen off and USB unplugged. 26
  suspend attempts, 0 successes.
- 20 of the 26 were cancelled by `epoll_health@2.1-serv_file:NETLINK`, the battery service
  waking up for a uevent. The others were Wi-Fi being busy or other wake sources.
- A temporary kernel trace showed where the uevent comes from: the UFS storage reports
  "power on or reset" as it goes to sleep, and the SCSI layer announces that. In all 7
  traced attempts that this blocked, the battery service woke within 0.4 ms of it.
- Fix: `kernel/0003-ufs-suspend` doesn't send the event for storage that resets as a normal
  part of sleeping. It compiles. Not built or booted yet.
- Not checked: whether 5.10 sends the same event, and how well 5.10 sleeps on this phone.
- `minetd` and `millet_monitor` keep restarting every few seconds, because kernel features
  they need are missing. That uses some power while the phone is awake.

## 2026-12-11: build 3 with the empty-slot fix boots on HyperOS 4
- Same images as build 3 except one byte in `frpc-adsprpc.ko`. Booted in 39 s (build 2
  took 59 s), slot marked successful, no kernel crash in the first minute.
- Sensors: 83, the same as on 5.10. `/dev/adsprpc-smd` exists with the right SELinux labels,
  and the DSP programs connect and no longer retry nonstop.
- Touch: the driver switched THP off by itself, and the chip's nonstop interrupts are gone.
  It left the chip's firmware alone, since the version matched.
- Wi-Fi connected, 8 camera devices listed, all four remote processors running.
- **Tried by hand:** touch (also after screen off and on), flashlight, speaker, mic, all
  cameras, auto-rotate, auto-brightness and vibration work. Fingerprint doesn't.
- Fingerprint cause: HyperOS's `mfp-daemon` waits on `touch_dev/fod_press_status`. The 6.6
  touch drivers never report a press there while the screen is on.
- Also found: HyperOS sends touch settings to `/dev/xiaomi-touch` as screen, setting, value,
  with Xiaomi's numbering (fingerprint 10, single tap 11, double tap 14, pocket 17). The
  6.6 driver reads setting, value, so every setting turns into "single tap". That should
  also break double-tap-to-wake and screen-off fingerprint. Confirmed by hand: double
  tap to wake and single tap are broken.
- Fix written: `kernel/0002-touch-hyperos`. Both touch drivers compile. Not booted yet.
- Sleep is broken, see the entry above.

## 2026-12-11: build 3 on HyperOS 4: boot loop, cause found
- Flashed all four images to slot A. It restarted about 3 seconds into each boot, at the
  Mi logo. Put 5.10 back; all four partitions match.
- The boot logger and `minidump` both caught it: a NULL pointer crash in
  `qcom_register_ssr_notifier`, called while `frpc_adsprpc` loads.
- Cause: the older DSP driver has five DSP slots and this chip has four. It asks for
  restart notices for the empty slot too, and 6.6 crashes on the missing name.
- Fix: `modules/0003-fastrpc-hyperos` now skips empty slots. It compiles; not in a full
  build yet. Made quick test images from build 3, with the same loop stopped at four by
  changing one byte in `frpc-adsprpc.ko`. Not flashed yet.

## 2026-12-11: build 3, with the Wi-Fi, touch and DSP fixes: passed
- Run: https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/48630474747 (46 minutes)
- All six patches applied. `check_payload.py` found no problems.
- Read back from the build: `frpc-adsprpc.ko` is the older driver, the zeus `dtbo` entry
  has the `l2` touch firmware and `fts,support-thp-fw`, and both Waipio device trees have
  the 19 old-style context banks.
- The flashable images were made, read back and checked. Not flashed yet.

## 2026-12-11: fixes for touch and the DSP link (not built or booted yet)
- **Tested by hand on 6.6:** touch, sound, microphone and flashlight don't work. Wi-Fi and
  the buttons do.
- Touch cause: the touch chip runs HyperOS's firmware, which starts in THP mode and sends
  raw frames. Our driver doesn't pass those on, so it only saw empty events, about 3,300
  interrupts a second. Sending the driver's own "THP off" commands by hand stopped that,
  and touch worked until the screen went off. Fix: `devicetrees/0002-zeus-touch`.
- Flashlight cause: the camera service crashes in `libSNPE` while checking whether the DSP
  is available. Sensors have the same missing DSP link. Sound probably does too: the audio
  helper can't connect, and the audio DSP crashed once, 565 s after boot.
- Fix: `modules/0003-fastrpc-hyperos` brings back the older fastrpc driver, and
  `devicetrees/0001-fastrpc-nodes` describes the DSPs the way it expects.
- Checked on the PC: the driver compiles against the pinned 6.6 source, all 154 kernel
  functions it needs exist in build 2, and the device trees compile with the same 19
  context banks as 5.10. All patches apply to the pinned sources.
- Put 5.10 back; all four partitions match. On 5.10 Android lists 83 sensors.

## 2026-12-11: 6.6 boots on HyperOS 4 (build 2 + Wi-Fi fix)
- Flashed build 2 again, with `cnss2.ko` edited by hand to do what
  `patches/modules/0002-wifi-firmware-path.patch` does. The patch itself isn't built yet.
- Android finished starting 59 s after the reboot. The slot is marked successful.
  Watched for about 3 minutes: no restart, no kernel oops.
- Seen working over adb: Wi-Fi (connected), Bluetooth on, display at 120 Hz, all four
  remote processors running, sound card and GPU present, 8 camera devices listed,
  `disp_count` readable by HyperOS.
- Not tried by hand yet: touch, sound, calls, camera, fingerprint, NFC, GPS, sleep. No SIM in.
- **Broken: sensors.** Android lists 2 (proximity and touch). Cause: our DSP driver
  (`dsp-kernel/dsp/fastrpc.c`) creates `/dev/fastrpc-*` and has new ioctls. HyperOS's
  `libadsprpc.so` opens `/dev/adsprpc-smd` and the like. `sscrpcd`, `adsprpcd` and
  `audioadsprpcd` all fail and retry nonstop; `sscrpcd` alone used 18% of a core.
  A rename isn't enough, because the commands differ as well.
- Plan: port the older `adsprpc.c` driver. LineageOS `android_kernel_oneplus_sm8650-modules`
  (Linux 6.1) still has it. Its device tree needs have not been checked.
- Minor: `minetd` restarts every 5 s, because its netlink family isn't in this kernel.
  `rmnet_shs` is still refused with permission denied.
- `phone/bootlog.sh` was tested for 10 s on 5.10: its log was on disk, and the rest of
  `logdump` was unchanged.

## 2026-12-10: first 6.6 boot on HyperOS 4 (build 2): boot loop, cause found
- Flashed build 2's `vendor_dlkm`, `boot`, `vendor_boot` and `dtbo` to slot A. It stuck at
  the Mi logo and restarted, over and over. No USB.
- The boot logger worked: 7 boots read back. All 7 crash dumps in `minidump` end with
  `Kernel panic: subsys-restart: Resetting the SoC wlan crashed`.
- Cause: the Wi-Fi driver asks for `qca6490/amss20.bin`, but HyperOS has `amss20.bin`
  with no folder. The 5.10 driver falls back to that path. The 6.6 driver only builds
  the fallback for kernels older than 6.2, and a failed Wi-Fi start panics the phone.
- Fix: `patches/modules/0002-wifi-firmware-path.patch`. Not built or booted yet.
- It got a long way first: `/data` mounted, KernelSU ran and vendor services started.
- The Android log was missing because HyperOS rolls `/data` back when a boot fails.
  `phone/bootlog.sh` now writes to `logdump` instead (128 to 256 MiB).
- Also seen, not fatal: `rmnet_shs` refused to load (permission denied), and no
  `can-raw`, `can-gw`, `can-bcm` or `sla` modules.
- Restored 5.10 as in `docs/restore.md`. It booted, and all four partitions match. Slot A
  had been marked unbootable after the loop; it is marked good again.

## 2026-12-10: build 2, boot logger and disp_count: passed
- Run: https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/48556510667 (51 minutes)
- Version `6.6.163-android15-8-ge53c60921b0f-4k`. The hash is a temporary commit made
  during the build: the pinned source plus our patches. It isn't in any public repo.
- `check_payload.py` found no problems. Same kernel config, device trees and module
  names as build 1. The logger is in the kernel and `disp_count` is in `msm_drm`.
- Flashable images made and read back. The kernel command line has `zeus_log=1`.
- Not flashed or booted.

| File | SHA-256 |
|---|---|
| `Image` | `5ab74b449c2d2e7a1757d0fbf4dad71a9be8c36e1058fc87ff26b13618ceb3ab` |
| `dtb` | `959af4d5bf4ca71988a2b00719e4da876f59c723a93f1dd08080a2d93b33a96f` |
| `dtbo.img` | `71e9ee29697f0060dd288b350de7bcb614ca08674417f87bac933cf7c393bb53` |

## 2026-12-10: changes for build 2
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
  applying the patches to the pinned source.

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
