# Linux 6.6 for the Xiaomi 12 Pro (zeus)

A personal project to run a 6.6 kernel on zeus under its HyperOS vendor, for a
ColorOS 17 port. The phone shipped with 5.10.

**Experimental. Nothing here has been tested on a phone yet. Don't flash it.**

## How it works
- `sources.lock` pins every source to an exact commit.
- `patches/` holds our own changes.
- `.github/workflows/build.yml` builds it all: **Actions → Build zeus 6.6 kernel → Run workflow**.
- `LOG.md` records every build, change and test.
- `docs/design.md` explains the plan.

A build produces a *payload* (kernel, device trees and modules), not flashable
images. Those also need files from the phone's own firmware, which can't be
shared here.

## Credits
- Kernel, modules and device trees: [RisingOS Revived](https://github.com/RisingOS-Revived-devices) (acerhizm)
- 6.6 port and build files: [cupid-development](https://github.com/cupid-development) and [LineageOS](https://github.com/LineageOS)
- Build approach: [dopaemon's DoraCore](https://github.com/dopaemon/android_kernel_xiaomi_common)
