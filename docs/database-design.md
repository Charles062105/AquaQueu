# Firestore Data Reference

This reference reflects fields written/read by the current application and
validated by repository `firestore.rules`. Optional fields may be absent from
legacy documents. Firestore Security Rules—not this document—are the
authorization boundary. The deployed production rules and indexes have not
been verified.

## `users/{uid}`

**Purpose and relationship:** One profile per Firebase Authentication UID.
The document ID is the Auth UID; orders refer to it through `customerId`.

| Field | Firestore type | Notes |
|---|---|---|
| `fullName` | string | Required, non-empty |
| `email` | string | Required; creation must match the authenticated email |
| `phoneNumber` | string | Required, non-empty |
| `address` | string | Required, non-empty |
| `role` | string | `customer` or trusted `admin`; public creation permits only `customer` |
| `createdAt` | timestamp | Server timestamp on profile creation |

Customers may read their own profile and edit only `fullName`, `phoneNumber`,
and `address`. Administrators may read and list profiles; the dashboard's
aggregate customer count currently requires this broad list permission. This
also exposes full profile documents to administrators and is documented as a
privacy trade-off pending any approved dashboard/schema redesign. Client
deletes are denied. Administrator role provisioning and revocation are
restricted to a trusted administrative process, not public registration or
client writes.

## `products/{productId}`

**Purpose and relationship:** Current customer catalog and price source.
Orders snapshot name and price into each order item so later edits do not
rewrite purchase history.

| Field | Firestore type | Notes |
|---|---|---|
| `name` | string | Required, non-whitespace, at most 120 characters |
| `description` | string | Required string, at most 2,000 characters |
| `price` | integer | Required, positive PHP amount |
| `category` | string | `purified` or `mineral`; immutable in the current update rule |
| `available` | boolean | Required; disabled items remain in historical orders |
| `imageUrl` | string or null | Optional HTTP(S) URL, at most 2,048 characters |
| `createdAt` | timestamp | Required; preserved on updates |
| `updatedAt` | timestamp | Server timestamp on create/update |
| `lastAdminActionId` | string | ID of the matching latest product audit action; replaced on each mutation |

Signed-in users may read products. Only administrators may create or update
them; client deletes are denied. Product updates may change name, description,
price, image URL, availability, and `updatedAt`, but not category or
`createdAt`. Each create/update atomically writes an immutable matching
`adminActions` record; the product stores that action's ID so Firestore rules
can validate the action identity, operation, and target. Legacy product
documents may omit the pointer until their next edit.

## `orders/{orderId}`

**Purpose and relationship:** A customer order. `orderId` and `orderNumber`
are the same generated `AQ-<yyyyMMdd>-<Firestore auto-ID>` string.
`customerId` references `users/{uid}`.

| Field | Firestore type | Notes |
|---|---|---|
| `orderNumber` | string | Required; equals document ID |
| `customerId` | string | Required; equals creating customer's Auth UID |
| `items` | list of maps | One to three distinct product snapshots |
| `items[].productId` | string | Current catalog document ID |
| `items[].productName` | string | Purchase-time product name |
| `items[].unitPrice` | number | Purchase-time unit amount |
| `items[].quantity` | integer | 1–99 |
| `items[].lineTotal` | number | `unitPrice * quantity` |
| `deliveryType` | string | `pickup` or `delivery` |
| `recipientName` | string or null | Required, non-whitespace recipient for new delivery orders; null for pickup; absent on legacy orders |
| `contactNumber` | string or null | Required Philippine mobile number (`09...`, `+639...`, or `639...`) for new delivery orders; null for pickup; absent on legacy orders |
| `deliveryAddress` | string or null | Required non-whitespace for delivery; null for pickup |
| `preferredDate` | string or null | Required non-whitespace for delivery; null for pickup |
| `preferredTime` | string or null | Required non-whitespace for delivery; null for pickup |
| `deliveryLocation` | GeoPoint | Optional; delivery only, coordinates within latitude/longitude bounds |
| `subtotal` | number | Sum of item line totals |
| `deliveryFee` | number | 30 for delivery; 0 for pickup |
| `totalAmount` | number | `subtotal + deliveryFee` |
| `paymentMethod` | string | `Cash on Delivery` or `Cash on Pickup`, matching delivery type |
| `paymentStatus` | string | `Unpaid` at creation; admin may confirm `Paid` separately |
| `orderStatus` | string | Starts `Pending`; follows the lifecycle below |
| `qrReference` | string | Required for newly created orders; 43-character random base64url token |
| `createdAt` | timestamp | Server timestamp at creation |
| `statusUpdatedAt` | timestamp | Added by an admin lifecycle transition |
| `confirmedAt` | timestamp | Added on `Pending` → `Confirmed` |
| `paidAt` | timestamp | Added on `Unpaid` → `Paid` |
| `refundStatus` | string | Optional; `Initiated` or `Returned`, independent of order/payment state |
| `refundAmount` | integer | Optional; full original order total, retained with refund state |

