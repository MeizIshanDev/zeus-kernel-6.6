#!/usr/bin/env bash
# Build on your own Linux PC: the same steps as .github/workflows/build.yml.
# usage: scripts/build-local.sh <name> [workdir]
#   <name>     what this build is called, e.g. build-6 (used for the output zip)
#   [workdir]  where sources and the build cache go (default ~/zeus66-work).
#              Needs about 60 GB free the first time. Keep it: later builds
#              reuse the cache and are much faster.
# Output: out/zeus-6.6-<name>.zip next to this repo's folder, holding payload/
# (what make_images.py needs) and logs/. Nothing is flashed or uploaded.
set -euo pipefail
[ $# -ge 1 ] && [ $# -le 2 ] || { sed -n '2,10p' "$0" >&2; exit 2; }

name=$1
here=$(cd "$(dirname "$0")/.." && pwd)
work=${2:-$HOME/zeus66-work}
mkdir -p "$work"
work=$(cd "$work" && pwd)
dist=$work/dist
payload=$work/payload
logs=$work/logs-$name
outdir=$here/out
zip=$outdir/zeus-6.6-$name.zip

# Tools. On Arch:
#   sudo pacman -S --needed git curl python bc bison flex make openssl libelf pahole zip cpio rsync
#   repo: the AUR package "repo", or the download below
missing=()
for t in git curl python3 bc bison flex make perl zip cpio rsync; do
  command -v "$t" > /dev/null || missing+=("$t")
done
if ! command -v repo > /dev/null; then
  mkdir -p "$HOME/bin"
  curl -fsSL --retry 5 https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
  chmod +x "$HOME/bin/repo"
  export PATH=$HOME/bin:$PATH
fi
[ ${#missing[@]} = 0 ] || { echo "missing tools: ${missing[*]}" >&2; exit 1; }
git config --global user.name > /dev/null || { echo 'repo needs a git name: git config --global user.name "you"' >&2; exit 1; }
git config --global user.email > /dev/null || { echo 'repo needs a git email: git config --global user.email "you@example.com"' >&2; exit 1; }

# Make sure this is the latest version of the repo, so the newest patches are in.
# ZEUS_ALLOW_OLD=1 builds anyway (for rebuilding an older version on purpose).
echo "== Checking this copy is up to date with GitHub"
if git -C "$here" fetch -q origin 2> /dev/null; then
  branch=$(git -C "$here" rev-parse --abbrev-ref HEAD)
  behind=$(git -C "$here" rev-list --count HEAD..origin/main)
  echo "  this copy:   $(git -C "$here" log -1 --format='%h %s (%cr)')"
  echo "  GitHub main: $(git -C "$here" log -1 --format='%h %s (%cr)' origin/main)"
  if [ "$behind" -gt 0 ] && [ "${ZEUS_ALLOW_OLD:-0}" != 1 ]; then
    echo "  $behind new commit(s) on GitHub that this copy doesn't have:"
    git -C "$here" log --format='    %h %s' HEAD..origin/main
    echo "  Run 'git pull' and start again." >&2
    exit 1
  fi
  [ "$branch" = main ] || echo "  note: on branch $branch, not main"
  git -C "$here" diff --quiet HEAD || echo "  note: this copy has local changes (they'll be built too):"
  git -C "$here" status --short | sed 's/^/    /'
  [ "$behind" = 0 ] && echo "  up to date"
else
  echo "  couldn't reach GitHub to check; building what's here" >&2
fi

free_gb=$(df -BG --output=avail "$work" | tail -1 | tr -dc 0-9)
[ -d "$work/kernel" ] || [ "$free_gb" -ge 60 ] || { echo "only ${free_gb} GB free in $work, need about 60" >&2; exit 1; }

rm -rf "$dist" "$payload" "$logs"
mkdir -p "$logs" "$outdir"
{
  echo "built on $(uname -srm), $(nproc) threads, $(free -g | awk '/Mem/{print $2}') GB RAM"
  echo "network: $(ip route get 1.1.1.1 2> /dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "dev") print $(i + 1)}' | head -1)"
  echo "repo commit $(git -C "$here" rev-parse HEAD)$(git -C "$here" diff --quiet HEAD || echo ' + uncommitted changes')"
  date
} | tee "$logs/host.txt"

echo "== Check the scripts"
(cd "$here" && python3 -m unittest discover tests)
for f in "$here"/scripts/*.sh; do bash -n "$f"; done

# Every 20 s while downloading: how much came in over the network, how fast,
# and how much disk the work folder has grabbed. Goes to the screen and the log.
rx() { awk -F'[: ]+' 'NR > 2 && $2 != "lo" { s += $3 } END { print s + 0 }' /proc/net/dev; }
used() { df -B1 --output=used "$work" | tail -1 | tr -dc 0-9; }
# sizes for humans; numfmt reads a leading minus as an option, so handle it here
human() { if [ "$1" -lt 0 ]; then echo "-$(numfmt --to=iec -- $((-$1)))"; else numfmt --to=iec -- "$1"; fi; }
progress() {
  local t0=$(date +%s) r0=$(rx) d0=$(used) rp=$(rx) tp=$(date +%s)
  while sleep 20; do
    local now=$(date +%s) r=$(rx) d=$(used)
    printf '\n[progress] %dm%02ds: %s downloaded, %s/s right now, %s/s average, work folder %s, %s free\n' \
      $(( (now - t0) / 60 )) $(( (now - t0) % 60 )) \
      "$(human $((r - r0)))" "$(human $(( (r - rp) / (now - tp) )))" \
      "$(human $(( (r - r0) / (now - t0 + 1) )))" "$(human $((d - d0)))" \
      "$(df -h --output=avail "$work" | tail -1 | xargs)" | tee -a "$logs/sync.log"
    rp=$r tp=$now
  done
}

echo "== Download sources (log: $logs/sync.log)"
echo "Sources: see sources.lock (GitHub, pinned commits) and the project list below (Google's AOSP servers)."
echo "If it fails, just run the same command again: finished downloads are kept."
echo "On a slow or unstable connection, try: ZEUS_JOBS=2 scripts/build-local.sh $name"
export ZEUS_VERBOSE=1
progress &
ticker=$!
trap 'kill $ticker 2> /dev/null' EXIT
sync_start=$(date +%s)
if ! "$here/scripts/sync.sh" "$work" 2>&1 | tee -a "$logs/sync.log"; then
  kill $ticker 2> /dev/null
  echo
  echo "Download failed after $(( ($(date +%s) - sync_start) / 60 )) minutes. Last lines:"
  tail -25 "$logs/sync.log"
  echo
  echo "Run the same command again to continue. Send $logs/sync.log if it keeps failing."
  exit 1
fi
kill $ticker 2> /dev/null
echo "download took $(( ($(date +%s) - sync_start) / 60 )) minutes" | tee -a "$logs/host.txt"
cp "$work/platform-resolved.xml" "$logs/"

# Every 30 s while building: what Bazel is doing, how long the build has run, and
# an estimate of the time left. The estimate uses how long each phase took on
# GitHub (build 5, 4 cores, 46 min) and adjusts to this PC as phases finish.
# Phase:      setup   kernel  modules  finish   (seconds on GitHub)
ref=(         760     1411    527      60 )
phase_names=("setup (sources, configs, headers)" "compiling the kernel" "compiling the modules" "finishing (depmod, copying)")
fmt() { printf '%dm%02ds' $(($1 / 60)) $(($1 % 60)); }
build_progress() {
  local t0=$(date +%s) cur=0 cur_start=$(date +%s) done_ref=0 done_real=0
  # first guess: GitHub had 4 threads; compiling doesn't scale fully, so at most 4x faster
  local f100=$(( 400 / $(nproc) )); [ $f100 -lt 25 ] && f100=25; [ $f100 -gt 100 ] && f100=100
  while sleep 30; do
    local now=$(date +%s) line step="" what="" ph=$cur
    line=$(grep -aE '^\[[0-9,]+ / [0-9,]+\]' "$logs/build.log" 2> /dev/null | tail -1 || true)
    if [ -n "$line" ]; then
      step=$(echo "$line" | sed -E 's/^\[([0-9,]+) \/ ([0-9,]+)\].*/\1 of \2/')
      what=$(echo "$line" | sed -E 's/^\[[0-9,]+ \/ [0-9,]+\] //' | cut -c1-110)
      case "$line" in
        *"Building kernel ("*) ph=1 ;;
        *"external kernel module"*|*"Running depmod"*|*"Repackaging modules"*) ph=2 ;;
      esac
    fi
    grep -qa "INFO: Build completed" "$logs/build.log" 2> /dev/null && ph=3
    while [ $ph -gt $cur ]; do   # a phase finished: learn this PC's speed
      done_ref=$((done_ref + ref[cur])); done_real=$((done_real + now - cur_start))
      f100=$(( done_real * 100 / done_ref )); [ $f100 -lt 10 ] && f100=10
      cur=$((cur + 1)); cur_start=$now
    done
    local left=$(( ref[cur] * f100 / 100 - (now - cur_start) )); [ $left -lt 30 ] && left=30
    local i; for ((i = cur + 1; i < 4; i++)); do left=$((left + ref[i] * f100 / 100)); done
    printf '\n[build] %s so far | phase %d of 4: %s (%s in it) | about %s left (speed vs GitHub: %d%%)\n' \
      "$(fmt $((now - t0)))" $((cur + 1)) "${phase_names[cur]}" "$(fmt $((now - cur_start)))" "$(fmt $left)" $((10000 / f100))
    [ -n "$step" ] && printf '[build] Bazel step %s, now: %s\n' "$step" "$what"
    printf '[build] RAM %s used of %s, CPU load %s (%s threads), %s disk free\n' \
      "$(free -h | awk '/Mem/{print $3}')" "$(free -h | awk '/Mem/{print $2}')" \
      "$(cut -d' ' -f1 /proc/loadavg)" "$(nproc)" "$(df -h --output=avail "$work" | tail -1 | xargs)"
  done
}

