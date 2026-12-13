#!/usr/bin/env bash
# Build the kernel, modules and device trees for zeus with Kleaf.
# usage: build.sh <workdir> <dist dir>
set -euo pipefail
[ $# = 2 ] || { echo "usage: $0 <workdir> <dist dir>" >&2; exit 2; }

work=$(cd "$1" && pwd)
mkdir -p "$2"
dist=$(cd "$2" && pwd)
prefix=kernel/platform/kernel-6.6

# Kleaf wants a list of every project in the tree. The four pinned sources
# aren't managed by repo, so add them.
{
  echo '<manifest>'
  sed -n "s|^$prefix/\(.*\)\$|  <project path=\"\1\" />|p" "$work/.repo/project.list"
  for p in kernel modules devicetrees build; do
    echo "  <project path=\"vendor/xiaomi/sm8450-$p\" />"
  done
  echo '  <project path="vendor/oplus-sm8750" />'
  echo '</manifest>'
} > "$work/kleaf-manifest.xml"

# Same command LineageOS and RisingOS use (vendor/lineage/build/tasks/kernel.mk).
cd "$work/$prefix"
./tools/bazel run \
  --experimental_convenience_symlinks=ignore \
  --cpu=arm64 \
  --repo_manifest="$PWD:$work/kleaf-manifest.xml" \
  --config=stamp \
  --//vendor/xiaomi/sm8450-modules/qcom/opensource/audio-kernel:target_product=zeus \
  //vendor/xiaomi/sm8450-build:sm8450_dist \
  -- --destdir="$dist"
