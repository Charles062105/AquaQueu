# Phase 5: Administrator Security and Privacy Report

## Phase outcome

Phase 5 adds live profile-role monitoring to the authenticated client and
documents administrator provisioning, revocation, session, customer-data, and
location boundaries. The customer-count dashboard behavior is preserved, as
approved. No production Firebase rules were deployed.

## Initial audit

- Firestore rules use the signed-in user's `users/{uid}` profile role to
  authorize protected operations. Public profile creation is restricted to
  customer profiles, and client profile updates cannot grant or revoke roles.
- Before this phase, the client loaded the profile during authentication but
  did not observe later role changes. A connected administrator could
  therefore continue to see the administrator experience after trusted role
  revocation until the client reloaded its profile.
- The dashboard's customer count depends on administrator permission to list
  user profiles. That grants administrators access to complete user documents,
  beyond the fields strictly needed for the count.
- Location use is foreground-only and optional. A delivery pin is saved on the
  order; map tile requests disclose the approximate viewport to the tile
  provider. No account-erasure workflow, retention schedule, MFA policy, or
  administrator idle timeout is configured in this repository.

## Approved scope and implementation

The approved scope was to enforce fresh role routing while connected and
document existing privacy and operational limits without changing the
dashboard count, inventing an administration workflow, changing schema, or
deploying rules.

- Added profile watching through the customer-profile repository and user
  service.
- `AuthProvider` now subscribes to the active profile, cancels stale
  subscriptions when authentication changes, and clears the profile on stream
  errors or invalid role data. A role change from `admin` to `customer`
  therefore routes the connected client out of administrator screens.
- Added a widget test for role revocation and a rules test confirming that
  clients cannot grant or revoke administrator roles.
- Documented trusted-operator provisioning/revocation, the profile-list
  privacy trade-off, session limitations, and location-data handling.

## Files changed for this phase

- `lib/repositories/customer_profile_repository.dart`
- `lib/services/user_service.dart`
- `lib/features/authentication/presentation/auth_provider.dart`
- `test/test_dependencies.dart`
- `test/widget_test.dart`
- `test/firestore_rules_test.mjs`
- `docs/security.md`
- `docs/database-design.md`

These are phase-specific files; unrelated pre-existing worktree changes were
preserved.

## Verification

| Check | Result |
|---|---|
| `flutter analyze` | Passed; no issues found |
| `flutter test` | Passed; 155 tests |
| Role-revocation widget test | Passed |
| Firestore Rules emulator suite | Passed; 85 tests |
| Android debug build | Passed; APK built |
| Emulator install and hot restart | Blocked: package service returned `Broken pipe (32)`; a direct ADB install retry also failed |
| Production Firebase or physical-device validation | Not performed |

The rules suite used the local Auth and Firestore emulators with the demo
project. These results do not establish the state of production rules or
accounts.

## Findings and remaining limitations

1. **Confirmed privacy trade-off:** administrator profile-list access permits
   enumeration of full user documents. This remains because the approved
   decision was to preserve the dashboard customer count. A future reduction
   requires explicit approval for a dashboard/schema redesign.
2. **Confirmed operational gap:** provisioning and revocation require a
   trusted Firebase project operator; the app has no administrator-management
   screen and does not record console changes in `adminActions`. Maintain a
   separate controlled access-change record.
3. **Confirmed session limitation:** a connected client now reacts to profile
   role changes, while an offline client can retain cached UI/data until
   reconnecting. Firestore rules remain the authorization boundary. Urgent
   compromise response should also disable the Authentication account and
   revoke refresh tokens.
4. **Confirmed policy gaps:** this codebase does not configure MFA, an
   administrator idle timeout, account deletion, or a customer-data retention
   schedule. These require owner and operational decisions; this phase does
   not invent them.
5. **Not verified:** production Firebase configuration/rules and physical
   device location behavior were not tested.

## Regression risks

- Profile stream errors now remove the active profile and show the account
  recovery/error route. Transient network interruption may interrupt the
  administrator experience; users can retry or sign in again.
- The stream is a client-side routing safeguard, not a substitute for server
  authorization. Any security decision must continue to be enforced by
  Firestore rules.
- The dashboard's existing profile-list access remains unchanged.

## Phase acceptance

- Initial audit and approved scope: recorded above.
- Implementation and changed files: recorded above.
- Tests and regression verification: analyzer, all Flutter tests, and the
  Firestore Rules emulator suite passed.
- Remaining limitation: emulator installation prevented an on-device hot
  restart. No production deployment or Firebase/device claim is made.

Phase 5 work is complete within its approved scope. Phase 6 has not started
and requires separate user approval.
