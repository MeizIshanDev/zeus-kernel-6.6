#!/system/bin/sh
# Does the phone reach real deep sleep? Run as root, then unplug:
#   setsid sh /data/local/tmp/deepsleep.sh 30 </dev/null >/dev/null 2>&1 &
# (30 = minutes to watch; default 30). Or, to only print the counters now:
#   sh /data/local/tmp/deepsleep.sh once
#
# "Asleep" (suspend) and "deep sleep" are different things on Qualcomm. Suspend
# stops Android; deep sleep is when the whole chip powers down too (CXSD, AOSD
# and DDR below). A phone can suspend all night and never reach deep sleep, and
# then the battery drains almost as if it were awake.
#
# This script doesn't make the phone sleep. It lets Android sleep by itself and
# notes the counters once a minute, in /data/local/tmp/deepsleep.log and in the
# kernel log (so the boot logger keeps it, even after a restart). It also turns
# on Qualcomm's sys_pm_vx check: after a suspend of 10 s or more in which the
# chip didn't power down, the next one names the block that kept it up
# ("DRV: ... has blocked power collapse" in the kernel log).
#
# Nothing here changes how the phone sleeps. Unplug the cable: while it's in, USB
# keeps the phone awake. "Stay awake" in developer options only matters plugged in.
log=/data/local/tmp/deepsleep.log
stats=/sys/kernel/debug/qcom_stats
vx=$(ls -d /sys/bus/platform/drivers/sys-pm-violators/*.sys-pm-vx 2>/dev/null | head -1)
cluster=/sys/kernel/debug/pm_genpd/cluster-pd/idle_states
ws=/sys/kernel/debug/wakeup_sources

case "$(uname -r)" in 6.6.*) ;; *) echo "not 6.6"; exit 1 ;; esac

count() { sed -n 's/^Count: *//p' "$stats/$1" 2>/dev/null | head -1; }
# Time spent there, in seconds (the counter is in 19.2 MHz ticks)
secs() { awk '/^Accumulated Duration:/ {printf "%d", $3 / 19200000}' "$stats/$1" 2>/dev/null; }

line() {
  set -- $(cat /sys/power/suspend_stats/success /sys/power/suspend_stats/fail 2>/dev/null)
  ok=$1; fail=$2
  d1=$(awk '$1 == "S1" {print $3 "/" $4}' $cluster 2>/dev/null)
  echo "up=$(cut -d' ' -f1 /proc/uptime) usb=$(cat /sys/class/power_supply/usb/online 2>/dev/null)" \
    "suspend ok=$ok fail=$fail" \
    "cxsd=$(count cxsd)/$(secs cxsd)s aosd=$(count aosd)/$(secs aosd)s ddr=$(count ddr)/$(secs ddr)s" \
    "apss=$(count apss)/$(secs apss)s cluster_D1=$d1" \
    "batt=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null)%" \
    "$(cat /sys/class/power_supply/battery/current_now 2>/dev/null)uA"
}

# Wakeup sources sorted by time held (ms), top 8
top_ws() { awk 'NR > 1 {print $7, $1, $2}' $ws 2>/dev/null | sort -n -r | head -8 | tr '\n' ';'; }

if [ "$1" = once ]; then
  line
  echo "subsystems: modem=$(count modem) adsp=$(count adsp) cdsp=$(count cdsp) slpi=$(count slpi)"
  echo "mem_sleep: $(cat /sys/power/mem_sleep)  storage spm_lvl: $(cat /sys/devices/platform/soc/1d84000.ufshc/spm_lvl 2>/dev/null)"
  echo "sleep_disabled: $(cat /sys/devices/system/cpu/qcom_lpm/parameters/sleep_disabled 2>/dev/null)  sys_pm_vx debug: $(cat $vx/debug_enable 2>/dev/null)"
  echo "wakeup sources (ms held, name, times): $(top_ws)"
  exit 0
fi

mins=${1:-30}
note() { echo "$*" >> $log; echo "deepsleep: $*" > /dev/kmsg; }

# Leave the adb session's group, so unplugging doesn't stop this
echo $$ > /sys/fs/cgroup/cgroup.procs 2>/dev/null
echo -1000 > /proc/$$/oom_score_adj
for sig in HUP INT TERM QUIT USR1 USR2 PIPE; do trap "note 'got signal $sig, carrying on'" $sig; done

: > $log
old_vx=$(cat $vx/debug_enable 2>/dev/null)
[ -n "$vx" ] && echo 1 > $vx/debug_enable
note "start, $(uname -r), mem_sleep $(cat /sys/power/mem_sleep), watching $mins min, sys_pm_vx ${vx:+on}"
note "$(line)"
note "wakeup sources at start: $(top_ws)"

i=0
while [ $i -lt $mins ]; do
  sleep 60   # an ordinary timer: it doesn't wake the phone, so a minute can take longer
  i=$((i + 1))
  note "$(line)"
done

note "wakeup sources at end: $(top_ws)"
[ -n "$vx" ] && echo "${old_vx:-0}" > $vx/debug_enable
note "done. Blockers found by sys_pm_vx, if any: $(dmesg | grep -c 'has blocked power collapse')"
dmesg | grep 'has blocked power collapse' | sort | uniq -c | while read -r l; do note "  $l"; done
