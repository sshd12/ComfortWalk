# Release handoff

This is a preparation package. The account holder must verify disclosures and approve the final listing before submission. No Apple credentials, signing keys or personal contact information belong in the repository.

## Check before review

- Confirm name availability, free pricing, territories, age-rating questionnaire, rights to all map and image content, export compliance and App Review contact information. Confirm which device sizes the store requires and select matching unedited screenshots. Use Listing.md as copy.
- Confirm the production service version and log retention, including Google Cloud request URLs, access restrictions, deletion process, hosting providers and Photon. Provide a monitored private support channel for sensitive requests. Update the policy and check both public URLs after changes.
- The iOS target declares UserDefaults for its own settings (CA92.1). Generate and review the archive privacy report. The manifest does not complete the App Store privacy questionnaire.
- Review precise location (search bias, endpoints, pins), coarse location (cache keys), search history (typed searches), preferences and any diagnostic or identifier data retained by the server or providers. Evaluate each for retention, linkage and use. No advertising or cross-app tracking was identified in the native code. Do not claim no collection based solely on the absence of accounts.
- Test location denied, approximate and precise. Plan a walk without GPS. Test small screens and landscape, iPad layout, VoiceOver, large text, network failure, alternate routes, sliders, elevation, GPS loss, and ending a walk. Verify that background updates end on arrival or End and are disabled without opt-in. On a paired watch check left, right, crossing, alert deduplication, wrist down and reconnect. Simulator images do not prove physical haptics.
- Both targets need the same authorized team. Phone bundle ID com.comfortwalk.navigation, companion com.comfortwalk.navigation.watchkitapp. Keep WKCompanionAppBundleIdentifier aligned. Version 1.0, build 1 only if unused. Verify a signed device archive and run TestFlight testing before release. A local unsigned archive cannot be uploaded.
