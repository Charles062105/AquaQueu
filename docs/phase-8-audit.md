# AquaQueue Phase 8 Documentation and Release Audit

## Scope and worktree preservation

This audit records the repository before Phase 8 documentation updates. The
worktree already contains modified files and untracked Phase 3–7 documents,
source files, tests, and `task.json`; none were reverted. No application source,
Firebase rules, or Android build configuration was changed during this audit.
Firebase configuration references were inspected without printing or copying
API keys or other Firebase configuration values.

## Existing documentation

- `README.md`: short project introduction, basic commands, partial structure.
- `docs/project-overview.md` and `docs/system-architecture.md`: current
  feature and architecture summaries.
- `docs/database-design.md`: Firestore schema, rules, and metrics summary.
- `docs/firebase-product-seed.md`: manual, illustrative product/admin setup
  procedure.
- `docs/emulator-testing.md`: local Auth/Firestore emulator commands and
  fixture warnings.
- `docs/development-roadmap.md`: phase roadmap.
- `docs/phase-1-report.md` through `docs/phase-7-report.md`, with phase audits
  and the Phase 3 readiness report: historical implementation and verification
  records.

The reports contain useful per-phase history; this phase will link to them
rather than copy their full narratives into README. Missing operational guides
are a verified-field database reference, a security/deployment boundary
reference, customer and administrator user manuals, and an Android release
checklist.

## Outdated or inconsistent documentation

- README had been updated in Phase 7 and was not wholly stale, but it lacked
  environment prerequisites, Android build instructions, role details, folder
  overview, and explicit Firebase configuration/run steps.
- `docs/database-design.md` predates QR and Phase 6 audit details. Its order
  fields omit `qrReference` and some status/payment timestamps; status history
  and admin action schemas omit fields now written by Phase 6. It describes
  indexes as deployed without current deployment evidence.
- `docs/development-roadmap.md` makes unsupported production-deployment
  statements about rules/indexes and presents QR functionality as absent from
  its completed phase descriptions.
- `docs/project-overview.md` and `docs/system-architecture.md` were revised in
  Phase 7, but need links to the detailed data and security references for
  handover.
- Phase 1–7 reports are historical records and contain phase-time statements
  (including “not started,” earlier test counts, and earlier behavior) that
  should not be rewritten as though they were current-state docs.
- `docs/firebase-product-seed.md` includes a manual Console administrator
  provisioning procedure. It uses no credentials, but must be paired with the
  warning that deployed rules/production state need independent review.

## Configuration and release concerns found

- Package name is `aquaqueu`; Android application ID and namespace are
  `com.aquaqueue.app`. The launcher label is `AquaQueue`.
- `pubspec.yaml` declares version `1.0.0+1`; Android Gradle reads version name
  and code from Flutter's pubspec-derived values.
- Android `compileSdk`, `minSdk`, `targetSdk`, and NDK are delegated to the
  installed Flutter Gradle plugin rather than pinned in `app/build.gradle.kts`;
  record the effective values from the local build environment, not guessed
  values.
- Main manifest declares INTERNET and foreground coarse/fine location
  permissions. It does not declare camera permission directly; verify the
  merged manifest for the scanner plugin before documenting the effective
  permission set.
- Debug manifest alone permits cleartext and removes automatic Firebase
  initialization for emulator use; profile/main manifests do not opt into
  this debug-only behavior.
- Firebase initialization uses generated Android configuration for normal
  startup and an explicitly guarded debug emulator configuration. Firebase
  project/app reference files exist; their secret-like values must not be
  reproduced in documentation.
- Release build configuration explicitly sets the release variant's signing
  config to Gradle's **debug** signing config. No production release keystore
  configuration is present in `app/build.gradle.kts`. A debug-key-signed
  release artifact is not suitable for controlled distribution or Play
  submission. Do not invent signing material or report such an artifact as a
  signed release.
- Android uses Java/Kotlin 17 bytecode settings and Android Gradle Plugin
  9.1.0, Kotlin plugin 2.4.0, and Gradle 9.3.1. Prior debug builds emit
  Firebase Kotlin Gradle Plugin compatibility and Java native-access
  warnings; the debug build succeeds.
- Emulator instructions require Node.js, Firebase CLI, and JDK 21+ with
  Android Studio's Java runtime available in this environment. No emulator
  deployment command targets the production project.

## Outstanding verification limitations

- Phase 7 reports 149 Flutter tests, 74 rules tests, and 17 integration tests.
  Phase 8 must rerun these and record exact results.
- Production Firestore rules have not been compared with repository rules or
  deployed. Production Auth settings, live customer/admin sessions, live map
  tiles/GPS, and physical camera behavior are not established by emulator or
  widget tests.
- No production signing keystore or private signing configuration is available
  or should be requested for this documentation pass.
- Effective Android SDK values and merged manifest permissions need local
  build-output inspection before finalizing the release checklist.

## Recommended Phase 8 changes

1. Replace README with verified setup, feature, role, test, build, and limitation
   instructions; keep credentials and Firebase values out.
2. Update the existing database schema document rather than duplicating it;
   add a linked security/deployment reference with explicit repository-versus-
   production boundaries.
3. Add concise customer and administrator manuals that describe only existing
   app functionality.
4. Add an Android release checklist with effective build values, permissions,
   debug/release distinctions, and the requirement for owner-provided release
   signing.
5. Attempt a release bundle only if a production release signing setup is
   actually configured. The currently inspected Gradle configuration is not
   safe for that release attempt; record the reason and do not treat a
   debug-key-signed variant as a release candidate.
6. Rerun the required full Flutter/emulator verification, debug APK build,
   hot restart where connected, and diff checks. No Firebase deployment or
   application logic change is proposed.

## Audit follow-through and verification

The audit was completed before the README/schema and handover documentation
edits. Follow-up inspection confirmed the local debug merged manifest includes
`CAMERA` from `mobile_scanner`, in addition to the main manifest's network and
foreground location permissions. The local merged build values are min SDK
24 and target SDK 36; compile SDK 36 and NDK 28.2.13676358 are the installed
Flutter plugin/environment values, not project-pinned settings.

Phase 8 validation completed:

- `flutter pub get`: passed; 14 packages have newer versions outside current
  dependency constraints.
- `flutter analyze`: passed with no issues.
- `flutter test --reporter expanded`: passed, 149 tests.
- `npm run test:rules`: passed, 74 tests using the `demo-aquaqueue` emulator.
- `npm run test:emulator`: passed, 17 tests using the `demo-aquaqueue`
  emulators.
- `flutter build apk --debug`: passed; the build emitted Java native-access
  and Flutter/Kotlin Gradle Plugin compatibility warnings.
- `flutter devices`: one Android 17 (API 37) emulator was available; no
  physical device test was performed.
- `git diff --check`: passed. Git reported existing LF/CRLF normalization
  warnings for `macos/Flutter/GeneratedPluginRegistrant.swift` and
  `pubspec.lock`; no whitespace errors were reported.
- Handover documentation relative Markdown links were checked.

The release signing finding remains unresolved: Gradle still selects the debug
signing config for the release variant. No release AAB was attempted, no
Firebase rules/configuration were deployed, and no application code or Android
build configuration was changed.