`deliveryLocation`, `statusUpdatedAt`, `confirmedAt`, `paidAt`, `refundStatus`,
and `refundAmount` are absent until applicable; legacy orders may lack
`recipientName`, `contactNumber`, and `qrReference`. New delivery orders must
include a trimmed recipient name, contact number, and address. New pickup
orders store the two recipient fields as null and do not require delivery
information. New orders are created only by authenticated customers with a
matching customer profile. Firestore
rules validate item count/distinctness, current product name/price/availability,
quantities, line totals, subtotal/total, fulfillment-specific fields, payment
method, initial status/payment status, and QR reservation.

Customers may read only their own orders and cannot update/delete them.
Administrators may read orders and update only allowed lifecycle fields or the
independent payment fields with the required matching audit/history writes.

### Order and payment values

- Order status: `Pending`, `Confirmed`, `Preparing`, `Out for Delivery`,
  `Delivered`, `Cancelled`. The customer-facing label for `Out for Delivery`
  is `On Delivery`; the stored/admin lifecycle value is unchanged.
- Payment status: `Unpaid`, `Paid`.
- Refund status: absent before a refund, then `Initiated` or `Returned`.
- Payment methods: `Cash on Pickup`, `Cash on Delivery`.
- Allowed transitions: `Pending` → `Confirmed` or `Cancelled`;
  `Confirmed` → `Preparing` or `Cancelled`; `Preparing` → `Delivered` for
  pickup, `Out for Delivery` for delivery, or `Cancelled`; `Out for Delivery`
  → `Delivered` or `Cancelled` for delivery. `Delivered` and `Cancelled` are
  final.
- Payment confirmation does not change order status. It records full cash
  payment. Only a paid, cancelled order is eligible for the full refund
  workflow. Refund initiation and confirmation that cash was returned are
  separate actions; neither rewrites the original `Paid` payment record.

Delivery orders reserve one capacity place from a configured slot in the same
transaction that creates the order and QR reference. The order's `deliverySlotId`
links it to that slot and reservation; pickup orders have no slot reference.

## `deliverySlots/{YYYY-MM-DD-HH:mm}`

**Purpose and relationship:** Administrator-configured local delivery
date/time with a maximum number of orders. The document ID is the date and
24-hour local time joined by a hyphen.

| Field | Firestore type | Notes |
|---|---|---|
| `date` | string | Local schedule date in `YYYY-MM-DD` form |
| `time` | string | Local schedule time in `HH:mm` form |
| `startsAt` | timestamp | Absolute start time; only future slots can be booked |
| `capacity` | integer | Positive maximum number of orders |
| `bookedCount` | integer | Active reservations plus dispatched deliveries; cannot exceed capacity |
| `isOpen` | boolean | Closed slots cannot receive new reservations |
| `createdAt` | timestamp | Server timestamp on creation |
| `updatedAt` | timestamp | Server timestamp on create/configuration updates |
| `lastAdminActionId` | string | Matching immutable slot-create/update audit action |
| `lastReservationId` | string or null | Most recently booked order ID; unchanged when a reservation is released |

Administrators may create slots and update only `capacity` and `isOpen`, with a
matching `adminActions` record. A capacity update cannot go below `bookedCount`.
Customers may read slots to select availability, but cannot write them directly.
Each successful delivery order increments `bookedCount` atomically; eligible
pre-dispatch cancellation decrements it atomically. Cancellation after
`Out for Delivery` does not free capacity.

## `deliverySlotReservations/{orderId}`

**Purpose and relationship:** One reservation lifecycle document per delivery
order. Its document ID matches the order ID and its slot ID matches the order's
`deliverySlotId`.

| Field | Firestore type | Notes |
|---|---|---|
| `orderId` | string | Associated order ID |
| `customerId` | string | Auth UID of the customer who booked |
| `slotId` | string | Associated `deliverySlots` document ID |
| `status` | string | `Reserved`, `Consumed`, or `Released` |
| `reservedAt` | timestamp | Server timestamp when the order reserves capacity |
| `consumedAt` | timestamp | Added when delivery moves to `Out for Delivery` |
| `releasedAt` | timestamp | Added when an eligible pre-dispatch cancellation releases capacity |

Reservation creation, slot count increment, order creation, QR reference, and
the initial `reserved` schedule-history record are atomic. Reservation state
changes are atomic with the order status, its status history, the corresponding
admin audit action, and a schedule-history entry. `Released` is terminal;
`Consumed` remains consumed if an in-transit order is later cancelled.

### `deliverySlotReservations/{orderId}/history/{eventId}`

Append-only schedule milestones use deterministic IDs: `reserved`, `consumed`,
`released`, and `cancelled_after_dispatch`.

