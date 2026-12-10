Our changes to the kernel sources, one purpose per file.

Put each patch in a folder named after its entry in `sources.lock` (`kernel`,
`modules`, `devicetrees` or `build`), for example
`patches/modules/0001-add-disp-count.patch`. They are applied in name order.

- `kernel/0001-zeus-log`: saves the kernel log to storage, for boots that hang
- `modules/0001-disp-count`: the `disp_count` node the HyperOS vendor expects
