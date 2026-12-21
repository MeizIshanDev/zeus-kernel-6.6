# Log

Newest first. Every build, change, test and failure goes here.

## 2026-12-21: battery scope log, ROM-side fixes
- `kernel/0007-quiet-battery-scope-log`: "BATTERY_CHG: get_property_id: No property
  id for property 66 in psy battery" (and usb), about every 2.4 s. Property 66 is
  `POWER_SUPPLY_PROP_SCOPE`. The touch driver (`fts_power_supply_work`) checks
  the charging state on every power supply change through
  `power_supply_is_system_supplied()`, which asks every supply for its scope. The
  ADSP has no scope property and the core takes a missing one as normal, so the
  battery driver no longer logs it. Other missing properties still print.
- From the ROM side: the `virtualtlcbuff` poll stopped once OneTrace was switched
  off (now on the ROM's removal list). Double tap to wake works after zeulumend
  was changed to send its set requests with ioctl nr 0, as the kernel expects. It
  doesn't work during AOD on the test phone, because the dead panel's ESD resets
  put the touch chip back into normal mode.
- Deleted the OnePlus source clones in WSL (`~/z66/opsrc`).

## 2026-12-21: build 16 passed (display mode log), not flashed
- Run 50688284810. `modules/0006-quiet-dsi-mode-log` applied, "Payload is complete."
  Kernel `6.6.163-android15-8-g2842adb25b87-Natsuki-r1` (same source as build 15;
  only the display module changed). `msm_drm.ko` no longer has the
  "mdp_transfer_time=" line.
- Images in `images/build-16-cos`, checksums OK, read back: kernel and ramdisk OK,
  242 modules, `blocklist camera`. Flash all four as for build 15.

## 2026-12-21: virtualtlcbuff poll, display mode log, deep sleep check
- `virtualtlcbuff` (the performance HAL's `storage_feature: open
  /sys/devices/platform/soc/112b0000.ufshci//virtualtlcbuff fail`, every 5 s):
  - `112b0000.ufshci` is the UFS host of MediaTek chips. zeus's is `1d84000.ufshc`,
    so this path can't exist here.
  - The HAL only opens what it's asked for. The binder log shows one caller,
    `com.oplus.onetrace` (OneTrace, ColorOS's background tracer), and its code has
    the whole path as a fixed string, next to MediaTek's GPU path and kgsl's.
    `liboplus_servers.so` (system_server) also has fixed UFS paths, for MediaTek
    and `4804000.ufshc`, but not zeus's.
  - Not caused by `/proc/devinfo`: with `oplus_devinfo` unloaded and OneTrace
    restarted the poll went on, every 5 s. It starts when OneTrace starts, which
    this boot was 9 minutes after boot. The port log saw no poll on build 13;
    whether OneTrace had started then isn't known.
  - Not in OnePlus's published kernel sources: none of the UFS files of the
    mt6989, mt6991 and mt6993 trees (kernel and modules) or the sm8650 modules have
    it. So there's no format to follow, and making a MediaTek path on a Qualcomm
    phone would be a fake. Left to the ROM side (OneTrace).
- `modules/0006-quiet-dsi-mode-log`: `dsi_display_set_mode`'s "mdp_transfer_time=...,
  fps=..." line is now a debug message (1,416 lines in the first 25 min of build 15,
  one per refresh rate change). Applies after 0001-0005 (0001 also changes that
  file). DRM debug messages are compiled out in this kernel (no
  `CONFIG_DRM_DEBUG_PRINT`), so the line is gone from `msm_drm.ko` (checked in
  build 16).
- Deep sleep: no answer from these boots, because none of them was off the cable.
  - All 10 ColorOS boots in the boot log ring (112 to 121) had USB in the whole
    time (the `USB_STATE=DISCONNECTED` lines are the gadget being set up again; it
    comes back within a second). USB holds `a600000.ssusb` from boot and Android's
    "stay awake" is on (`stay_on_while_plugged_in` 2), so there were 0 suspend
    attempts. A deep sleep counter in an app reads 0 like that on any phone.
  - What can be seen: suspend itself works (build 8: 13 sleeps in 9 min; boot 111:
    71 sleeps, woken by modem and ADSP messages). Modem, ADSP, CDSP and sensors
    reach their own sleep. The kernel side is set up right: `sleep_disabled` 0
    (vendor init writes it), both cluster states allowed, s2idle. CXSD, AOSD, DDR,
    APSS and the cluster's deepest state are all 0 on USB, as expected.
  - Not the cause: storage level 3 (the cap from `kernel/0004`) still turns the UFS
    supply off in sleep; level 5 only saves a little more. The boot logger's
    thread is frozen during sleep, so it can't wake the phone.
  - New `phone/deepsleep.sh`: watches an unplugged session without changing how
    the phone sleeps. Once a minute it notes suspends, CXSD/AOSD/DDR/APSS counts
    and time, the cluster's deepest state, battery and the top wakeup sources, to
    `/data/local/tmp/deepsleep.log` and the kernel log (the boot logger keeps it).
    It turns on Qualcomm's `sys_pm_vx` check, which names the block that kept the
    chip up ("DRV: ... has blocked power collapse"). `sh deepsleep.sh once` prints
    the counters now. Checked on the phone (syntax and `once` only).

## 2026-12-21: build 15 flashed: touch log spam gone
- Run 50655218907. `patches/kernel/0006` applied (with the `fts.h` change),
  "Payload is complete." Kernel `6.6.163-android15-8-g2842adb25b87-Natsuki-r1`.
  Images in `images/build-15-cos`, checksums OK.
- Flashed the same way as build 14 (MIUI fastbootd on slot b, `_a` partitions,
  slot A active, `misc` cleared). Booted in 58 s.
- dmesg after boot: no "Received fps change", "Notification type", "Interrupt
  Enabled/Disabled" or "tag mismatch" lines (build 14: 256 touch lines). What
  the touch driver still prints is one line per event: screen on/off, sense
  on/off, resets, charger state. `/proc/devinfo/ufs` still works. No Unknown
  symbol, BUG or Oops.

## 2026-12-20: build 14 flashed on ColorOS
- Run 50647737473. All patches applied, `copied 1 of our own sources to local/`,
  "Payload is complete." Kernel `6.6.163-android15-8-g268cffd90c3b-Natsuki-r1`.
  Images in `images/build-14-cos`, checksums OK.
- Flashed to slot A from MIUI fastbootd (on slot b): `vendor_dlkm_a`, `boot_a`,
  `vendor_boot_a`, `dtbo_a`; then slot A active, `misc` cleared from the
  bootloader. Booted in 69 s.
- All six OPLUS modules loaded. `/proc/devinfo/ufs`, `ufs_version` and
  `ufsplus_status` show the Samsung UFS (product name, firmware 0700, TW on).
  `snapshot_control` (0) and `snapshot_hashid` (empty, no GPU fault yet) exist.
  No "tag mismatch" lines.
- The touch driver still printed its fps lines: `fts.h` defines `DEBUG`, which
  makes it print every debug line. `patches/kernel/0006` now removes that define
  too. Not built yet.

## 2026-12-20: fastbootd drops off USB: TWRP, not the kernel
- The test phone's display panel no longer responds (ESD reports PANEL_DEAD).
  Since then fastbootd drops off USB every 10-20 s, with our boot images and with
  stock COS16 ones.
- `recovery_a` is a TWRP build for zeus (2024-12-13) with no kernel of its own: it
  runs the kernel in `boot_a`. `recovery_b` is stock HyperOS recovery.
- In plain TWRP the phone stays up and adb stays connected, but TWRP's
  `recovery` process crashes (SIGSEGV) 0.15 s after every start, right after
  `drmModeSetCrtc failed ret=-22` / `Failed to drmModePageFlip`, and init restarts
  it every 5 s. In fastbootd mode each restart sets USB up again.
- With TWRP stopped by hand and fastbootd started (`stop recovery`,
  `setprop sys.usb.config fastboot`), it still dropped for about 90 s: TWRP's
  `init.recovery.usb.rc` and the ramdisk's `init.rc` both handle "fastboot ready",
  and TWRP's removes and re-adds the USB function each time, which unbinds the
  gadget and makes fastbootd start over. Then it settled.
- No kernel change needed. Both recovery images are backed up outside the repo.
- Stock MIUI recovery's fastbootd (`recovery_b`, entered on slot b) stayed
  connected for 3+ minutes with no drops, and sees the logical partitions of both
  slots (`vendor_dlkm_a`, `system_a`, `system_b`).

## 2026-12-20: ColorOS requests: /proc/devinfo, GPU snapshot files, log spam
- `/proc/devinfo/ufs`: ColorOS's odm performance HAL reads it, and its storage
  service throws on every screen on/off without it. On OnePlus phones OnePlus's
  `device_info` driver makes `/proc/devinfo` and their UFS module
  (`ufs-oplus-dbg.c`) adds `ufs` (product name + vendor), `ufs_version`
  (firmware revision + vendor) and `ufsplus_status`. Their `device_info.c` needs
  OnePlus's project module, board GPIOs and bootloader DDR data, none of which
  zeus has, so `oplus/src/oplus_devinfo.c` is our own module that makes those
  three files in OnePlus's format from the UFS device the kernel already found.
  No `ddr` or `emmc` (OnePlus gets DDR from its own bootloader; UFS phones have
  no `emmc` file). Compiled locally: all 10 symbols are on the export lists.
  `sync.sh` copies `oplus/src` to `local/` in the OPLUS checkout.
- GPU: ColorOS's atlasservice polls
  `/sys/class/kgsl/kgsl-3d0/snapshot/snapshot_control` and `snapshot_hashid`
  every second. `patches/modules/0005` adds them as OnePlus's kgsl has them
  (`CONFIG_OPLUS_GPU_MINIDUMP` in the OnePlus 13 source), without OnePlus's
  `minidump_test` file, which triggers GPU faults on purpose.
  `kgsl_snapshot.c` compiled locally with no warnings.
- Log spam: "tag mismatch entry->tag:0 tag:1" comes from Qualcomm's
  `panel_event_notifier.c`, which logs an error for every client slot not
  listening to that panel (mostly empty slots) on each display event, here
  refresh rate changes. The touch driver logged 5 lines per change at the
  default level. `patches/kernel/0006` makes both debug-only. Errors and the
  screen on/off lines still print.
- Not built yet.

## 2026-12-15: build 13 passed (dual Wi-Fi SLA module)
- Run 49583170460. Both OPLUS patches applied (0001, 0002-sla-uid-without-make-kuid).
  `oplus_connectivity_sla` built with no compiler warnings.
- `oplus_connectivity_sla.ko` vermagic `6.6.163-android15-8-g3a24e0121b2c-Natsuki-r1`,
  no module dependencies. "Payload is complete."
- ColorOS images in `images/build-13-cos`: checksums OK; `vendor_dlkm`
  `modules.load` ends with `oplus_connectivity_sla`, and `modules.dep` lists it.

## 2026-12-15: dual Wi-Fi (SLA) module added
- ColorOS 17's dual Wi-Fi needs the generic netlink family `oplus_sla`:
  `oplus-wifi-service.jar` (OplusWifiNetlinkManager) looks it up by name and sends
  commands 2, 3, 4, 5, 13, 15 and 22. Natsuki r1 had nothing for it. The Wi-Fi
  driver side already works (wlan0 and wlan1 both connect).
- Source: `vendor/oplus/kernel/wifi/oplus_connectivity_sla` from the OnePlus 13
  commit we already pin (`b_16.0.0`, 16.0.9.401). OnePlus hasn't published
  ColorOS 17 source. The file is identical on the newest branches (13, 13T,
  Ace 6). The OnePlus 12 `b_16.0.0` version lacks command 21/22 (download app list
  and weight), which the jar sends, so it's the OnePlus 13 one.
- Commands arrive as the type of the first attribute of genl command DOWNLINK.
  Also adds IPv4 netfilter hooks (LOCAL_OUT, LOCAL_IN) and
  `/proc/sys/net/oplus_sla/`.
- Compiled locally against the configured kernel tree: no warnings.
  `make_kuid` isn't in any `android/abi_gki_aarch64*` list (exports are
  trimmed), so `patches/oplus/0002` uses `KUIDT_INIT()` (same value in the
  initial user namespace). All 25 remaining symbols are on the lists.
- Added to `oplus/paths.txt`, `oplus/BUILD.bazel`, `oplus/modules.load`,
  `scripts/required_modules.txt`, and the build patch (regenerated).

## 2026-12-15: heat and speed baseline on build 12 (ColorOS)
- Idle on the home screen, off the charger, full brightness: battery draws about
  1.2 A (about 5 W), CPU about 50 C.
  - `com.coloros.assistantscreen` renders about 65 fps nonstop; SurfaceFlinger at
    96% of a core. Display pinned at 120 Hz (min 120, max 120). ROM side.
- Two thermal and performance stacks run at once: Xiaomi's (`mi_thermald`,
  miperf, QTI perf-hal) and ColorOS's (horae, OPLUS performance service,
  poweropt). `mi_thermald` scene `sconfig` = -1 (nothing tells it the scene).
