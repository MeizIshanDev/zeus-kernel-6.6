Our changes to the kernel sources, one purpose per file.

Put each patch in a folder named after its entry in `sources.lock` (`kernel`,
`modules`, `devicetrees` or `build`), for example
`patches/modules/0001-add-disp-count.patch`. They are applied in name order.

- `kernel/0001-zeus-log`: saves the kernel log to storage, for boots that hang
- `kernel/0002-touch-hyperos`: fingerprint presses, double tap and single tap, using HyperOS's touch settings
- `kernel/0003-ufs-suspend`: stops a storage event from cancelling sleep
- `modules/0001-disp-count`: the `disp_count` node the HyperOS vendor expects
- `modules/0002-wifi-firmware-path`: looks for the Wi-Fi firmware where HyperOS keeps it
- `modules/0003-fastrpc-hyperos`: the older DSP driver, which HyperOS programs can talk to
- `devicetrees/0001-fastrpc-nodes`: describes the DSPs the way that driver expects
- `devicetrees/0002-zeus-touch`: lets the touch chip work out touches itself
