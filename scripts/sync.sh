#!/usr/bin/env bash
# Download the build tools and the pinned sources, then apply our patches.
# usage: sync.sh <workdir>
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
raw() { curl -fsSL --retry 5 "https://raw.githubusercontent.com/$(lock "$1" 2)/$(lock "$1" 3)/$2"; }

echo "== Build tools"
mkdir -p "$work/manifest"
raw platform snippets/kernel-6.6.xml > "$work/kernel-6.6.xml"
python3 "$here/scripts/make_manifest.py" "$work/kernel-6.6.xml" "$work/manifest/default.xml"
git -C "$work/manifest" init -q -b main
git -C "$work/manifest" add default.xml
git -C "$work/manifest" -c user.name=build -c user.email=build@localhost \
  commit -q --allow-empty -m "platform manifest"
cd "$work"
repo init -q -u "file://$work/manifest" -b main --depth=1 --no-clone-bundle
repo sync -q -c -j8 --no-tags --no-clone-bundle --force-sync --fail-fast
# The tools follow branches upstream, so record what this build really used.
repo manifest -r -o "$work/platform-resolved.xml"

echo "== Pinned sources"
for name in kernel modules devicetrees build; do
  dir=$platform/$(lock "$name" 4)
  commit=$(lock "$name" 3)
  rm -rf "$dir"
  git init -q "$dir"
  git -C "$dir" fetch -q --depth=1 "https://github.com/$(lock "$name" 2).git" "$commit"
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