- CPU max frequencies are capped from userspace even at idle (kernel limits:
  msm_performance and thermal cooling devices are open):
  - idle: 1075 / 1766-1881 / 1401-1958 MHz of 1785 / 2496 / 2995
  - 8-thread load for 90 s: caps stayed about the same (960-1075 / 1766-1881 /
    1286-1401), CPU 92 C peak, battery 42 to 44 C, 1.6-1.9 A.
- cpu7 (prime) stayed at 806 MHz under load. Explained, not a kernel bug:
  - WALT trace `waltgov_next_freq` cpu=7: `thermal_isolated=1`, freq 0. WALT holds
    a thermally paused core at its lowest frequency.
  - The pause comes from cooling device `pause-cpu7` (thermal_pause), which no
    kernel thermal zone binds. `mi_thermald` writes it: its live config
    (`/data/vendor/thermal/decrypt.txt`) has `[MONITOR-CCC-40]`: VIRTUAL-SENSOR0
    (estimated skin temperature from quiet, PA, wifi, CPU and battery
    thermistors) >= 40 C pauses cpu7, < 38 C resumes it.
  - The same virtual sensor drives the CPU frequency caps (`SS-CPU0/4/7` in
    `thermal.dump`). This is stock Xiaomi behaviour; the phone sits near 40 C
    because of the ROM-side idle drain above.

