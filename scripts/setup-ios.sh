#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodebuild >/dev/null || { echo "Install Xcode 26 or newer." >&2; exit 1; }
open ios/ComfortWalk.xcodeproj
