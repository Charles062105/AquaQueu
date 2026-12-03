# AquaQueue Phase 9 Initial Audit

## Audit boundary

This audit was completed before any Phase 9 edits. The worktree already
contained numerous modified and untracked application, test, and Phase 1–8
documentation files. Those pre-existing changes were left untouched. No
secrets or Firebase API key values are reproduced here.

## Android application and version

- Application ID and namespace: `com.aquaqueue.app`.
- App label: `AquaQueue`.
- `pubspec.yaml` version: `1.0.0+1` (Android version name `1.0.0`, version
  code `1`).
- Minimum and target SDK use Flutter Gradle plugin defaults; the Phase 8 local
  merged build reported min SDK 24 and target SDK 36. They are not pinned in
  `android/app/build.gradle.kts`.
- Compile SDK and NDK also use Flutter Gradle plugin defaults; Phase 8's local
  environment reported compile SDK 36 and NDK `28.2.13676358`.
- Java/Kotlin bytecode target is 17. Gradle wrapper, Android Gradle Plugin,
  and Kotlin plugin versions were previously inspected as 9.3.1, 9.1.0, and
  2.4.0 respectively; confirm again with the selected release toolchain when
  signing is available.

## Signing and Gradle configuration

- `android/app/build.gradle.kts` has no dedicated release signing config.
- Its `release` build type explicitly uses Gradle's `debug` signing config.
- No dedicated production keystore or signing credentials were found in the
  inspected repository paths.
- `android/gradle.properties` contains general Gradle/Android settings, not
  release signing configuration.
- `android/.gitignore` already excludes `key.properties`, `*.jks`, and
  `*.keystore`; `android/key.properties` and an Android keystore path are
  ignored by these rules. Do not remove these exclusions or add secrets to
  tracked files.
- A production signing identity must be supplied or created by the project
  owner. Per the release instructions, work stops here until that prerequisite
  is fulfilled; no signing credentials were generated or inferred.

## Firebase configuration and production verification

- Repository references identify project `aquaqueue-af8d3` and Android app
  package `com.aquaqueue.app`. The checked-in Android Google Services config
  and FlutterFire metadata are internally associated with those identifiers.
  Sensitive config values are intentionally omitted.
- `lib/main.dart` uses generated Firebase options for normal startup. Emulator
  selection is behind `AQUAQUEUE_USE_FIREBASE_EMULATORS` and explicitly
  rejected outside debug mode.
- `firebase.json` points to repository `firestore.rules` and
  `firestore.indexes.json` and declares local Auth/Firestore emulator
  endpoints.
- Repository rules contain role checks for customer/admin operations, owner
  checks for customer data, administrator-only product writes and order
  processing, immutable audit/history writes, and a deny-by-default catch-all.
- `firestore.indexes.json` includes the customer order-history composite index
  and the dashboard order-status/payment/amount composite index.
- No authenticated Firebase production-console or project-admin evidence was
  available in this audit. Production Authentication providers, active
  Firestore database, deployed rules, deployed indexes, app registration in
  the live project, and runtime access were therefore **not verified**.
  Repository configuration does not prove production state.
- No production Firebase rules/configuration were deployed or changed.

## Android permissions and available device

- Main manifest requests INTERNET, ACCESS_COARSE_LOCATION, and
  ACCESS_FINE_LOCATION.
- The Phase 8 merged debug manifest showed CAMERA contributed by
  `mobile_scanner`; confirm the merged release manifest during a future
  release build.
- The debug manifest has emulator-only cleartext/Firebase initialization
  overrides; these are not declarations in the main manifest.
- `flutter devices` found one Android emulator (Android 17/API 37) and no
  physical device. Camera, GPS, map tiles, installation, and upgrade behavior
  on physical hardware have not been tested.

## Release status and required next action

The current release signing setup is not safe for distribution because it
uses the debug key. Do not run release APK/AAB builds or treat them as signed
release artifacts. The owner must securely provide or create a dedicated
release keystore and arrange non-repository secret delivery before the
release-specific work can continue.

After that prerequisite, verify the signing setup, compare production
Firebase state through an authorized owner, run the emulator suites, perform
physical-device checks, and build/verify release APK and AAB artifacts. None
of these post-gate steps are claimed as completed by this audit.