## 2026-12-15: charging checked on build 12: PD/PPS works, bypass works
- 33 W Xiaomi charger at 100% battery: `usb` type `USB_PD`, usb_type `[PD_PPS]`,
  8.9 V x 1.06 A (about 9.4 W), battery charging at about 1 A. The kernel isn't
  stuck at 5 V; the "5 W" ColorOS shows is likely its own estimate.
- Full fast-charge speed (charge pumps, about 11 V) still to check at 30-50%.
- Bypass: `echo 0 > /sys/class/qcom-battery/charging_enabled` drops the charger to
  4.7 V, battery current about 0, phone runs from the charger (0.7-1 A in).
  `echo 1` turns charging back on. Resets on reboot.
- ColorOS's own bypass toggle can't use it (it expects OnePlus's charging stack).
  Left for later.

## 2026-12-15: haptics checked on build 12: ROM side, no kernel change
- Chip: AW8697 (reg 0x00 = 0x97) on `16-005a`, Xiaomi's `aw8697_haptic` driver.
  Effects play through `/dev/input/event8`.
- ColorOS's `vendor.oplus.hardware.vibrator-service` expects the OnePlus driver
  (`/dev/awinic_haptic`, `/sys/class/leds/vibrator/*`) and sends OnePlus effect IDs.
  Some map to wave files zeus doesn't have (`crawl_RTP.bin`, `scene_getshot_RTP.bin`,
  `keyboard_linear_up_rtp.bin`, `aw8697_rtp_1.bin`), so those effects are silent.
