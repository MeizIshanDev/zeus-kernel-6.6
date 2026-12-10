#!/system/bin/sh
# Save Android's log from early boot, so it can be read without USB debugging.
# Goes in /data/adb/post-fs-data.d on the phone. Only runs on 6.6, stops after
# 10 minutes, and keeps the last five boots. The log can hold private data.
case "$(uname -r)" in 6.6.*) ;; *) exit 0 ;; esac

dir=/data/adb/bootlog
mkdir -p "$dir"
chmod 700 "$dir"
ls -1t "$dir"/*.txt 2>/dev/null | tail -n +5 | while read -r old; do rm -f "$old"; done

(
  logcat -b all -f "$dir/$(date +%s)-$$.txt" &
  log=$!
  for _ in $(seq 300); do sleep 2; sync; done
  kill "$log"
) >/dev/null 2>&1 &
