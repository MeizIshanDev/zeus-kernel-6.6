#!/usr/bin/env bash
# Download the build tools and the pinned sources, then apply our patches.
# usage: sync.sh <workdir>
# ZEUS_VERBOSE=1 shows where everything comes from and download progress, and
# retries failed downloads (scripts/build-local.sh sets it). ZEUS_JOBS sets how
# many projects download at once (default 8; fewer helps on a weak connection).
set -euo pipefail
[ $# = 1 ] || { echo "usage: $0 <workdir>" >&2; exit 2; }

here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$1"
work=$(cd "$1" && pwd)
platform=$work/kernel/platform/kernel-6.6

# lock <name> <column>: 2 = repo, 3 = commit, 4 = path
lock() {
  local value
  value=$(awk -v n="$1" -v c="$2" '$1 == n { print $c }' "$here/sources.lock")
  [ -n "$value" ] || { echo "sources.lock has no entry for $1" >&2; exit 1; }
  echo "$value"
}
verbose=${ZEUS_VERBOSE:-0}
jobs=${ZEUS_JOBS:-8}
say() { [ "$verbose" = 1 ] && echo "$@" >&2 || true; }
raw() {
  local url="https://raw.githubusercontent.com/$(lock "$1" 2)/$(lock "$1" 3)/$2"
  say "  downloading $url"
  curl -fsSL --retry 5 --retry-all-errors "$url"
}
# retry <tries> <command...>
retry() {
  local n=$1 i; shift
  for ((i = 1; i <= n; i++)); do
    "$@" && return 0
    [ $i -lt $n ] && { echo "  failed (try $i of $n), trying again in $((i * 15)) s" >&2; sleep $((i * 15)); }
  done
  return 1
}

echo "== Build tools"
mkdir -p "$work/manifest"
raw platform snippets/kernel-6.6.xml > "$work/kernel-6.6.xml"
python3 "$here/scripts/make_manifest.py" "$work/kernel-6.6.xml" "$work/manifest/default.xml"
git -C "$work/manifest" init -q -b main
git -C "$work/manifest" add default.xml
git -C "$work/manifest" -c user.name=build -c user.email=build@localhost \
  commit -q --allow-empty -m "platform manifest"
cd "$work"
if [ "$verbose" = 1 ]; then
  count=$(grep -c '<project ' "$work/manifest/default.xml")
  echo "  $count projects from https://android.googlesource.com (Kleaf, clang, Bazel and other build tools)"
  echo "  as listed by https://github.com/$(lock platform 2)/blob/$(lock platform 3)/snippets/kernel-6.6.xml"
  echo "  this is the big download (several GB); a repeated run only fetches what's missing"
  python3 - "$work/manifest/default.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
for p in ET.parse(sys.argv[1]).getroot().findall("project"):
    print(f"    {p.get('name')}  ->  {p.get('path')}")
PY
fi
repo init -q -u "file://$work/manifest" -b main --depth=1 --no-clone-bundle
if [ "$verbose" = 1 ]; then
  retry 4 repo sync -c -j"$jobs" --no-tags --no-clone-bundle --force-sync --retry-fetches=5
else
  repo sync -q -c -j8 --no-tags --no-clone-bundle --force-sync --fail-fast
fi
# The tools follow branches upstream, so record what this build really used.
repo manifest -r -o "$work/platform-resolved.xml"

echo "== Pinned sources"
for name in kernel modules devicetrees build; do
  dir=$platform/$(lock "$name" 4)
  commit=$(lock "$name" 3)
  rm -rf "$dir"
  git init -q "$dir"
  url="https://github.com/$(lock "$name" 2).git"
  say "  fetching $url at $commit"
  if [ "$verbose" = 1 ]; then
    retry 4 git -C "$dir" fetch --progress --depth=1 "$url" "$commit"
  else
    git -C "$dir" fetch -q --depth=1 "$url" "$commit"
  fi
  git -C "$dir" checkout -q FETCH_HEAD
  [ "$(git -C "$dir" rev-parse HEAD)" = "$commit" ] || { echo "$name: wrong commit" >&2; exit 1; }
  echo "$name $commit"
  for patch in "$here/patches/$name"/*.patch; do
    [ -e "$patch" ] || continue
    echo "  applying $(basename "$patch")"
    git -C "$dir" apply --index "$patch"
  done
  # A throwaway commit, never pushed, so the kernel version doesn't end in -dirty.
  if ! git -C "$dir" diff --cached --quiet; then
    date=$(git -C "$dir" log -1 --format=%cI)
    GIT_AUTHOR_DATE=$date GIT_COMMITTER_DATE=$date \
      git -C "$dir" -c user.name=build -c user.email=build@localhost commit -q -m "zeus-kernel-6.6 patches"
    echo "  now $(git -C "$dir" rev-parse HEAD)"
  fi
done

echo "== Module lists"
mkdir -p "$work/module-lists"
for f in modules.load modules.load.vendor_boot modules.load.recovery modules.blocklist modules.blocklist.system_dlkm; do
  raw module-lists "$f" > "$work/module-lists/$f"
done
