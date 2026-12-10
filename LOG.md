# Log

Newest first. Every build, change, test and failure goes here.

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
