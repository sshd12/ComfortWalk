# ComfortWalk for Android

This Android client packages the mobile React and MapLibre interface with Capacitor. It uses the hosted ComfortWalk service for route planning, native location updates, and Android notifications. The website at the repository root builds separately.

## Try a walk

Install the debug APK from the **Android APK** workflow for testing. Allow precise location or choose a starting point on the map. Select a route, start directions, and allow notifications for upcoming turns and mapped crossings. Keep ComfortWalk open during navigation. Android notification settings control vibration and mirroring to a paired Wear OS watch. There is no separate watch app.

A turn and crossing within 10 m share one alert. Alerts start within 25 m and require a recent, accurate GPS fix. Crossings may be missing or incorrectly mapped. Check traffic and signals yourself.

## Build locally

Use Node 24, JDK 21 and Android SDK platform 36. Set ANDROID_HOME or configure the SDK in Android Studio. From this directory run

    npm ci
    npm test
    npm run apk

The debug APK is at `android/app/build/outputs/apk/debug/app-debug.apk`. For Android Studio, run `npm run sync` followed by `npm run open`. Sync after editing the web interface. The app targets Android 7.0 and later and needs an up-to-date WebView with WebGL 2. Map tiles, search, and routing require internet access.

To use another routing service, define VITE_API_BASE_URL in an untracked .env.local file before syncing. Use a public HTTPS origin without the /api suffix. Never include secrets in client configuration.
