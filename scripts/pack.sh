#!/usr/bin/env bash
# Collect what the phone needs from a finished build.
# usage: pack.sh <workdir> <dist dir> <payload dir>
#
# The phone has no system_dlkm partition, so those modules go into vendor_dlkm
# with the rest and one dependency list covers them all.
set -euo pipefail
[ $# = 3 ] || { echo "usage: $0 <workdir> <dist dir> <payload dir>" >&2; exit 2; }

work=$(cd "$1" && pwd)
dist=$(cd "$2" && pwd)
rm -rf "$3"
mkdir -p "$3"
out=$(cd "$3" && pwd)
lists=$work/module-lists
tools=$work/kernel/platform/kernel-6.6/prebuilts/kernel-build-tools/linux-x86/bin
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# One bare module name per line: no comments, paths or .ko
names() { sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' -e 's|.*/||' -e 's/\.ko$//' "$@"; }

# modules <out dir> <path on the phone> <names to include> <names to load>
modules() {
  local dest=$1 mount=$2 include=$3 load=$4 root=$tmp/depmod name
  rm -rf "$root"
  mkdir -p "$dest" "$root/lib/modules/0.0/$mount"
  while read -r name; do
    [ -f "$dist/$name.ko" ] || { echo "$name.ko was not built" >&2; exit 1; }
    cp "$dist/$name.ko" "$dest/"
    cp "$dist/$name.ko" "$root/lib/modules/0.0/$mount/"
  done < "$include"

  depmod -ae -F "$dist/System.map" -b "$root" 0.0 2> "$tmp/depmod.err" || { cat "$tmp/depmod.err" >&2; exit 1; }
  cat "$tmp/depmod.err" >&2
  if grep -q 'needs unknown symbol' "$tmp/depmod.err"; then
    echo "modules for /$mount need symbols this kernel does not have" >&2
    exit 1
  fi
  # Android's modprobe wants absolute paths here.
  sed -E 's#(^| )([^ :]+\.ko)#\1/\2#g' "$root/lib/modules/0.0/modules.dep" > "$dest/modules.dep"
  cp "$root/lib/modules/0.0/modules.alias" "$root/lib/modules/0.0/modules.softdep" "$dest/"
  cp "$load" "$dest/modules.load"
}

[ -f "$dist/System.map" ] || { echo "no System.map in the build output" >&2; exit 1; }
system_list=$dist/system_dlkm.modules.load
[ -f "$system_list" ] || system_list=$dist/gki_system_dlkm_modules_arm64
[ -f "$system_list" ] || { echo "no system_dlkm module list in the build output" >&2; exit 1; }

names "$lists/modules.load.vendor_boot" > "$tmp/boot.load"
modules "$out/vendor_boot_modules" lib/modules "$tmp/boot.load" "$tmp/boot.load"

find "$dist" -maxdepth 1 -name '*.ko' -printf '%f\n' | sed 's/\.ko$//' | sort > "$tmp/all"
# Vendor order first: msm_sysstats has to load before the others.
# Then GKI's system_dlkm modules, then ours (oplus/modules.load).
{ names "$lists/modules.load"; names "$system_list"; names "$here/oplus/modules.load"; } | awk '!seen[$0]++' > "$tmp/dlkm.load"
modules "$out/vendor_dlkm_modules" vendor_dlkm/lib/modules "$tmp/all" "$tmp/dlkm.load"
cat "$lists/modules.blocklist" "$lists/modules.blocklist.system_dlkm" > "$out/vendor_dlkm_modules/modules.blocklist"

# Recovery runs on this kernel too, so make_images.py adds its modules.
cp "$lists/modules.load.recovery" "$out/"
cp "$dist/Image" "$out/Image"
mapfile -t dtbs < <(find "$dist" -maxdepth 1 -name '*.dtb' | sort)
mapfile -t dtbos < <(find "$dist" -maxdepth 1 -name '*.dtbo' | sort)
[ ${#dtbs[@]} -gt 0 ] && [ ${#dtbos[@]} -gt 0 ] || { echo "no device trees in the build output" >&2; exit 1; }
printf '  %s\n' "${dtbs[@]##*/}" "${dtbos[@]##*/}"
printf '%s\n' "${dtbos[@]##*/}" | grep -q '^zeus-' || { echo "no zeus overlay was built" >&2; exit 1; }
cat "${dtbs[@]}" > "$out/dtb"
"$tools/mkdtboimg" create "$out/dtbo.img" --page_size=4096 "${dtbos[@]}"

for f in "$dist"/.config "$dist"/*config*; do [ -f "$f" ] && cp "$f" "$out/kernel-${f##*/}"; done
(cd "$out" && find . -type f ! -name SHA256SUMS | sort | xargs sha256sum > SHA256SUMS)
du -sh "$out"/*
