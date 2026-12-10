# Going back to 5.10

**Steps 1 to 3 rehearsed on 2026-12-10**, by flashing 5.10 over itself on a working phone.
Used for real the same day, after a 6.6 boot loop. Not tested: the `super.img` fallback.

You need a folder with the phone's own 5.10 images: `boot.img`, `vendor_boot.img`,
`dtbo.img`, `vendor_dlkm.img`, and a full `super.img` as the last resort. Commands
are for slot A; check the active slot first.

If the phone offers to erase data, **say no**. Failing to unlock data on 6.6 doesn't
mean the data is gone.

## 1. Get to the bootloader
Hold **Power + Volume Down** until FASTBOOT shows. This doesn't use our kernel, so
it works even if 6.6 won't boot.

```
fastboot getvar product        (must say zeus)
fastboot getvar current-slot   (must say a)
```

## 2. Put the 5.10 kernel back
```
fastboot flash boot_a boot.img
fastboot flash vendor_boot_a vendor_boot.img
fastboot flash dtbo_a dtbo.img
```

## 3. Put the 5.10 modules back
`vendor_dlkm` is inside `super`, so it needs fastbootd, which starts from recovery.
Recovery works again after step 2.

```
fastboot reboot fastboot
fastboot getvar is-userspace   (must say yes)
fastboot flash vendor_dlkm_a vendor_dlkm.img
fastboot reboot
```

## If fastbootd won't start
Write the whole of `super` from the bootloader instead. It's slow, but needs neither
recovery nor a kernel. It puts back the system as it was when `super.img` was made,
and doesn't touch `userdata`.

```
fastboot flash super super.img
fastboot reboot
```

## Never flash while testing
`persist`, `modemst1`, `modemst2`, `fsg`, `fsc`, and any bootloader partition (`xbl*`,
`abl*`, `tz*`, `hyp*`, `devcfg*`, `keymaster*` and so on).
