#!/bin/bash
# check.sh <before metal-bridge.sh> <after metal-bridge.sh> <dir of tools/metal/bridge> [bench]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); before=$1; after=$2; inc=$3
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for arch in arm64 x86_64; do
  for v in before after; do
    src=${!v}
    mkdir -p "$tmp/$v"
    { sed -n '/^static void prune_empty_tex_heaps(void);/,/^\/\/ The converter.s C API/p' "$src" | grep -vE 'shadow-blur.h|^static void conc_drop'
      sed -n '/^#include "tex-census.h"/,/^\/\/ 20: the device/p' "$src"; } > "$tmp/$v/extracted.h"
    /usr/bin/clang -O2 -Wall -Wno-unused-function -fobjc-arc -arch $arch -mmacosx-version-min=15.0 -I"$tmp/$v" -I"$inc" \
      "$here/heap-hints.m" -framework Metal -framework Foundation -o "$tmp/$v/$arch"
  done
  export WINMAC_METAL_MEMLOG=1 # as the launcher
  if [ "${4:-}" = bench ]; then
    for r in 1 2 3; do for v in before after; do echo "$arch $v:"; WINMAC_METAL_TEX_HEAP_CACHE=1 "$tmp/$v/$arch" bench 2>/dev/null; done; done
    continue
  fi
  WINMAC_METAL_TEX_HEAP_CACHE=0 "$tmp/before/$arch" 2>/dev/null > "$tmp/nocache"
  WINMAC_METAL_TEX_HEAP_CACHE=1 "$tmp/before/$arch" 2>/dev/null > "$tmp/old"
  WINMAC_METAL_TEX_HEAP_CACHE=1 "$tmp/after/$arch" 2>/dev/null > "$tmp/new"
  cat "$tmp/new"
  cmp "$tmp/nocache" "$tmp/new"
  cmp "$tmp/old" "$tmp/new"
  echo "$arch: before, after and no cache agree"
  WINMAC_METAL_TEX_HEAP_CACHE=1 "$tmp/after/$arch" threads 2>/dev/null
done
