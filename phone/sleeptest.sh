#!/system/bin/sh
# Find which step of going to sleep freezes the phone. Run as root, unplugged:
#   setsid sh /data/local/tmp/sleeptest.sh </dev/null >/dev/null 2>&1 &
# Each step is written to storage before it starts, so after a freeze the last
# line of the log names the step that did it. Nothing here survives a restart.
log=/data/local/tmp/sleeptest.log
lpm=/sys/devices/system/cpu/qcom_lpm/parameters/sleep_disabled
rtc=/sys/class/rtc/rtc0/wakealarm
ufs=/sys/devices/platform/soc/1d84000.ufshc
# Storage sleep level. The HyperOS vendor's standby feature sets 5 (fully off;
# 7 in power saving). On 6.6 the storage doesn't reconnect after 5 ("link
# startup failed -110", run 6). 3 = sleep with the link parked. Set per step.

case "$(uname -r)" in 6.6.*) ;; *) exit 1 ;; esac
[ "$(getprop ro.product.device)" = zeus ] || exit 1

# Leave the adb session's group and ask Android not to kill this script
echo $$ > /sys/fs/cgroup/cgroup.procs 2>/dev/null
echo -1000 > /proc/$$/oom_score_adj

note() {
  echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $log
  echo "sleeptest: $*" > /dev/kmsg
  sync; sleep 1
}

old_spm=3   # the vendor sets 5 again by itself later
old_lpm=0   # normal setting (a cut-short run can leave 1 behind)
restore() {
  echo "$old_spm" > $ufs/spm_lvl
  echo none > /sys/power/pm_test
  echo s2idle > /sys/power/mem_sleep
  echo "$old_lpm" > $lpm
}
# Something on HyperOS sends this script a signal about a second after the
# screen turns off. Write it down and keep going.
for sig in HUP INT TERM QUIT USR1 USR2 PIPE; do trap "note 'got signal $sig, carrying on'" $sig; done

# Keeps Android from sleeping by itself between steps. Something on HyperOS
# removes this lock within a second, so a helper sets it again every 0.2 s.
keeper=
hold() {
  ( trap - HUP INT TERM; while :; do echo sleeptest > /sys/power/wake_lock; echo 3 > $ufs/spm_lvl; sleep 0.2; done ) &
  keeper=$!
}
release() {
  [ -n "$keeper" ] && { kill $keeper; wait $keeper 2>/dev/null; }; keeper=
  echo sleeptest > /sys/power/wake_unlock
}

# step <name> <pm_test level> <sleep state> <skip deep CPU idle: Y or N> <storage level>
step() {
  release   # the step's own sleep needs the lock gone
  echo "$5" > $ufs/spm_lvl
  echo "$4" > $lpm
  if [ "$2" = none ]; then echo 0 > $rtc; echo +20 > $rtc || { note "$1: no alarm, skipped"; return; }; fi
  if [ "$3" = deep ]; then echo deep > /sys/power/mem_sleep; state=mem; else state=freeze; fi
  note "START $1"
  # If storage doesn't come back after the step, the DONE note below never
  # finishes. Then crash on purpose after 90 s: the kernel restarts itself and
  # keeps its log in memory (/sys/fs/pstore), which shows what didn't wake up.
  ( trap - HUP INT TERM; sleep 90; echo c > /proc/sysrq-trigger ) &
  dog=$!
  echo "$2" > /sys/power/pm_test || { restore; note "$1: no pm_test level $2"; return; }
  err=$( { echo $state > /sys/power/state; } 2>&1 )
  hold      # straight away, so Android doesn't start its own sleep meanwhile
  restore   # test setting off again straight away, so nothing is left behind
  note "DONE  $1: ok=$(cat /sys/power/suspend_stats/success) fail=$(cat /sys/power/suspend_stats/fail) ${err##*: }"
  kill $dog; wait $dog 2>/dev/null
  sleep 5
  note "alive after $1"
}

: > $log
note "kernel $(uname -r), mem_sleep $(cat /sys/power/mem_sleep), sleep_disabled $old_lpm, cgroup $(cat /proc/$$/cgroup | tail -1)"
hold
echo 1 > /sys/power/pm_print_times
# If a task gets stuck for 30 s, crash and restart instead of hanging, so a
# record is kept. These go back to normal on the next boot.
[ -e /proc/sys/kernel/hung_task_panic ] && { echo 30 > /proc/sys/kernel/hung_task_timeout_secs; echo 1 > /proc/sys/kernel/hung_task_panic; }
echo 1 > /proc/sys/kernel/softlockup_panic 2>/dev/null
# A crash restarts normally instead of going into Qualcomm's dump mode.
echo 0 > /sys/module/qcom_dload_mode/parameters/download_mode 2>/dev/null
echo 1 > /sys/power/pm_debug_messages

n=0
while [ "$(cat /sys/class/power_supply/usb/online)" != 0 ]; do
  n=$((n + 1)); [ $n -gt 600 ] && { note "never unplugged"; break; }
  sleep 1
done
sleep 5; input keyevent 223; sleep 30   # USB needs a while to power down after unplugging
note "unplugged, screen off"

# Run 6: Android's own sleep at storage level 5 left the storage dead after
# waking. Here every step uses level 3.
step "1 power down devices"              devices  s2idle N 3
step "2 devices, last stage"             platform s2idle N 3
step "3 s2idle, normal"                  none     s2idle N 3
step "4 s2idle, normal, again"           none     s2idle N 3
step "5 deep"                            none     deep   N 3

restore
echo 0 > /sys/power/pm_print_times
release
note "FINISHED"
input keyevent 224
