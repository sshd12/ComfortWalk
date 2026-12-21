#!/usr/bin/env bash
# Inspect the built products. Does not verify signing or App Store eligibility.
set -euo pipefail
archive=${1:?Pass the path to ComfortWalk.xcarchive}
phone="$archive/Products/Applications/ComfortWalk.app"
watch="$phone/Watch/ComfortWalkWatch.app"
read_key() {
  /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"
}
for product in "$phone" "$watch"; do
  plutil -lint "$product/Info.plist"
  test -f "$product/$(read_key "$product" CFBundleExecutable)"
  test -f "$product/Assets.car"
done
bundle=$(read_key "$phone" CFBundleIdentifier)
[[ "$(read_key "$watch" WKCompanionAppBundleIdentifier)" == "$bundle" ]]
[[ "$(read_key "$watch" CFBundleIdentifier)" == "$bundle".* ]]
for key in CFBundleShortVersionString CFBundleVersion; do
  [[ "$(read_key "$phone" "$key")" == "$(read_key "$watch" "$key")" ]]
done
test -n "$(read_key "$phone" NSLocationWhenInUseUsageDescription)"
read_key "$phone" UIBackgroundModes | grep -q location
manifest="$phone/PrivacyInfo.xcprivacy"
plutil -lint "$manifest"
/usr/libexec/PlistBuddy -c 'Print :NSPrivacyAccessedAPITypes' "$manifest" | grep -q CA92.1
echo "Archive structure verified for $bundle with Apple Watch companion."
