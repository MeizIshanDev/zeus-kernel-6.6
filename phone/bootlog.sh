#!/system/bin/sh
# Save Android's log from early boot, so it can be read without USB debugging.
# Goes in /data/adb/post-fs-data.d on the phone. Only runs on 6.6.
#
# Files in /data don't survive a failed boot: Android rolls them back. So this
# writes to the logdump partition, from 128 to 256 MiB, in 16 slots of 8 MiB.
# It only uses blank slots. The log can hold private data.
case "$(uname -r)" in 6.6.*) ;; *) exit 0 ;; esac

part=/dev/block/by-name/logdump
[ -b "$part" ] || exit 0

slot=0
while [ "$slot" -lt 16 ]; do
  seek=$((128 + slot * 8))
  [ "$(dd if=$part bs=1048576 skip=$seek count=8 2>/dev/null | tr -d '\0' | head -c 1 | wc -c)" -eq 0 ] && break
  slot=$((slot + 1))
done
[ "$slot" -lt 16 ] || exit 0

(
  { echo "ZEUS-LOGCAT slot $slot $(uname -r)"; logcat -b all; } | head -c 8388608 |
    dd of=$part bs=4096 seek=$((seek * 256)) conv=notrunc 2>/dev/null &
  for _ in $(seq 600); do sleep 1; sync; done
) >/dev/null 2>&1 &
