# AquaQueue Phase 6 Audit

## Scope and worktree preservation

This audit records the current repository before Phase 6 implementation. The
worktree already contains unrelated and earlier-phase changes; those changes
are preserved. Repository rules are not assumed to be deployed to Firebase.
No live project rules were inspected and no production deployment is authorized
by this audit.

## Existing order and payment schema

- Orders are stored in `orders/{orderId}`. The current order identifier is
  `AQ-<yyyyMMdd>-<Firestore auto-ID>`, used as both the document ID and
  `orderNumber`.
- New order fields include `customerId`, product snapshots in `items`,
  `deliveryType`, optional delivery details, `subtotal`, `deliveryFee`,
  `totalAmount`, `paymentMethod`, `paymentStatus`, `orderStatus`, `createdAt`,
  and the Phase 5 optional `qrReference`.
- The existing payment methods are `Cash on Pickup` and `Cash on Delivery`.
  Payment status is stored on the order; the implemented values are `Unpaid`
  and `Paid`. There is no separate payment model or `payments` collection.
- Orders are created in a Firestore transaction after current catalog products
  are re-read. Order create rules independently validate customer ownership,
  product availability/prices, totals, fulfillment details, cash method,
  initial `Pending` / `Unpaid` values, and the QR reservation.

## Existing order lifecycle

Persisted order status values are `Pending`, `Confirmed`, `Preparing`,
`Out for Delivery`, `Delivered`, and `Cancelled`.

The shared Dart transition helper and Firestore rules define the same
transitions:

| From | To | Applicable fulfillment |
|---|---|---|
| Pending | Confirmed | Pickup or delivery |
| Pending | Cancelled | Pickup or delivery |
| Confirmed | Preparing | Pickup or delivery |
| Confirmed | Cancelled | Pickup or delivery |
| Preparing | Delivered | Pickup |
| Preparing | Out for Delivery | Delivery |
| Preparing | Cancelled | Pickup or delivery |
| Out for Delivery | Delivered | Delivery |
| Out for Delivery | Cancelled | Delivery |

Delivered and Cancelled are final. Existing admin UI offers allowed next-state
buttons and confirmation dialogs for cancellation and delivery. The
`FirestoreAdminService.updateOrderStatus` transaction checks the expected
current state and fulfillment type before updating the order and atomically
creating history and audit documents. Firestore rules independently enforce
the transition and companion writes. Deterministic history and status-action
document IDs prevent a repeated transition from creating a second entry.

Before Phase 6, the transaction rejected repeat requests after a committed
transition rather than treating an identical retry as successful. History
records contained only `status`, `changedAt`, and `changedBy`, so the prior
state and explicit description were not preserved. The administrator details
sheet did not display the history.

## Existing payment confirmation

`AdminProvider.confirmPayment` calls `FirestoreAdminService.confirmPayment`.
That transaction changes `Unpaid` to `Paid`, sets `paidAt`, and appends an
`adminActions` document. Payment and order status are independent fields. The
existing flow does not create per-payment records, accept split payments, or
support online payment.

Before Phase 6, the payment audit document used a random ID and recorded only
the administrator, action name, order ID, and time. Rules required the
administrator role for the order update, but did not require a matching
payment audit record in the same commit, nor validate that the order was a
non-cancelled cash order. A successful response lost during retry would also
produce an “already paid” failure rather than an idempotent success.

## Existing QR verification

- Phase 5 payload format is `AQUAQUEUE:ORDER:1:<token>`, where the token is
  256-bit cryptographically random base64url data. It contains no customer
  information or order ID.
- New orders store `qrReference` and an associated create-only document in
  `orderQrReferences/{qrReference}` with `orderId`, `customerId`, and
  `createdAt`. Existing orders may lack a QR reference.
- The admin scanner validates the payload and looks up the reservation and
  associated order, then displays status, payment status, fulfillment, items,
  and total. It is read-only and has explicit invalid, unknown, and camera
  error states.
- The scanner did not provide the permitted order-processing actions. The
  existing orders sheet could mark QR-bearing pickup/delivery orders Delivered
  without a preceding QR lookup. Thus QR lookup and completion were not
  connected.

## Existing status history and audit records

- Status history path: `orders/{orderId}/statusHistory/{statusKey}`.
- Status keys: `pending`, `confirmed`, `preparing`, `out_for_delivery`,
  `delivered`, `cancelled`. The initial Pending state is represented by order
  `createdAt`; subsequent transitions append history.
- Existing transition history fields: `status`, `changedAt`, `changedBy`.
- Audit collection: `adminActions/{actionId}`. Common fields are `adminId`,
  `action`, `targetId`, and `createdAt`; status actions additionally contain
  `status`. Existing action values include `payment_confirmed`,
  `order_status_changed`, `product_created`, and `product_edited`.
- Rules allow history reads to the owner or admin and admin-only creates;
  history updates/deletes and audit updates/deletes are denied. Admin action
  reads are admin-only.
- Customer order streams are filtered by `customerId` and ordered by
  `createdAt`; the order detail screen subscribes to the order and history
  streams. Firestore owner rules prevent cross-customer reads.
- The existing Firestore indexes cover customer-scoped order history and the
  dashboard's delivered/paid aggregate query.

## Proposed implementation files

- `lib/services/firestore_admin_service.dart`, `lib/services/admin_service.dart`,
  and `lib/features/admin/presentation/admin_provider.dart`: idempotent,
  transactionally validated status/payment actions, QR-bound completion, and
  admin history stream.
- `lib/models/order.dart`, `lib/services/firestore_order_service.dart`, and
  `lib/features/orders/presentation/widgets/order_status_timeline.dart`:
  compatible history parsing and display of previous/new status and action
  description.
- `lib/features/admin/presentation/screens/admin_orders_screen.dart` and
  `lib/features/admin/presentation/screens/admin_qr_scanner_screen.dart`:
  administrator history, permitted actions, and explicit post-scan actions.
- `firestore.rules`: enforce payment/audit atomicity, payment validity,
  complete transition history/audit fields, immutable records, and matching QR
  proof for Delivered transitions on QR-bearing orders.
- `test/firestore_rules_test.mjs`, `test/emulator/integration.test.mjs`, and
  Flutter service/widget tests: test the tightened invariants and pickup /
  delivery workflows.
- `docs/phase-6-report.md`: document final implementation and verification.

The existing lifecycle, models, roles, routes, QR schema, and cash payment
model are retained. No separate payments collection or new payment type is
proposed.
