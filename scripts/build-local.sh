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

free_gb=$(df -BG --output=avail "$work" | tail -1 | tr -dc 0-9)
[ -d "$work/kernel" ] || [ "$free_gb" -ge 60 ] || { echo "only ${free_gb} GB free in $work, need about 60" >&2; exit 1; }

rm -rf "$dist" "$payload" "$logs"
mkdir -p "$logs" "$outdir"
{
  echo "built on $(uname -srm), $(nproc) threads, $(free -g | awk '/Mem/{print $2}') GB RAM"
  echo "repo commit $(git -C "$here" rev-parse HEAD)$(git -C "$here" diff --quiet HEAD || echo ' + uncommitted changes')"
  date
} | tee "$logs/host.txt"

echo "== Check the scripts"
(cd "$here" && python3 -m unittest discover tests)
for f in "$here"/scripts/*.sh; do bash -n "$f"; done

echo "== Download sources (log: $logs/sync.log)"
"$here/scripts/sync.sh" "$work" 2>&1 | tee "$logs/sync.log"
cp "$work/platform-resolved.xml" "$logs/"

echo "== Build (log: $logs/build.log)"
( while sleep 60; do
    echo "$(date +%T) $(free -m | awk '/Mem/{m=$3} /Swap/{s=$3} END{print "ram " m " MiB, swap " s " MiB"}'), disk $(df -h --output=used,avail "$work" | tail -1 | xargs)" >> "$logs/resources.log"
  done ) &
monitor=$!
trap 'kill $monitor 2> /dev/null' EXIT
start=$(date +%s)
"$here/scripts/build.sh" "$work" "$dist" 2>&1 | tee "$logs/build.log"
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
