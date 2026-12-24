#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
optimisation=-Onone
if [[ $# == 1 && "$1" == --measure ]]; then
  optimisation=-O
elif [[ $# != 0 ]]; then
  echo "Usage: $0 [--measure]" >&2
  exit 2
fi
mkdir -p build
tmp=$(mktemp -d "$PWD/build/test.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
swiftc "$optimisation" -parse-as-library -swift-version 5 -target arm64-apple-macos15.0 \
  -module-cache-path "$PWD/build/ModuleCache" Profiles.swift Performance.swift SetupProgress.swift AppInstall.swift Core.swift Installer.swift Shaders.swift Store.swift Language.swift OpenApps.swift Tests/*.swift -o "$tmp/check"
"$tmp/check" "$tmp" "$@"