echo "== Build (log: $logs/build.log)"
echo "GitHub's 4-core runner took 46 minutes for this. Here: a status every 30 s."
echo "The first minutes are quiet while Bazel loads (about 100 packages, 115,000 targets)."
build_progress &
ticker=$!
( while sleep 60; do
    echo "$(date +%T) $(free -m | awk '/Mem/{m=$3} /Swap/{s=$3} END{print "ram " m " MiB, swap " s " MiB"}'), disk $(df -h --output=used,avail "$work" | tail -1 | xargs)" >> "$logs/resources.log"
  done ) &
monitor=$!
trap 'kill $monitor $ticker 2> /dev/null' EXIT
start=$(date +%s)
"$here/scripts/build.sh" "$work" "$dist" 2>&1 | tee "$logs/build.log"
kill $ticker 2> /dev/null
echo "build took $(( ($(date +%s) - start) / 60 )) minutes" | tee -a "$logs/host.txt"

echo "== Pack"
"$here/scripts/pack.sh" "$work" "$dist" "$payload" 2>&1 | tee "$logs/pack.log"

echo "== Check the result"
python3 "$here/scripts/check_payload.py" "$payload" "$here/scripts/required_modules.txt" | tee "$logs/check.log"

rm -f "$zip"
tmp=$(mktemp -d)
cp -r "$payload" "$tmp/payload"
cp -r "$logs" "$tmp/logs"
(cd "$tmp" && zip -qr "$zip" payload logs)
rm -rf "$tmp"
echo
echo "Done: $zip"
echo "sha256 $(sha256sum "$zip" | cut -d' ' -f1)"
echo "Send the zip and this sha256 line."
