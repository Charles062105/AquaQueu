# AquaQueue Phase 3 Report

## 1. Initial audit

The project already contained Firebase initialization, generated Android
Firebase options, Authentication and Firestore services, customer and
administrator screens, Provider state, named routes, profile editing, catalog
search and filters, and a substantial emulator test suite. This phase completed
missing auth recovery and repository boundaries while preserving the existing
screens, product model, navigation, and admin services.

The project dependencies already included `firebase_core`, `firebase_auth`,
`cloud_firestore`, and `provider`. No dependencies were added or removed.
Existing local changes from earlier work were preserved.

## 2. Firebase configuration

- Firebase project: `aquaqueue-af8d3`.
- Firebase Console settings were confirmed by the user: project accessible,
  active Android app, Email/Password enabled, and default Firestore database in
  `nam5`.
- Android application ID and namespace: `com.aquaqueue.app`.
- `android/app/google-services.json` and `lib/firebase_options.dart` already
  exist. The project ID, Android app ID, and package name match the Gradle
  configuration.
- `firebase.json` references the Android app and existing emulator settings.
  Firebase initialization in `lib/main.dart` already completes before
  `runApp`; the existing emulator/debug guards were preserved.
- Firebase CLI is installed. FlutterFire CLI `1.4.1` is globally installed,
  though `flutterfire` is not on PATH; invoke it, if needed, with
  `dart pub global run flutterfire_cli:flutterfire`. Reconfiguration was not
  necessary.
- No Firebase configuration or credentials were created, regenerated, or
  printed in this report.

## 3. Dependencies

`flutter pub get` passed with the existing dependency manifest. No new packages
were needed. Firebase Storage and Cloud Functions were not added.

## 4. Files created

- `lib/models/auth_identity.dart`
- `lib/repositories/auth_repository.dart`
- `lib/repositories/firebase_auth_repository.dart`
- `lib/repositories/customer_profile_repository.dart`
- `lib/repositories/product_repository.dart`
- `lib/repositories/firestore_product_repository.dart`
- `lib/features/authentication/presentation/screens/profile_recovery_screen.dart`
- `test/product_repository_test.dart`
- `docs/phase-3-report.md`

## 5. Files modified

- Startup and dependency wiring: `lib/main.dart`, `lib/app/app.dart`,
  `lib/app/routes.dart`.
- Authentication and recovery: `lib/services/auth_service.dart`,
  `lib/features/authentication/presentation/auth_provider.dart`,
  `lib/features/authentication/presentation/screens/login_screen.dart`,
  `registration_screen.dart`, and `profile_recovery_screen.dart`.
- Customer profile and session cleanup: `lib/services/user_service.dart` and
  `lib/features/customer/presentation/customer_shell.dart`.
- Product retrieval: `lib/services/product_service.dart` and
  `lib/features/customer/presentation/screens/product_catalog_screen.dart`.
- Local Firestore order-create policy: `firestore.rules`.
- Automated tests: `test/test_dependencies.dart`, `test/widget_test.dart`,
  `test/firestore_rules_test.mjs`, `test/emulator/emulator_helpers.mjs`, and
  `test/emulator/integration.test.mjs`.

Pre-existing edits in other files remain untouched.

## 6. Authentication implementation

- Existing named registration and login screens continue using Firebase
  Email/Password Authentication through `FirebaseAuthRepository` and the
  existing `AuthService`/`AuthProvider` interfaces.
- Registration validates required fields, email, password length, and password
  confirmation. Firebase duplicate-email and other Auth errors are surfaced.
- On successful Auth account creation, the profile repository creates
  `users/{authenticatedUid}` with the fixed `customer` role and a server
  `createdAt` timestamp.
- If Firestore profile creation fails after Auth succeeds, the Auth account is
  retained. The app presents a recoverable profile-completion flow; it does not
  repeat account creation or silently discard the failure.
- Login, invalid-credential messaging, loading states, and Firebase sign-out
  remain integrated through Provider. Logout clears the auth/profile state;
  customer-local providers are disposed with the customer shell.
- Login now supports password-reset email requests with validation, loading,
  non-enumerating success messaging, and surfaced errors.

## 7. Customer profile implementation

- `CustomerProfileRepository` handles Firestore reads, creates, and updates;
  the existing `UserService` remains as the application-facing interface.
- Profile document IDs are the authenticated Firebase UIDs. The existing
  deployed rule contract requires profile data fields `fullName`, `email`,
  `phoneNumber`, `address`, `role`, and `createdAt`; the UID is represented by
  the document ID. A client-supplied `uid` field or `updatedAt` field is not
  written because the current rules reject extra fields and permit updates only
  to name, phone, and address.
- Customer profile creation always assigns `customer`; profile role, email, and
  UID cannot be changed through the customer profile update path.
- Missing profiles can be completed only for the currently authenticated UID,
  using that user's Auth email and a transactional create-if-absent. Existing
  or malformed profiles are not overwritten. Invalid roles fail closed.
