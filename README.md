# AquaQueue

AquaQueue is an Android-first Flutter application for water-refilling and
delivery booking. Its tagline is **Refill. Book. Relax.**

## Features

- Customer email/password registration, login, password reset, and profile.
- Firestore product catalog, search, product details, and an in-memory cart.
- Pickup and delivery checkout with InstaPay QR or cash payment, required
  delivery address, preferred date/time, and optional map pin.
- Customer-scoped order history, live status timeline, and order QR display.
- Role-gated administrator dashboard, product management, order processing,
  manual QR-payment review, cash confirmation, audit/history display, and QR
  scanner.
- OpenStreetMap maps and optional foreground current-location selection.

Payment-gateway integration and automatic transfer verification, Firebase
Storage, Cloud Functions, push notifications, and rider GPS tracking are not
implemented. InstaPay transfers use the configured static QR and require manual
administrator verification.

## Technology

- Flutter/Dart, Material 3, Provider, and named Navigator routes.
- Firebase Authentication and Cloud Firestore.
- `flutter_map`, OpenStreetMap tiles, Geolocator, `qr_flutter`, and
  `mobile_scanner`.

## Requirements

- Flutter SDK compatible with the Dart constraint in `pubspec.yaml`
  (`^3.13.5`; Phase 8 verification used Flutter 3.47.7 / Dart 3.13.5).
- Android Studio/Android SDK and an Android emulator or device for running the
  app.
- JDK supported by the Android Gradle toolchain (the verified Android Studio
  JBR is used by Flutter here).
- Node.js, Firebase CLI, and JDK 21 or newer for Firebase Emulator Suite tests.

## Setup

1. Install Flutter and Android Studio, then confirm the toolchain:

   ```powershell
   flutter doctor -v
   ```

2. Ensure the project has valid Firebase Android configuration for the
   intended Firebase project. The Android Gradle plugin reads
   `android/app/google-services.json`; Dart startup uses the generated
   `lib/firebase_options.dart`. Do not copy configuration secrets into README,
   issue reports, or screenshots. Do not reconfigure Firebase unless the
   registered Android application ID and project are intentionally changing.
3. In the intended Firebase project, configure Email/Password Authentication,
   Firestore, required rules and indexes, and any trusted administrator
   profiles. The repository rules are local source and are **not confirmed to
   match deployed production rules**.
4. From the repository root, fetch Dart dependencies:

   ```powershell
   flutter pub get
   ```

## Run the application

Start an Android emulator or connect a device, then:

```powershell
flutter devices
flutter run
```

Without an emulator define, normal app startup uses the configured Firebase
project. Use the local emulators to avoid production data while developing.
In one terminal:

```powershell
$env:JAVA_HOME = '<path to JDK 21 or newer>'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
firebase emulators:start --only auth,firestore --project demo-aquaqueue
```

In another terminal:

```powershell
flutter run --dart-define=AQUAQUEUE_USE_FIREBASE_EMULATORS=true
```

The Android emulator connects to the host emulators at `10.0.2.2`. Emulator
mode is restricted to debug builds. See [docs/emulator-testing.md](docs/emulator-testing.md)
for test fixtures and emulator details.

## Tests and analysis

Run Flutter checks:

```powershell
flutter analyze
flutter test --reporter expanded
```

Run the Firestore rules and Auth/Firestore integration suites with Node.js,
Firebase CLI, and JDK 21 or newer:

```powershell
$env:JAVA_HOME = '<path to JDK 21 or newer>'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
npm run test:rules
npm run test:emulator
```

Both emulator scripts use only the `demo-aquaqueue` demo project. Do not change
their project IDs to the production project.

## Android build

Build a local debug APK:

```powershell
flutter build apk --debug
```

The output is `build/app/outputs/flutter-apk/app-debug.apk`. This is a debug
build, not a release candidate. **Do not distribute it as a production build.**

The current Gradle release variant uses the debug signing configuration.
Before preparing a release APK/AAB, the project owner must provide and securely
configure a production signing key, passwords, and key alias outside source
control, then verify the signing setup. See
[docs/android-release-checklist.md](docs/android-release-checklist.md).

## Roles

- Public registration creates customer accounts only.
- Administrators are provisioned through a trusted administrative process;
  their role is read from `users/{uid}`. Do not allow role assignment from the
  public app.
- Customer and administrator capabilities are also restricted by Firestore
  Security Rules; hiding a UI control is not the security boundary.

## Project structure

- `lib/main.dart` — Firebase startup and service wiring.
- `lib/app/` — app composition, route names, and theme.
- `lib/core/` — shared constants, formatters, and widgets.
- `lib/features/` — authentication, customer, products, orders, admin, and QR
  presentation/state.
- `lib/models/` — shared application data models.
- `lib/repositories/` — Firestore/auth data-access boundaries.
- `lib/services/` — application service contracts and implementations.
- `lib/shared/` — shared map widgets.
- `test/` — Flutter tests and Firebase emulator tests.
- `docs/` — phase reports, setup, schema, security, user, and release guides.

## Known limitations

- The cart is in memory and is cleared after successful order submission.
- QR transfer claims require manual administrator verification; cash payment
  confirmation and order status remain separate.
- Customer and administrator order lists currently stream all matching orders
  without pagination; review this as usage grows.
- Map tests do not establish live OpenStreetMap tile availability or physical
  device location behavior. QR widget tests do not establish physical camera
  behavior.
- Production Firestore rules/deployment, live Firebase interaction, and
  production signing have not been verified by the repository test suites.
- Current reports record a non-blocking Firebase Kotlin Gradle Plugin
  compatibility warning during Android builds.

## Documentation

- [Project overview](docs/project-overview.md)
- [System architecture](docs/system-architecture.md)
- [Database design](docs/database-design.md)
- [Security model and deployment boundary](docs/security.md)
- [Customer guide](docs/customer-guide.md)
- [Administrator guide](docs/administrator-guide.md)
- [Android release checklist](docs/android-release-checklist.md)
- [Phase 1–8 reports and audits](docs/)
