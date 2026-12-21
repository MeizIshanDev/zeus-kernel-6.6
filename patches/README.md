Our changes to the kernel sources, one purpose per file.

Put each patch in a folder named after its entry in `sources.lock` (`kernel`,
`modules`, `devicetrees`, `build` or `oplus`), for example
`patches/modules/0001-add-disp-count.patch`. They are applied in name order.

- `kernel/0001-zeus-log`: saves the kernel log to storage, for boots that hang
- `kernel/0002-touch-hyperos`: fingerprint presses, double tap and single tap, using HyperOS's touch settings
- `kernel/0003-ufs-suspend`: stops a storage event from cancelling sleep
- `kernel/0004-ufs-spm-level`: keeps storage at sleep level 3, because it doesn't come back from 5
- `kernel/0005-kernel-name`: names the kernel Natsuki r1 (`uname -r` ends in `-Natsuki-r1`)
- `kernel/0006-quiet-panel-and-touch-logs`: stops the panel notifier and touch driver logging on every refresh rate change
- `kernel/0007-quiet-battery-scope-log`: stops the battery driver logging "No property id for property 66" (the scope property, which the ADSP doesn't have)
- `modules/0001-disp-count`: the `disp_count` node the HyperOS vendor expects
- `modules/0002-wifi-firmware-path`: looks for the Wi-Fi firmware where HyperOS keeps it
- `modules/0003-fastrpc-hyperos`: the older DSP driver, which HyperOS programs can talk to
- `modules/0004-thermal-brightness-cap`: applies the thermal brightness cap like Xiaomi's 5.10 driver, so warmth doesn't cut the normal range
- `modules/0005-kgsl-snapshot-coloros`: the GPU snapshot files ColorOS reads (`snapshot_control`, `snapshot_hashid`)
- `modules/0006-quiet-dsi-mode-log`: prints the display mode line ("mdp_transfer_time=..., fps=...") as a debug message
- `devicetrees/0001-fastrpc-nodes`: describes the DSPs the way that driver expects
- `devicetrees/0002-zeus-touch`: lets the touch chip work out touches itself
- `build/0001-oplus-modules`: builds the OPLUS modules from `oplus/BUILD.bazel`
- `oplus/0001-build-outside-kernel-tree`: four one-line fixes so sched_assist and binder UX build as modules outside OnePlus's kernel tree
- `oplus/0002-sla-uid-without-make-kuid`: dual Wi-Fi (SLA) uses `KUIDT_INIT()` instead of `make_kuid()`, which this kernel doesn't export

The OPLUS modules come from OnePlus's OnePlus 13 source (`sources.lock` entry `oplus`).
Only the folders in `oplus/paths.txt` are downloaded, our `oplus/BUILD.bazel` replaces
OnePlus's build files, and `oplus/modules.load` says which load at boot.
Our own OPLUS-style modules are in `oplus/src` (copied to `local/`), for files ColorOS
reads that OnePlus's sources can't give us on this phone, such as `/proc/devinfo`.
