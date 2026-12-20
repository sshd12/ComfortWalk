#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(mktemp -d)
xcrun swiftc -module-cache-path "$build/modules" ios/ComfortWalk/{WalkAPI,Directions,WatchCue}.swift ios/Tests/WalkChecks.swift -o "$build/WalkChecks"
"$build/WalkChecks" "$@"
