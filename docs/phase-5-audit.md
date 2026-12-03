# AquaQueue Revised Phase 5 Audit

## Scope and preservation

This audit records the revised Phase 5 implementation against the current
worktree. Existing Phase 1–4 functionality and unrelated worktree changes are
preserved. Repository Firestore rules were inspected and updated locally;
production rules were not inspected or deployed.

The prior Phase 5 report documents the dashboard and product-management
enhancements. This revised scope does not rebuild those features or existing
admin order/payment workflows.

## Existing administrator functionality

- `lib/app/app.dart`: `AuthGate` loads the authenticated profile and routes an
  admin role to `AdminShell`; customer access to admin routes is gated.
- `lib/app/routes.dart`: existing named routes include admin dashboard, orders,
  and products. Admin order/product routes use `AuthGate(adminOnly: true)`.
- `lib/features/admin/presentation/admin_shell.dart`: Provider setup and
  dashboard, order, and product navigation.
- `lib/features/admin/presentation/screens/admin_dashboard_screen.dart` and
  `lib/services/firestore_admin_service.dart`: dashboard aggregates.
- `lib/features/admin/presentation/screens/admin_products_screen.dart` and
  `FirestoreAdminService`: product list/create/edit/availability.
- `lib/features/admin/presentation/screens/admin_orders_screen.dart`,
  `AdminProvider`, and `FirestoreAdminService`: order listing, allowed status
  transitions, and payment confirmation.

The trusted role is `users/{uid}.role`; Firestore rules independently gate
admin reads and writes. Public profile creation assigns the customer role.

## Existing order and payment behavior

- Order service contract: `lib/services/order_service.dart`.
- Creation and retrieval: `lib/services/firestore_order_service.dart`.
- Order model and status enum: `lib/models/order.dart`.
- Customer checkout: `lib/features/customer/presentation/screens/checkout_screen.dart`.
- Admin order/payment operations: `lib/services/firestore_admin_service.dart`
  and `lib/features/admin/presentation/screens/admin_orders_screen.dart`.
- Orders are created transactionally after reading current products. Order
  references use `AQ-<yyyyMMdd>-<Firestore auto-ID>`, and the same value is
  used as document ID and `orderNumber`.
- Existing statuses include Pending, Confirmed, Preparing, Out for Delivery,
  Delivered, and Cancelled. New orders start Pending / Unpaid. Current payment
  confirmation and order status transition logic is retained unchanged.
- Existing order create rules validate owner, product availability/prices,
  quantity, totals, fulfillment, payment method, and initial status.
- Customer order streams are UID-scoped. Admin order streams can resolve
  current customer profiles for the existing order-management UI.

## Existing map and QR capabilities

- OpenStreetMap/location picker is implemented in
  `lib/features/customer/presentation/screens/location_picker_screen.dart` and
  `lib/shared/widgets/order_location_map.dart`; device location is provided by
  `lib/services/device_location_service.dart`. Reuse these unchanged.
- `pubspec.yaml` and `lib/` contain no `qr_flutter`, `mobile_scanner`, QR
  generator, or QR scanner implementation.
- Android main manifest currently has network and location permissions but no
  camera permission. Camera permission behavior will be handled through
  `mobile_scanner` and its runtime permission state.

## Firestore security observations and QR schema

The repository rules have default deny, owner-scoped customer order reads,
admin order reads/updates, customer order creation, and no customer order
updates. Order create currently has an exact field allowlist, so a QR field
cannot be added without an intentional local rules change. Existing order
update validation permits only status-transition fields or payment fields;
therefore the QR field can remain immutable after creation. Rules in this
repository are not assumed to be deployed. QR-related rules were updated
locally and passed the Firestore emulator rules suite (67 tests).

Implemented additive schema (existing documents remain valid and need no
migration):

- New orders add `qrReference`, a cryptographically random 256-bit base64url
  value. Legacy orders may omit it and display a safe “QR unavailable” state.
- `orderQrReferences/{qrReference}` reserves a token and stores only
  `orderId`, `customerId`, and server `createdAt`. It is created atomically
  with its order. Its document path and create-only rules prevent overwriting
  an existing reservation; the very unlikely collision fails the atomic write
  rather than replacing another order's reservation. The client does not
  pre-read the candidate reservation or retry automatically.
- Customers may create a reservation only in the same atomic write as their
  own valid new order whose `qrReference` matches the reservation ID.
  Reservation documents are immutable and not listable; only admins can
  directly read them for scanner lookup. Customers already receive their own
  `qrReference` via their own order document.
- The QR payload contains only a versioned prefix and the random reference,
  not customer data, order IDs, or credentials. Admin lookup resolves the
  reservation then fetches the referenced order through existing admin-only
  order read rules.
- Scanning is read-only. It does not update order/payment statuses or create
  records.

This is an additive order-field and collection change to support atomic
uniqueness and an unambiguous scanner lookup without exposing an internal order
ID in the QR payload.

## Implementation files

- `pubspec.yaml` / `pubspec.lock`: include `qr_flutter` and `mobile_scanner`.
- `lib/features/qr/models/order_qr_reference.dart` and
  `lib/models/order.dart`: versioned QR payload, random token generation,
  parsing, and an optional backward-compatible order field.
- `lib/services/firestore_order_service.dart`: create the order and token
  reservation atomically for new orders.
- `lib/services/admin_service.dart`,
  `lib/services/firestore_admin_service.dart`, and
  `lib/features/admin/presentation/screens/admin_qr_scanner_screen.dart`:
  role-authorized read-only lookup and safe scanner result.
- `lib/features/orders/presentation/screens/order_details_screen.dart`: show
  the authorized order's QR and retain a safe fallback for legacy orders.
- `lib/features/admin/presentation/admin_shell.dart`,
  `lib/app/routes.dart`, and `lib/app/app.dart`: expose the scanner through the
  existing admin-only navigation.
- `firestore.rules`, `test/firestore_rules_test.mjs`, and
  `test/emulator/integration.test.mjs`: authorize atomic reservation creation
  and admin-only lookup while denying customer lookups and all reservation
  mutations after creation.
- `test/order_qr_test.dart`, `test/test_dependencies.dart`, and
  `test/widget_test.dart`: QR behavior, scanner states, and route access tests.
- The scanner package supplies Android camera permission metadata; no
  production Firebase configuration or customer checkout/lifecycle code was
  changed for scanning.

## Deployment and runtime limitations

The QR-related Firestore rules changes remain local and were emulator-tested.
No production deployment was authorized or performed. Live Firebase and
physical-device camera testing were not performed.
