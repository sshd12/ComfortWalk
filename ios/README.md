# ComfortWalk for iPhone and Apple Watch

[Welcome](Previews/Welcome.png) · [Routes](Previews/Route.png) · [Elevation](Previews/Elevation.png) · [Watch](Previews/Watch.png)

Open `ios/ComfortWalk.xcodeproj` in Xcode 26 or later with the iOS and watchOS platforms installed. Select ComfortWalk and run on an iPhone simulator. For physical devices, select your team in Signing & Capabilities for both targets. The SwiftUI app uses the hosted routing service configured in ComfortWalk/Info.plist.

### Apple Watch

Use the same signing team for ComfortWalk and ComfortWalkWatch. Run the phone app and install ComfortWalk through the paired iPhone’s Watch app if needed (watchOS 10 or later). Open ComfortWalk on the watch and use **Test tap** before starting a walk. Start navigation on the phone and keep it nearby.

The watch displays the upcoming turn or mapped crossing. It requests a directional tap for turns or a maneuver tap for crossings within 25 m. Nearby turns and crossings share an alert. Crossing data may be incomplete and carries no signal timing. Check traffic and pedestrian signals yourself.

For locked-phone use, expand **Comfort route settings** before starting, enable **Lock screen alerts**, allow notifications and enable mirroring in the Watch app. This keeps phone GPS active during navigation until arrival or End. When the watch cannot play a live tap, the phone requests a notification instead. Delivery depends on device state and notification settings. Test on a paired device because Simulator cannot reproduce physical taps.

### Native checks

From the repository root run `bash scripts/test-swift.sh` for offline checks. Add `--live` to test the hosted service with sample San Francisco locations.

## App Store preparation

See [listing copy](AppStore/Listing.md) and the [release checklist](AppStore/Release.md). Store screenshots are grouped by device under AppStore. The [support site](https://sshd12.github.io/ComfortWalk/) and [privacy policy](https://sshd12.github.io/ComfortWalk/privacy.html) use the static files in Support. Publish changes to the root of the dedicated gh-pages branch. Changes on main alone do not deploy these pages.

Run `bash scripts/check-apple-archive.sh /path/to/ComfortWalk.xcarchive` to check the embedded watch, version numbers, privacy manifest and location declarations. This check does not validate signing.