- On 6.6 the bus is i2c-16 (5.10: i2c-3), so the port's rc path for `custom_wave`
  misses. Stable path: `/sys/bus/i2c/devices/16-005a/custom_wave`.
- The OnePlus 13 `oplus_haptic` driver doesn't support AW8697 (0x97 is defined
  but never matched), so a kernel port would mean bringing chip code from an older
  source. Not worth it while the ROM side can be fixed.

## 2026-12-14: build 12 (Natsuki r1) flashed on ColorOS
- Run 49309988648 passed. Image and all modules: `6.6.163-android15-8-g3a24e0121b2c-Natsuki-r1`.
- Booted in 36 s. No kernel BUG, oops or warning splats in dmesg.
- All 4 OPLUS modules load at boot from `modules.load`: horae_shell_temp,
  oplus_bsp_waker_identify, oplus_bsp_sched_assist, oplus_binder_strategy.
  `oplus_binder_async_ux_enable` now exits with status 0.
- `brightness0-clone` still set to 140/200 by `mi_thermald`. The panel has
  `mi,thermal-dimming-flag`, so the kernel no longer caps the normal range.
- About 56 s after boot adb dropped briefly while ColorOS switched USB to mtp,adb.
  Same boot (same log timestamps), not a reboot.
- Checked by eye: the top of the slider is still not as bright as HyperOS.
- Measured with the slider dragged fully up (phone cool, cooling device 200/200):
  backlight 8191/8191, `brightness_clone` 13106 of 16383, and the driver logs HBM
  rising to `hbm backlight:1228`. Nothing in the kernel cut any value.
- So the top stops where ColorOS stops: clone at 80% of 16383, HBM 1228.
  Not yet measured: what HyperOS's manual maximum writes (clone and HBM level).
- Test: wrote 16383 to `brightness_clone` for 4 s, then put back 13106. The HAL
  raised HBM from 1228 to 2031 and back to 1228. The full range works on this
  kernel; ColorOS just doesn't ask for it.
- By eye, HBM 2031 looks the same as HyperOS's maximum. To fix in the ColorOS port
  (not the kernel): let the manual maximum reach clone 16383.