- The existing profile editing interface now persists only its permitted
  fields through the repository.

## 8. Product retrieval

- The existing catalog and `Product` model are preserved; the catalog's
  existing Provider now receives products from `FirestoreProductRepository`.
- The repository maps the established Firestore schema (`name`, `description`,
  `price`, `category`, `available`, optional `imageUrl`) and rejects malformed
  data. This matches the existing Firestore rules and administrator data
  service; suggested alternative field labels such as `productName` and
  `availability` were not introduced as a second schema.
- Search, category filters, product cards, product details, loading/error/empty
  states, and cart UI remain intact. Catalog copy now describes live products.
- No sample products are automatically seeded or overwritten. Populate
  `products/{productId}` through the already available controlled admin setup
  when a live catalog is needed; no product editing UI or upload flow was added
  by this phase.

## 9. Role management

- Role is read from the authenticated user's Firestore profile.
- Only `customer` and `admin` profiles are accepted. Missing profiles enter
  recovery; malformed profiles and unrecognized roles do not fall through to
  customer or administrator screens.
- Existing `AuthGate` continues to direct admins to the admin shell and
  customers to the customer shell. Customer attempts to open admin named
  routes remain gated.
- Public registration has no administrator role choice. Provision administrator
  accounts and their trusted Firestore role manually in Firebase Console.

## 10. Firestore security rules

- Existing user and product protections were retained: users can read their
  own profile, only permitted profile fields can be updated, customer profile
  creation is fixed to role `customer`, product reads require sign-in, and
  product writes require administrator role.
- Existing order read isolation and administrator-only order updates were
  retained. At Phase 3 completion, local rules denied all order creation;
  Phase 4 supersedes that temporary restriction with the validated order
  creation policy documented in [phase-4-report.md](./phase-4-report.md).
- No production rules were deployed. The Firebase project may still use the
  previously confirmed pre-Phase-3 rules; the deployed state has not been
  re-inspected. Review the current Phase 4 rules and deploy them separately
  before using live ordering:

  ```powershell
  firebase deploy --only firestore:rules --project aquaqueue-af8d3
  ```

- The existing checkout screen and order service were retained. At Phase 3
  completion, the temporary local rule denied checkout writes. Phase 4 adds
  emulator-validated order creation; no production or on-device order write is
  claimed here.
- The future `orders/{orderId}` shape remains:
  `orderId`, `customerId`, `items`, `deliveryType`, `deliveryAddress`,
  `preferredDate`, `preferredTime`, `subtotal`, `deliveryFee`, `totalAmount`,
  `paymentMethod`, `paymentStatus`, `orderStatus`, `createdAt`, and
  `updatedAt`. No Phase 3 order submission or order business logic was added.

## 11. Testing results

- `flutter pub get` — passed; existing dependencies resolved.
- `flutter analyze` — passed with no issues.
- `flutter test --reporter expanded` — passed, all 125 tests.
- Firebase Auth and Firestore Emulator tests — passed, all 71 Node tests,
  including email/password emulator registration and sign-in, duplicate and
  invalid login rejection, password-reset request, customer profile
  create/update/role constraints, product reads, Phase 3 customer order-write
  denial, order read isolation, and existing administrator rule scenarios.
- Emulator tests used `demo-aquaqueue` only, not the production project. The
  system Java was version 17, below Firebase CLI's required Java 21; tests ran
  successfully using Android Studio's bundled JBR via a process-local
  `JAVA_HOME`.
- `flutter build apk --debug` — passed and produced
  `build/app/outputs/flutter-apk/app-debug.apk`. Gradle emitted a
  non-blocking Firebase Kotlin Gradle Plugin future-compatibility warning.
- `flutter devices` — no authorized devices were available. Android emulator
  launch and live app interaction remain unverified. A Dart Tooling Daemon
  hot-restart was attempted, but no running Flutter app was connected.
- Emulator rule tests verify the local rules; they do not prove the revised
  rules have been deployed to Firebase.

## 12. Remaining issues and manual setup

1. Review and approve the Phase 4 order-create validation rules described in
   [phase-4-report.md](./phase-4-report.md). The local Phase 4 rules have not
   been deployed; do not assume the deployed rules match the repository.
2. Provision administrators manually in Firebase Console; never set
   administrator role through public registration.
3. Add initial product documents only when needed. Use the existing rule/schema
   fields listed above and avoid duplicate IDs. No automatic seeding was added.
4. Start an Android emulator that appears in `flutter devices` to verify
   Firebase initialization and UI interaction on-device.
5. Firebase/Kotlin Gradle Plugin migration and Android SDK XML-version warnings
   are non-blocking toolchain follow-ups; the debug APK builds successfully.

## 13. Phase 1/2 preservation

Existing Phase 1 theme and shared widgets, Phase 2 customer and admin screens,
named navigation, in-memory cart, models, and test coverage were preserved.
The product catalog remains the same UI but reads through the Firestore-backed
repository. Phase 4 implementation is documented separately.
