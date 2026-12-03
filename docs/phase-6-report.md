# AquaQueue Phase 6 Report

## Summary

Phase 6 strengthens the existing administrator order-status and cash-payment
workflows, adds status and payment audit details, and connects scanned QR
references to explicit administrator actions. The existing order lifecycle,
authentication, product management, checkout, and customer order history were
preserved. Firestore rules were changed locally and were not deployed.

The pre-implementation findings, schema, existing behavior, and security gaps
are recorded in [`phase-6-audit.md`](./phase-6-audit.md).

## Functionality audited and retained

- The authenticated user's role is read from the trusted `users/{uid}`
  profile. Administrator routes are role-gated, and Firestore rules enforce
  administrator authorization independently of the UI.
- Existing order statuses are `Pending`, `Confirmed`, `Preparing`,
  `Out for Delivery`, `Delivered`, and `Cancelled`. The established
  fulfillment-specific transitions are retained. `Delivered` and `Cancelled`
  remain final states.
- Payment state is stored on the order with the values `Unpaid` and `Paid`.
  Supported payment methods remain `Cash on Pickup` and `Cash on Delivery`.
  There is no separate payment collection, split payment, refund, or online
  payment flow.
- Existing order IDs remain `AQ-<yyyyMMdd>-<Firestore auto-ID>`. Customer
  order creation continues to revalidate current products and prices.
- Phase 5 QR payloads remain `AQUAQUEUE:ORDER:1:<256-bit base64url token>`.
  The token resolves through `orderQrReferences/{reference}` and contains no
  customer personal information or order ID.
- The existing dashboard, product management, customer order history,
  location picker, and map functionality were not rebuilt.

## Implemented

- Status changes remain transactional and validate the expected current state
  and fulfillment-specific transition. A successful transition updates the
  order and appends its history and administrator audit entries atomically.
- Status history records now include `status`, `previousStatus`,
  `actionDescription`, `changedAt`, and `changedBy`. The administrator audit
  entry records the prior and resulting status.
- Deterministic history and audit document IDs make an identical committed
  status retry safe; the service recognizes a complete matching operation
  instead of writing duplicate records. Incomplete or conflicting records
  are rejected.
- Payment confirmation now validates that the order exists, is unpaid and
  not cancelled, has a supported cash method, a valid order reference, and a
  positive integer total. It atomically updates `paymentStatus` and `paidAt`
  and creates the matching `payment-{orderId}` audit record with the full
  amount and previous/resulting payment statuses. A matching completed retry
  is idempotent.
- Admin order details display the status history and payment confirmation
  time.
- The administrator QR scanner remains read-only while scanning and
  resolving. It displays the permitted actions only after resolving a valid
  order, requires an explicit confirmation before an action, prevents
  duplicate in-flight scans, and surfaces invalid/unknown lookup and camera
  errors.
- For orders with QR references, a Delivered transition requires the matching
  scanned reference and records that reference with the status audit entry.
  Existing orders without QR data retain the legacy manual completion path.
  Scanning or looking up a QR does not itself change order or payment state.
- No new dependency or database migration was introduced in this phase.
  Existing QR dependencies from Phase 5 were retained.

## Firestore data and rules

The implementation uses the existing collections:

- `orders/{orderId}` — existing order fields, including `orderStatus`,
  `paymentStatus`, `totalAmount`, `paymentMethod`, `paidAt`, and optional
  `qrReference`.
- `orders/{orderId}/statusHistory/{statusKey}` — append-only transition
  history, including previous and resulting status, description, administrator,
  and server timestamp.
- `adminActions/{actionId}` — append-only status, payment, and existing
  product-management audit records. Status and payment actions use
  deterministic IDs.
- `orderQrReferences/{reference}` — Phase 5 QR-to-order reservation lookup.

Local `firestore.rules` now require a status update to be accompanied by its
matching history and administrator action in the same commit. They restrict
status and payment fields, enforce valid lifecycle edges and supported cash
payment confirmation, require payment confirmation to match a full order
amount, protect immutable audit/history entries, and require matching QR
verification for completion of QR-bearing orders. Existing customer order
ownership, customer role protections, and administrator authorization remain
enforced. Emulator tests verify customer denial and administrator access.

These are repository rules only. The deployed Firebase rules were not
inspected or verified, and no production deployment was performed.

## Files changed for Phase 6

Created:

- `docs/phase-6-audit.md`
- `docs/phase-6-report.md`

Modified:

- `firestore.rules`
- `lib/models/order.dart`
- `lib/services/firestore_order_service.dart`
- `lib/services/admin_service.dart`
- `lib/services/firestore_admin_service.dart`
- `lib/features/admin/models/scanned_order_summary.dart`
- `lib/features/admin/presentation/admin_provider.dart`
- `lib/features/admin/presentation/admin_shell.dart`
- `lib/features/admin/presentation/screens/admin_orders_screen.dart`
- `lib/features/admin/presentation/screens/admin_qr_scanner_screen.dart`
- `lib/features/orders/presentation/widgets/order_status_timeline.dart`
- `lib/core/utils/app_formatters.dart`
- `test/test_dependencies.dart`
- `test/order_qr_test.dart`
- `test/order_status_timeline_test.dart`
- `test/firestore_rules_test.mjs`
- `test/emulator/integration.test.mjs`

No files were deleted. The worktree contained other earlier-phase and
uncommitted changes; they were preserved and are not represented as Phase 6
changes in this list.

## Verification

| Check | Result |
|---|---|
| `flutter pub get` | Passed |
| `flutter analyze` | Passed; no issues found |
| `flutter test --reporter expanded` | Passed: 146 tests |
| `npm run test:rules` | Passed: 74 Firestore rules tests |
| `npm run test:emulator` | Passed: 17 integration tests |
| `flutter build apk --debug` | Passed; generated `build/app/outputs/flutter-apk/app-debug.apk` |
| `git diff --check` | Passed; only existing line-ending conversion warnings were emitted |
| Dart hot restart | Passed on the connected Android emulator |
| Runtime errors after restart | None reported |
| Production rules deployment | Not performed |
| Live Firebase testing | Not performed |
| Physical-device/camera testing | Not performed |

The Firebase Emulator Suite ran against the `demo-aquaqueue` project. The
Flutter test suite includes existing customer/admin coverage and the added
workflow, QR, and status timeline checks. The APK build emitted a Kotlin
Gradle Plugin compatibility warning from existing Firebase plugins but
completed successfully.

## Known limitations

- Local rules have not been compared with deployed rules. Production order
  creation, payment confirmation, status changes, and QR-based completion
  must not be assumed to have these protections until the rules are reviewed
  and deployed with explicit approval.
- QR verification proves that the matching order reference was presented to
  the app. It does not prove physical handover, identity, or delivery location.
- Legacy orders without QR data remain supported and can use the existing
  administrator completion flow without a QR reference.
- A cancellation after payment remains possible under the existing lifecycle.
  The application has no refund workflow or payment reversal state; no refund
  behavior was invented in this phase.
- Camera permission and hardware behavior were not tested on a physical
  device. The scanner reports camera and permission errors through its UI.

## Phase boundary

Phase 6 is complete. Scanning alone remains read-only; state changes require
separate administrator actions and are protected by service validation and
Firestore rules. Phase 7 has not started. No rules were deployed, and no
production Firebase or physical-device behavior is claimed as verified.