## 2026-12-14: thermal brightness cap applied like stock
- "Top is darker than HyperOS": `brightness0-clone` (cooling device) was at 140/200.
  HyperOS's `mi_thermald` sets it (`thermald-devices.conf`: `backlight-clone`,
  default 200), here at about 39 C.
- The 6.6 `sde_connector.c` caps the backlight at brightness_max_level x state/200.
  With the revert below (max 8191) that is 5733: the normal range cut to 70%
  whenever the phone is warm.
- Xiaomi's 5.10 driver (`mi_cooling_device.c`, zeus-s-oss): with
  `mi,thermal-dimming-flag` (zeus has it) the kernel only notifies `cur_state` and
  the display service dims gradually. Without it, the cap is max_brightness_clone
  (16383) x state/200.
- `patches/modules/0004-thermal-brightness-cap.patch` does the same. It applies
  cleanly to the pinned source; it hasn't been compiled yet (next build).
- ColorOS's manual maximum is brightness clone 13108 (80% of 16383), HBM level 1229.
  That is ColorOS's own limit and is left as is. Compare with HyperOS after build 12.

## 2026-12-14: brightness patch reverted: it halved ColorOS's normal range
- After a full day on build 10 (no crashes): the slider rises smoothly, then jumps to
  max near the top.
- Measured by dragging the quick-settings slider in small steps:
  - ColorOS writes the backlight from 356 up to 8191, its normal range
    (`sys.oplus.multibrightness` = 8191).
  - Above that the backlight stays at 8191, `brightness_clone` goes on up toward
    16383, and the panel switches to HBM (`hbm_backlight_level` from about 1030).
- The stock HyperOS panel node says the same: `mi,normal-max-brightness-clone` =
  0x1fff (8191), `mi,max-brightness-clone` = 0x3fff, HBM above 8191 with its own
  commands.
- With `devicetrees/0003` (max level 16383), backlight 8191 reached the panel as DBV
  2047, half of its 4095 normal maximum. The top of the normal range was half
  brightness, and switching to HBM looked like a jump.
- Reverted `devicetrees/0003`: back to the source's `mdss-brightness-max-level` 8191,
  default 804, so 8191 gives DBV 4095. The earlier "values above 8191 rejected"
  reading was HyperOS-composer behaviour, and ColorOS doesn't write above 8191.
- The lowest step is ColorOS's own minimum (356, `multibrightness.min` 222), not the
  kernel's.

## 2026-12-14: build 11 stopped by the payload check: modules kept "-4k"
- Build 11 (run 49230462865) compiled, but `check_payload.py` failed it. The Image
  was `...-Natsuki-r1`, every module `...-4k`. They would not have loaded together.
  Nothing flashed.
- Cause: `msm_kernel_la.bzl` builds waipio with Kleaf `page_size = "4k"`. Kleaf then
  adds `arm64_4k_defconfig` (which has `CONFIG_LOCALVERSION="-4k"`) after all other
  fragments. The Image comes from the GKI base build, which has no page size set,
  so only it got the new name.
- Fix, in `0005-kernel-name.patch`: `page_size = "default"`. 4K pages are the arm64
  Kconfig default and what the GKI Image already uses, so only the name changes.

## 2026-12-14: kernel named Natsuki r1; UX scheduler modules load at boot
- Kernel name chosen: Natsuki, revision r1. `patches/kernel/0005-kernel-name.patch`
  replaces GKI's `CONFIG_LOCALVERSION="-4k"` with `"-Natsuki-r1"`, so the version
  reads `6.6.163-android15-8-g<commit>-Natsuki-r1`. No spaces: the version is also
  the module folder name and the version tag every module has to match.
- `oplus/modules.load` now loads waker_identify, sched_assist and binder_strategy
  after shell-temp (binder needs sched_assist). All four are in
  `required_modules.txt`.

## 2026-12-14: build 10 on ColorOS: UX scheduler modules load and ColorOS uses them
- Sleep test on build 8, cable out, DroidMCP stopped: 13 sleeps, about 8 of 9 min
  asleep, 0 failed resumes, no UFS errors. 5 sleeps were aborted by an upcoming alarm
  (`alarmtimer`, -16), which is normal.
- The first unplugged try never slept: DroidMCP holds a `droidmcp:server` partial
  wake lock from boot. Not a kernel problem.
- Build 10 (run 49220736315) flashed, booted in 74 s. Only `horae_shell_temp` loads at
  boot, as planned.
