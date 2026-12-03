# AquaQueue Phase 3 Readiness Report

## Summary

**Historical status:** this read-only audit initially awaited Firebase Console
verification. The user subsequently confirmed Email/Password is enabled, the
default database exists, and deployed rules matched the repository rules before
Phase 3 work began. Phase 3 implementation and verification are documented in
[phase-3-report.md](./phase-3-report.md). The audit details below record what
the CLI itself could and could not establish.

No Phase 3 code or Firebase resources were changed by this audit.

## Findings

### Firebase project and Android app

- Firebase project: `aquaqueue-af8d3`.
- Firebase CLI: available, version `15.35.0`; project listing succeeded and
  reported the target project as active.
- Registered Firebase Android app: active; app ID
  `1:567327080511:android:4710c773ea52907013388a`.
- Android application ID and namespace: `com.aquaqueue.app`.
- The package name and app ID in `android/app/google-services.json` match the
  Android Gradle configuration and Firebase app registration.
- Google Services Gradle plugin is declared in
  `android/settings.gradle.kts` and applied in `android/app/build.gradle.kts`.
- `lib/firebase_options.dart` exists, is FlutterFire-generated, and contains
  matching Android project/app identifiers. Other platforms are not configured;
  Android is the stated target.
- `firebase.json` maps the same project and app identifiers to
  `android/app/google-services.json` and `lib/firebase_options.dart`.
- `.firebaserc` is absent. This is not blocking for the checked commands, which
  used `--project aquaqueue-af8d3` explicitly.

### CLI availability

- Firebase CLI: available (`firebase --version` → `15.35.0`).
- FlutterFire CLI: globally installed (`dart pub global list` → `flutterfire_cli
  1.4.1`); the `flutterfire` executable is not on PATH. It can be invoked as
  `dart pub global run flutterfire_cli:flutterfire`.
- Google Cloud CLI (`gcloud`): unavailable. It was not required to verify the
  Android app registration or Firestore database.

### Firebase Authentication

- `firebase_auth` and `firebase_core` are already declared dependencies.
- `lib/main.dart` initializes the configured Firebase app and constructs the
  existing Firebase Auth service.
- `lib/services/auth_service.dart` already implements email/password
  registration, sign-in, sign-out, and auth-state observation.
- Firebase project access and Android app configuration are verified, but the
  Email/Password sign-in provider's enabled status was not established by the
  CLI audit. Do not treat this as proof that production sign-in is ready.

### Cloud Firestore

- `cloud_firestore` is already declared and used by existing user, product,
  order, and administrator services.
- `firebase firestore:databases:list --project aquaqueue-af8d3 --json`
  succeeded. It reports an existing default Native Firestore database in
  `nam5` (multi-region US), Standard edition.
- `firestore.rules` and `firestore.indexes.json` are present and referenced by
  `firebase.json`. The rules source defines access for users, products, and
  orders, plus administrative and audit collections.
- The database's existence is verified; the deployed rules/index state and
  application data/seed state were not verified or changed.

### Existing dependencies and Firebase-related code

- Existing relevant dependencies: `firebase_core`, `firebase_auth`,
  `cloud_firestore`, and `provider`. `flutter_map`, `latlong2`, and `geolocator`
  are also already present. No dependency was added or removed.
- Production startup wires Firebase-backed auth, user, product, order, and
  administrator services into the existing app.
- `AQUAQUEUE_USE_FIREBASE_EMULATORS` selects the local Auth and Firestore
  emulators in debug builds. Firebase emulator configuration is present in
  `firebase.json`; emulator project configuration in the npm test scripts uses
  `demo-aquaqueue`.
- There are existing emulator seed/integration and Firestore-rules tests. They
  were not run as part of this read-only readiness audit.

## Firebase Console verification recorded after this audit

The user confirmed the project/app access, Email/Password provider, default
Firestore database, and deployed rules alignment in the Phase 3 request. The
repository rules were then changed during Phase 3 to deny order creation. Phase
4 has since replaced that temporary local denial with emulator-tested,
product-and-total-validated customer order creation. The Phase 4 rules have not
been deployed, and the deployed Firebase rules have not been re-inspected.

Review [phase-4-report.md](./phase-4-report.md) and the complete local
`firestore.rules` before any deployment. Do not assume the deployed rules match
the current repository or contain the Phase 4 order validation.

Do not share service-account keys, access tokens, or other credentials to
complete these checks. Do not rerun `flutterfire configure` merely to verify
the current Android setup; the generated Android configuration already matches.

## Conditional Phase 3 implementation plan

After confirming the Console checks above:

1. Review the existing Firebase-backed auth and user-profile flow and identify
   only missing Phase 3 behavior; avoid duplicating the current services.
2. Add or adjust focused tests for the verified auth/profile scenarios using
   the existing fake services and Firebase emulator tests.
3. Verify Firestore rules against the user/profile flows and existing emulator
   rule tests before any production deployment.
4. Run targeted Flutter tests and emulator tests, then `flutter analyze`.
5. Verify the app on an Android device/emulator when one is available.

This is a readiness plan only. No Phase 3 or Phase 4 implementation was started.

## Git and preservation

The audit preserved the pre-existing working-tree changes. At inspection time,
modified files included `README.md`, Android debug/Gradle configuration,
`docs/emulator-testing.md`, `docs/phase-1-report.md`, `lib/core/constants/app_colors.dart`,
`lib/main.dart`, `pubspec.yaml`, `test/app_test.dart`, and
`test/emulator/integration.test.mjs`. No attempt was made to revert or rewrite
them. This report is the only file created by this readiness audit.

## Testing and verification limitations

- Firebase CLI project listing and Android app listing succeeded.
- Firestore database listing succeeded and found `(default)` in `nam5`.
- No live Authentication sign-in was attempted, to avoid creating or changing
  accounts; provider enablement must be confirmed in Console.
- No emulator, Firestore rules test, or emulator integration test was run during
  this audit. Previous Phase 1 work recorded that Android emulators were offline;
  a live app launch remains unverified until `flutter devices` reports an
  available device.
- This report contains only CLI-reported identifiers and does not include API
  keys or credentials.