| Field | Firestore type | Notes |
|---|---|---|
| `event` | string | Event matching the document ID |
| `orderId` | string | Associated order ID |
| `slotId` | string | Associated slot ID |
| `actorId` | string | Customer UID for reservation; administrator UID for status milestones |
| `createdAt` | timestamp | Server timestamp |

Customers may read only their own reservation and its history; administrators
may read all reservations and history. Creates are permitted only as part of
the corresponding validated reservation/order lifecycle. Updates and deletes
are denied.

## `orders/{orderId}/refundHistory/{entryId}`

**Purpose and relationship:** Append-only full-refund milestones associated
with the order. The deterministic document IDs are `initiated` and `returned`.
The original order amount and payment state remain intact.

| Field | Firestore type | Notes |
|---|---|---|
| `status` | string | `Initiated` or `Returned` |
| `amount` | integer | Full `totalAmount`; partial refunds are not supported |
| `adminId` | string | Auth UID of acting administrator |
| `createdAt` | timestamp | Server timestamp for this milestone |

The order refund-state update, history entry, and matching `adminActions`
record are atomic. Both history milestones are create-only and cannot be
overwritten or deleted. Customers may read history only for their own order;
administrators may read and append valid entries.

## `orders/{orderId}/statusHistory/{statusKey}`

**Purpose and relationship:** Append-only record for each successful
administrator status transition. The document key is the destination status
key (`pending`, `confirmed`, `preparing`, `out_for_delivery`, `delivered`, or
`cancelled`). Initial `Pending` is represented by order creation and does not
create a history entry.

| Field | Firestore type | Notes |
|---|---|---|
| `status` | string | Resulting order status |
| `previousStatus` | string | Status before the transition |
| `actionDescription` | string | Description of the state change |
| `changedAt` | timestamp | Server timestamp |
| `changedBy` | string | Auth UID of acting administrator |

The order update, history entry, and corresponding `adminActions` document are
committed atomically. The customer may read history only for their own order;
administrators may read and append valid entries. Updates/deletes are denied.
Older history entries may lack the Phase 6-added prior-status/description
fields and are parsed compatibly.

## `adminActions/{actionId}`

**Purpose and relationship:** Append-only administrative audit entries. Status
and payment document IDs are deterministic; product action IDs are generated
by Firestore.

| Field | Firestore type | Notes |
|---|---|---|
| `adminId` | string | Acting administrator Auth UID |
| `action` | string | `order_status_changed`, `payment_confirmed`, `refund_initiated`, `refund_returned`, `product_created`, `product_edited`, `delivery_slot_created`, or `delivery_slot_updated` |
| `targetId` | string | Order, product, or delivery-slot ID |
| `createdAt` | timestamp | Server timestamp |
| `status` | string | Status action: resulting status |
| `previousStatus` | string | Status action: prior status |
| `verifiedQrReference` | string | Optional on Delivered status action for QR-bearing orders |
| `previousPaymentStatus` | string | Payment action: `Unpaid` |
| `paymentStatus` | string | Payment action: `Paid` |
| `amount` | number | Full original order total for payment and refund actions |
| `refundStatus` | string | Refund action: `Initiated` or `Returned` |
| `previousRefundStatus` | string | Return action: `Initiated` |
| `date`, `time`, `startsAt`, `capacity`, `isOpen` | matching slot types | Slot-create snapshot |
| `previousCapacity`, `previousIsOpen` | matching slot types | Prior slot configuration on update |

Status-, payment-, and refund-only fields are present only for their matching
action. Refund action IDs are deterministic per order and milestone.
Product actions use the common fields and must be atomically linked to the
product's `lastAdminActionId`. Rules permit administrator reads and validated
creates only; updates/deletes are denied. Delivery-slot create/update actions
are likewise linked atomically to the slot's `lastAdminActionId`.

## `orderQrReferences/{reference}`

**Purpose and relationship:** Maps an unpredictable QR token to exactly one
order. The document ID is the token, which is not an order ID or personal data.

| Field | Firestore type | Notes |
|---|---|---|
| `orderId` | string | Associated order document ID |
| `customerId` | string | Order owner UID |
| `createdAt` | timestamp | Server timestamp |

Created atomically with the corresponding new order. Customers can create
only a reservation matching their own new order; only administrators may
directly read one. Listing, updates, and deletes are denied. The customer sees
their QR value through their own order document, not a reservation read.

## Indexes and deployment

`firestore.indexes.json` contains the composite index for customer orders by
`customerId` and descending `createdAt`, and the dashboard status/payment/
total aggregate query. The repository has not verified whether these indexes
are deployed. Repository rules/indexes are not assumed to match production.
See [security.md](security.md) and [android-release-checklist.md](android-release-checklist.md)
before any controlled release review.