- Loaded by hand with `modprobe -d /vendor_dlkm/lib/modules`. All OK, no errors:
  - `oplus_bsp_waker_identify`: `/proc/waker_identify/*` there.
  - `oplus_bsp_sched_assist`: "sched assist init succeed!", all
    `/proc/oplus_scheduler/sched_assist/*` files there. Loads as permanent.
  - `oplus_binder_strategy`: `/proc/oplus_binder/*` there, "no oplus_binder_sched
    node" (uses its defaults).
- ColorOS uses them right away: `system_server`, `appbooster`, `aiunit` and
  `onetrace` keep the files open. PerformanceService writes `sched_assist_scene`,
  apps open `ux_task_app`, and `sched_impt_task` follows the top app. SELinux
  labels them plain `proc` (allowed only because the phone is permissive).
- 3 min of opening apps and scrolling with all three loaded: no kernel warnings, no
  restarts.
- The boot-time service `oplus_binder_async_ux_enable` failed with 255 because the
  module wasn't loaded yet. It should work once the module loads at boot.

## 2026-12-14: build 9 failed in Bazel analysis (include path had a trailing slash)
- Build 9 (run 49219089741) stopped after about 30 s of Bazel analysis. Nothing was
  compiled. Kleaf only accepts normalized include paths, and
  `vendor/oplus/kernel/cpu/sched/sched_assist/` ended in `/`.
- Fix: `oplus/BUILD.bazel` now strips the trailing slash from `SCHED_ASSIST_DIR` and
  `IPC_DIR` when they're used in `includes`. The other include paths pass Kleaf's
  check: normalized, relative, and not starting with `..`.
- The local test compiles didn't catch this because they use plain Kbuild, not Bazel.

## 2026-12-14 (night): build 8 tested; UX scheduler modules prepared (not built yet)
- Build 8 (https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/49173833168) on
  ColorOS: boots in 35 s, flashed partitions match the images. `horae_shell_temp` loads and
  horae writes to `/proc/shell-temp` (37.7 °C). The backlight now takes 0-16383 (9000,
  12000 and 16383 accepted; 8191 was the limit before). Camera streams frames (374 in a
  few seconds on camera 4). Storage still capped at level 3. Sleep not retested (USB
  connected); build 6 passed and that part is unchanged.
- Brightness cause: the HyperOS composer sends 0-16383 (`mi,max-brightness-clone`), the
  panel was 0-8191 (`qcom,mdss-brightness-max-level` in `zeus-sde-display-mtp.dtsi`), so
  the top half of the slider was rejected (796 values in a 90 s slider test) and the rest
  reached the panel 2x too bright. Fixed in `devicetrees/0003-zeus-brightness`.
