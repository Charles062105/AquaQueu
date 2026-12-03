# AquaQueue Codebase Cleanup Report

## Summary

This maintenance cleanup consolidated repeated required-field and email
validation behavior into `AppValidators` and removed the unreferenced
`AppTextStyles` definition identified in the audit. Validation messages,
whitespace handling, authentication flows, order/payment semantics, and
Firestore behavior were preserved.

The supplied phase status remains unchanged: Phase 6 is blocked pending
production backup and recovery evidence; Phase 7 has not started. This report
does not claim production readiness.

## Files changed by this cleanup

- Added `lib/core/utils/app_validators.dart`.
- Updated `lib/features/authentication/presentation/screens/login_screen.dart`
  to share email validation between the form and reset-email precheck.
- Updated
  `lib/features/authentication/presentation/screens/registration_screen.dart`
  to use the shared required-field and email validators.
- Updated
  `lib/features/authentication/presentation/screens/profile_recovery_screen.dart`
  and `lib/features/customer/presentation/screens/checkout_screen.dart` to use
  the shared required-field validator.
- Added `test/app_validators_test.dart` for missing, whitespace-only, malformed,
  and valid input cases.
- Removed `lib/app/theme/app_text_styles.dart`, which had no references in Dart
  source or tests and no required side effects.
- Added `docs/codebase-cleanup-audit.md` and this report.

The application and test files listed above were already modified in the
worktree before this cleanup. Existing edits were retained; this report lists
only files touched by this cleanup, not all pre-existing worktree changes.

## Consolidation and reuse

- Required-field checks now have one implementation while retaining the
  existing `This field is required.` message and trim-only validation behavior.
- Email syntax checks now have one implementation while retaining existing
  empty/invalid messages and the login reset-flow's separate snackbar message.
- Existing `AppFormatters`, shared widgets, role checks, route guards, product
  aliases, theme/color compatibility exports, and Firestore service boundaries
  remain in use and were not broadly reworked.
- No dependencies were removed or added.

## Verification

| Check | Before cleanup | After cleanup |
|---|---|---|
| Flutter tests | `flutter test --machine`: 166 completed test events; 0 failures; runner success | `flutter test`: 166 tests passed |
| Targeted validation/UI tests | Not applicable | Locator tests: 6 passed; widget tests: 45 passed |
| Flutter analysis | `flutter analyze`: no issues found | `flutter analyze`: no issues found |
| Whitespace/diff check | `git diff --check`: passed | `git diff --check`: passed |
| Android debug build | Not run | `flutter build apk --debug`: succeeded |
| Firestore emulator integration | Not run | `npm run test:emulator`: 17 passed |
| Firestore rules | Not run | 88 passed, 1 test harness failure; the failing test consumes a response body twice (`test/firestore_rules_test.mjs:2234`) |

The checkout's baseline and current Flutter suite each report 166 passing
tests. The targeted locator/profile and catalog/widget tests also pass. The
Firestore integration suite passed against the local demo project. The rules
suite reached 88 passing tests before a pre-existing test-harness error in
`admin can reject a cancelled order claim with a reason`; the error is a second
read of an already-consumed `Response` body, not a reported rules denial. No
production Firebase behavior, physical devices, or deployments were tested.

## Follow-up fixes: catalog, locator, and profile

- Product empty states now explain that the Firestore catalog needs
  administrator-created products or emulator seed data; they do not substitute
  local mock products for a production catalog.
- Successful address lookup now applies the resolved address label as well as
  the pin. If OpenStreetMap tiles fail, the user can still tap the map, use its
  center, or retry tile loading.
- Profile edit dialogs own their text controllers and validate required fields
  before saving.
- Added locator-search and profile-address regression coverage. Emulator-only
  sample accounts and products are documented in `docs/emulator-testing.md`;
  they must not be used as production credentials or data.

## Production and feature boundary

This cleanup did not modify Firestore rules, Firestore collection/document
schemas, field names, Firebase production configuration, authentication
providers, order transitions, payment/refund semantics, QR handling, delivery
capacity behavior, or inventory policy. No inventory management or stock
reservation was introduced. Production configuration and deployment state
remain unverified.

## Remaining technical debt and risks

- Dart lifecycle checks and their Firestore Rules counterparts intentionally
  mirror each other and require ongoing parity tests/review.
- Order lists currently stream all matching orders without pagination; this
  remains a documented scaling concern.
- Broader service, state-management, navigation, and UI overlap did not yield
  a proven safe consolidation during this bounded cleanup and remains as
  documented in the audit.
- The worktree contained extensive user changes before this task. Those remain
  uncommitted and must be reviewed independently; they were not cleaned,
  reset, or overwritten.
- Phase 6 remains blocked pending production backup and recovery evidence.
  Phase 7 remains not started.
