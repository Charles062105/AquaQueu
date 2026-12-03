# Phase 3: Delivery Capacity — Completion Report

## 1. Initial audit

Before this phase, checkout accepted customer-selected delivery date/time
values without reserving a limited-capacity schedule slot. The existing
Firestore order workflow had no slot-capacity counter or reservation lifecycle.

## 2. Approved implementation plan and scope

- Use Firestore Security Rules and client transactions; no Cloud Functions.
- Add an administrator-managed delivery-slot screen.
- Require one capacity place per delivery order.
- Release capacity only when an order is cancelled before `Out for Delivery`.
- Keep inventory external; no stock quantities, deductions, or reservations
  were added.

## 3. Implemented behavior

- Administrators can create future slots and update capacity/open status.
  Schedule-defining fields are immutable; slot mutations require a matching,
  immutable administrator audit action.
- Checkout selects from configured slots for the chosen date. The order
  transaction re-reads the slot and catalog products, then creates the order,
  QR reference, reservation, schedule-history entry, and capacity increment
  together.
- Security Rules enforce the booking limit and linked writes. Competing
  capacity writes cannot both consume the final place.
- The reservation becomes `Consumed` at dispatch. A pre-dispatch cancellation
  changes it to `Released` and decrements capacity atomically. Cancellation
  after dispatch retains the consumed place and records a schedule event.
- Existing stable order IDs and transaction idempotency behavior remain in use.

## 4. Files created or modified for this phase

- Created [delivery_slot.dart](../lib/models/delivery_slot.dart) and
  [admin_delivery_slots_screen.dart](../lib/features/admin/presentation/screens/admin_delivery_slots_screen.dart).
- Modified [firestore.rules](../firestore.rules),
  [database-design.md](./database-design.md),
  [order.dart](../lib/models/order.dart),
  [order_service.dart](../lib/services/order_service.dart),
  [admin_service.dart](../lib/services/admin_service.dart),
  [firestore_order_service.dart](../lib/services/firestore_order_service.dart),
  [firestore_admin_service.dart](../lib/services/firestore_admin_service.dart),
  [checkout_screen.dart](../lib/features/customer/presentation/screens/checkout_screen.dart),
  [admin_provider.dart](../lib/features/admin/presentation/admin_provider.dart),
  [admin_shell.dart](../lib/features/admin/presentation/admin_shell.dart),
  [test_dependencies.dart](../test/test_dependencies.dart),
  [cart_provider_test.dart](../test/cart_provider_test.dart),
  [widget_test.dart](../test/widget_test.dart), and
  [firestore_rules_test.mjs](../test/firestore_rules_test.mjs).
- No dependency manifests, Firebase production configuration, or deployed
  rules were changed.

## 5. Tests and execution results

- `flutter analyze` — passed; no issues found.
- `flutter test` — passed; 153 tests.
- `npm run test:rules` — passed; 84/84 Firestore Rules emulator tests.
- `npm run test:emulator` — passed; 17/17 Auth/Firestore emulator integration
  tests.
- `git diff --check` — passed. Git emitted only existing line-ending
  advisories for the generated macOS registrant and lockfile.

The rules suite covers audited slot configuration, rejection of an order
without its reservation, full-slot rejection, two competing bookings for one
remaining place, capacity reduction protection, pre-dispatch capacity release
and rebooking, and post-dispatch capacity retention.

## 6. Regression verification

Existing pickup checkout/order behavior, QR references, order status
transitions, audit records, and unrelated payment/refund rules passed their
existing Flutter or emulator tests. A widget test now exercises administrator
slot creation and editing; checkout widget coverage selects a configured slot.

## 7. Limitations and remaining risks

- Firebase rules and indexes were not deployed or verified against production.
- Emulator tests validate the rules and REST-based integration flows; no
  production Firebase or physical-device behavior is claimed.
- A debug APK built, but installation on the available Android emulator failed
  with `Failure calling service package: Broken pipe (32)`. No Flutter hot
  reload/restart or on-device interaction was therefore completed.
- Schedule date/time uses the device-local timezone. Before release, confirm
  that administrators and customers share the business timezone or establish
  an explicit business-timezone policy.
- The Flutter Firestore transaction itself was not exercised end-to-end on a
  running app; the emulator rules suite verified the atomic write shapes and
  contention boundary.

## 8. Phase acceptance

Implementation, documentation, static analysis, Flutter tests, and local
emulator tests are complete. Production deployment, business-timezone
confirmation, and on-device verification remain release gates. Phase 4 had not
started at this acceptance checkpoint; separate approval was received before
Phase 4 work began.