- Next OPLUS modules from the OnePlus 13 source, all test-compiled against our kernel:
  - `oplus_bsp_waker_identify` (`/proc/waker_identify`): 2 restricted hooks shared with
    WALT; this kernel's `android_rvh_probe_register` allows more than one handler.
  - `oplus_bsp_sched_assist` (`/proc/oplus_scheduler/sched_assist/*`) with OnePlus 13's
    switches (`sun_perf.config`): spread, load balance, DDL, pipeline, audio, core ctrl
    mask, affinity ban, halt mask, groups, LOCKING_PROTECT. Not: frame boost, sched_tune,
    jank info (they need other OPLUS modules). Slots: `task->android_oem_data1[0]`,
    `rq->android_oem_data1[0]` (no other module in our build hooks the scheduler except
    WALT and Qualcomm's lpm/pmu/memlat, none use oem_data) and `tg->android_vendor_data1[3]`
    (WALT's task group data is 7 bytes, in slot 0).
  - `oplus_binder_strategy` (`/proc/oplus_binder/*`), without trans_ctrl (needs binder
    hooks android15-6.6 doesn't have). Uses 8 functions exported by sched_assist.
  - All their kernel symbols are on the GKI export lists.
- How they build: Kleaf doesn't give modules the kernel's internal headers
  (`kernel/sched/sched.h`, WALT's `walt.h`, binder's `binder_internal.h`), which OnePlus
  gets by building in-tree. sync.sh copies those from our pinned kernel into
  `vendor/oplus-sm8750/kernel-internal/` (so they always match it), plus sched_assist's
  headers at OnePlus's `kernel/oplus_cpu/...` path for binder UX. `patches/oplus/0001`
  changes 4 lines of OnePlus code (an include name, a trace path, two `trace_printk`).
  The sync step and a compile of all four from its exact layout were run in WSL.
- Not loaded at boot yet: the three new modules are built into vendor_dlkm but left out
  of `oplus/modules.load`. First test is loading them by hand (`modprobe -d
  /vendor_dlkm/lib/modules oplus_bsp_waker_identify`, then `oplus_bsp_sched_assist`, then
  `oplus_binder_strategy`), so a crash only restarts the phone into a normal boot.
- Not tried: a full local Kleaf build (WSL has 4 threads, 5 GB RAM; GitHub's build
  peaked at about 10.5 GB). The Bazel rules are checked on the next GitHub build.

## 2026-12-14: camera on ColorOS + 6.6; OPLUS modules start with shell-temp
- Camera: with `blocklist camera`, nothing loads `wl2866d_ldo` (camera power chip), the
  only one of `camera.ko`'s 35 dependencies not already loaded, so `insmod camera.ko`
  fails on unknown symbols. The user's `zeus_cos_unicorn_vendor` module now uses
  Android's `/system/bin/modprobe -d /vendor_dlkm/lib/modules camera` on 6.x (BusyBox's
  modprobe has no `-d`) and takes the unicorn stack. 8 cameras listed. The module's
  original script is kept as `post-fs-data.sh.bak` on the phone and in
  `backups/zeus-2026-12-13-coloros17/`. Not in this repo (it's the user's module).
- Camera app (MiuiCamera, from the user's `zeus_cos_leica` overlay on
  `/system_ext/priv-app`) then crashed: apps got ENOENT for its APK while root could read
  it. Cause: this kernel's KernelSU-Next + SUSFS 2.4.0 marks module mounts with ids
  >= 2000000000 and, for apps whose profile says "umount modules" (the default for
  non-root apps), skips those mounts in path lookups (`fs/namespace.c`). So apps saw the
  original folder. Fix (user setting, no kernel change): "Umount modules by default" off
  in the manager. The camera works now.
- Manager: the kernel accepts SukiSU-Ultra v4.2.1-r2 or SukiSU-Nova v3.0.0 (same key);
  the phone had Ultra v4.1.3, which didn't work. The SukiSU repo now only has Nova
  v3.0.0 (`com.sukisu.nova`); installed it after checking its v2 signing certificate
  (size 0x35c, sha256 `947ae944...`) matches the kernel's list, the user removed Ultra,
  and the kernel crowned Nova.
- Build 6 (https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/49161359304)
  flashed with `--coloros` images: boots in 82 s, and the kernel logged
  `spm_lvl 5 asked for, using 3` when the vendor set the storage level.
- OPLUS modules: source is OnePlus's OnePlus 13 tree (6.6, `sm8750_b_16.0.0_oneplus_13`
  @ `d50b305f`), fetched sparse and shallow (only `oplus/paths.txt`, a few MB). Our own
  `oplus/BUILD.bazel` replaces OnePlus's Bazel files, `patches/build/0001` adds the
  modules to the build, `oplus/modules.load` loads them at boot.
- First module: `horae_shell_temp` (`/proc/shell-temp`, which ColorOS's horae writes
  and reads). Test-compiled against our 6.6 tree in WSL: builds unchanged, and all 28
  symbols it uses are on the GKI export lists. Not built in Kleaf yet.

## 2026-12-14: sleep freeze cause found: UFS doesn't come back from suspend level 5
- Run 6 (ColorOS, build 5): after Android's own sleep the screen wouldn't wake, but USB
  and the kernel were alive, so the log could be read from memory
  (`builds/build-5-logs/cos-sleep-run6-kernel-logcat.txt`). Every device suspended and
  resumed, except UFS: `uic cmd 0x16 ... completion timeout`, `link startup failed -110`,
  `Host init failed -110`, over and over. With no storage, programs crash (even `dmesg`
  and `reboot`) and the screen stays off.
- `spm_lvl` is 3 at boot and becomes 5 about 30-60 s later. It's set by the HyperOS
  vendor's standby feature (`/vendor/etc/pwr/StandbyFeature.xml`: DefaultLevel 5,
  PowersaveLevel 7, via `libstandbyfeature.so`). So every freeze so far was at level 5.
- Run 7 at level 3: several real s2idle sleeps (up to 18 s), wake by power button and
  alarm, the "devices, last stage" test, all fine. No UFS errors. The phone works
  normally afterwards.
- Fix: `patches/kernel/0004-ufs-spm-level.patch` caps system suspend at level 3 when
  something asks for more, and logs it once. Not built yet. Level 5 saves a little more
  power; why the link doesn't come back after it on 6.6 is left for later.
- Test script note: it ignores SIGTERM on purpose, so stop it with `pkill -9`.

## 2026-12-14: build 5 on ColorOS 17: boots; sleep breaks when devices power down
- Phone moved to ColorOS 17 (`PJD110_17.0.0.100`) on 5.10 with the HyperOS vendor. Its
  `vendor_dlkm` differs from HyperOS in two files: `blocklist camera` and a different
  `camera.ko`. The port's KernelSU module loads `camera_unicorn.ko`, which is byte-for-byte
  the HyperOS zeus `camera.ko`. Backed up the 15 changed partitions and the 7 in `super`
  (`backups/zeus-2026-12-13-coloros17`, all checked against the phone).
- `make_images.py --coloros` adds `blocklist camera` to `vendor_dlkm`. Images:
  `images/build-5-cos`.
- Booted in 32 s. `/dev/xiaomi-touch`, all `mi_display` files, 151 `qcom-battery` files
  (5 from 5.10 missing: `blank_status`, `restrict_chg`, `restrict_cur`, `screen_cctog`,
  `soh`), `zeus_vrrd` running. No camera: the module's `insmod` of the 5.10 file fails,
  then `insmod` of our `camera.ko` fails on missing symbols. Loading it by hand with
  `modprobe` after boot restarted the phone (no log saved).
- Sleep test: HyperOS/ColorOS sends the script SIGTERM about a second after screen off;
  the earlier "stopped by signal" runs were that, so all 3 earlier freezes were Android's
  own normal sleep. Step 1 ("power down devices") was cancelled by a task refusing to
  freeze, probably a race in the script's own wake lock helper (fixed). Step 2 (devices
  down, then up) broke the phone: the log stops as storage goes down and nothing after
  is saved, then Android restarted and stayed on the boot animation, with no USB.
- So far: the hang is in powering hardware down and back up, most likely something
  (storage?) not waking up. Next run: a helper crashes the kernel on purpose 90 s after a
  step if storage hasn't come back, so the log survives in memory (`/sys/fs/pstore`).

## 2026-12-12: build 5 sleep tests: deep CPU idle is the main suspect
- First run of `phone/sleeptest.sh`: step 1 ("freeze apps only") worked, then the script
  was killed and left that test setting and "deep CPU idle off" behind. For 7.5 hours the
  phone did 106 "freeze apps only" sleeps (5 s wait each, which made waking feel slow) and
  never froze. The battery went down to 59 % because it never really slept.
- HyperOS removes a wake lock set through `/sys/power/wake_lock` within a second, so
  Android kept trying to sleep during the test. The script now sets it again every 0.2 s,
  runs outside the adb session's group, and turns each test setting off straight after
  its step.
- Second run: froze at step 1, which was "freeze apps only" again, but this time with deep CPU
  idle on (a cleanup bug had also turned it back on). Forced a restart into the
  bootloader and put 5.10 back (booted in 40 s). The logger's slot for that boot had
  filled up after about 7.4 hours, so there's no kernel log for this freeze.
- So far: deep CPU idle off = no freeze in 107 tries; on = froze both times. Not proven
  yet. Next run: real sleep with deep CPU idle off, then `deep` sleep, then the expected
  freeze to confirm.

## 2026-12-11: build 5 on HyperOS 4: boots, but freezes when it sleeps
- Run: https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/48651008805
- Booted in 44 s, everything from build 4 still there. With USB unplugged and the screen
  off it stopped responding: no wake from power, taps or fingerprint, and no USB. Forced a
  restart into the bootloader and put 5.10 back; all four partitions match.
- The saved log ends 103 s after boot, with no crash dump. The logger can't write once the
  storage is suspended, so the log doesn't show which step froze. The logger pauses itself
  for sleep, so it isn't writing at that point.
- Earlier builds never got this far, because the storage event cancelled every sleep.
- HyperOS uses `s2idle`. A test report in the device tree source says `s2idle` worked on
  zeus with AOSP. The AOSP device setup has used `deep` since September.
- Next: `phone/sleeptest.sh` goes through the sleep steps one at a time and notes each one
  on storage before it starts.

## 2026-12-11: build 4 boots on HyperOS 4, fingerprint and taps work
- Run: https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/48647818525
- First full build with the proper DSP fix and `kernel/0002-touch-hyperos`. Booted in 43 s.
  83 sensors, Wi-Fi connected, no kernel crash.
- HyperOS's touch settings now arrive correctly: fingerprint, single tap and double tap all
  show as on.
- **Tried by hand:** fingerprint, double tap to wake, single tap, Bluetooth, GPS and NFC work.
  Not tested: calls and mobile data (no SIM), and charging speed (battery was full).
- Sleep is still broken in this build. Build 5 has the fix:
  https://github.com/MeizIshanDev/zeus-kernel-6.6/actions/runs/48651008805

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
