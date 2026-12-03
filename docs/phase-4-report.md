# AquaQueue Phase 4 Report

## Summary

Phase 4 completes the customer-ordering path using existing cart, checkout,
Firestore order, and order-history implementations. No parallel cart/model/
service was added. The principal production-code change is the Firestore
security policy: customer order creation is enabled locally only with
server-side checks against the authenticated customer's profile and current
product documents. That rule set passed the Firebase Emulator Suite and was
not deployed.

The pre-change inspection is recorded in [phase-4-audit.md](./phase-4-audit.md).
Existing Phase 1–3 worktree changes were preserved.

## Existing implementation retained

- `CartProvider` stores only product IDs and bounded quantities in memory,
  combines repeated adds for a product, supports quantity updates/removal/clear,
  rejects unavailable products, and limits orders to three distinct products.
- `CheckoutScreen` shows an order review, validates delivery address/date/time,
  selects pickup or delivery and the corresponding cash payment method, offers
  optional map pin selection, prevents repeated submissions, and retains the
  cart on service errors.
- `FirestoreOrderService` reads current catalog documents in a Firestore
  transaction, rejects missing/unavailable/malformed/repriced products, derives
  names, unit prices, line totals and total from those documents, and writes the
  order transactionally. A retry using the same order ID is idempotent.
- `CustomerShell` clears the cart only after the order service confirms a
  successful write. The shell's existing cart/provider lifetime preserves the
  in-memory cart during normal navigation.
- Customer order history uses a Firestore query scoped by the authenticated
  `customerId` and ordered by `createdAt`; `firestore.indexes.json` already has
  the required composite index. Details and status history refresh from
  Firestore and continue to use the existing timeline.
- Existing OpenStreetMap/location picker and `geolocator` flow were retained.
  Delivery coordinates are passed only for delivery. Pickup writes have no
  `deliveryLocation`.
- No production Dart implementation changes or dependencies were necessary;
  the existing code already implemented these flows. Tests were added around
  cart boundaries, successful delivery, failed writes, and the rule-protected
  Firestore boundary.

## Order schema and fulfillment

The existing schema was retained rather than introducing a conflicting model:

- Order document ID and `orderNumber` are the same generated `AQ-...` value.
- `customerId` is the authenticated UID.
- `items` contains `productId`, `productName`, `unitPrice`, `quantity`, and
  `lineTotal` snapshots.
- Other fields are `deliveryType`, nullable `deliveryAddress`,
  nullable `preferredDate` and `preferredTime`, optional delivery-only
  `deliveryLocation` GeoPoint, `subtotal`, `deliveryFee`, `totalAmount`,
  `paymentMethod`, `paymentStatus`, `orderStatus`, and `createdAt`.
- New orders start `Pending` and `Unpaid`.
- Delivery requires a typed address, chosen date/time, a ₱30 fee, and Cash on
  Delivery. A map pin is optional.
- Pickup has a ₱0 fee, null address/date/time, no delivery coordinates, and Cash
  on Pickup.

The order stores the customer's UID and the delivery address snapshot.
Administrator order screens resolve name, email, and phone from the existing
`users/{uid}` profile rather than copying a second customer profile snapshot
into each order. Consequently, those displayed contact fields reflect the
current profile if a customer later edits it.

## Firestore security-rule changes

The complete current policy is [firestore.rules](../firestore.rules). The Phase
4 changes from the Phase 3 local policy are:

1. Added `isCustomer()`, requiring an authenticated UID with an existing
   `users/{uid}` profile whose trusted Firestore role is `customer`.
2. Added `hasNonWhitespace()` and used it for delivery address, date, and time.
   The initial emulator run found whitespace-only delivery addresses passed
   the older checks; the rule and test were corrected, then the suite passed.
3. Added `hasDistinctProductIds()` to reject repeated product IDs.
4. Replaced the Phase 3 `allow create: if false` with
   `allow create: if isCustomer() && validOrderCreate(orderId);`.
5. Kept all other protections: default deny; customer-scoped order reads;
   administrator-only order/payment transitions; immutable customer order
   fields; admin-only product writes, audit records, and status history.

The enabled create validator checks that:

- only the existing order fields are present and all required fields exist;
- the document ID/order number and customer UID match the authenticated user;
- the user has a trusted customer role;
- there are one to three distinct items, each with a quantity of 1–99;
- each product exists, is available, and has the exact current Firestore name
  and price recorded in its snapshot;
- each line total equals unit price times quantity, subtotal equals the sum of
  up to three line totals, and total equals subtotal plus delivery fee;
- delivery/pickup fields, fee, payment method, optional GeoPoint, initial
  statuses, and server creation timestamp follow the existing contract.

The emulator accepted a valid order containing three distinct live products,
demonstrating the current rule path fits the tested limit. Orders with a stale
price/name, deleted/unavailable product, invalid quantity, duplicate product,
wrong subtotal/total/fee, foreign UID, missing/non-customer profile, or
non-initial status were denied. Customers remain unable to update or delete
orders, modify payment/order status, read another customer's order, or create
admin records. Emulator integration also verified the existing
`customerId`/`createdAt` order-list query succeeds for its owner and is denied
when another customer attempts that query.

### Trusted-total limitations

The rules compare each submitted snapshot against the current product document
using rule `get()` checks and recompute the bounded total. The Flutter client
does not have authority to choose prices or totals. The app also reads those
products in its transaction before writing. This validation is specifically
bounded to three distinct products; do not raise that limit without reworking
and re-testing rule access-call limits.

Rules only require non-whitespace delivery date/time strings; they do not
parse local date/time formats or establish that a submitted date is in the
future. The app's form/service validates that constraint, but a modified client
could submit a non-empty invalid date/time. This does not bypass product price
or total checks, but remains a fulfillment-data validation limitation.

## Files created and modified

Created:

- `docs/phase-4-audit.md`
- `docs/phase-4-report.md`

Modified for Phase 4:

- `firestore.rules`
- `test/cart_provider_test.dart`
- `test/widget_test.dart`
- `test/firestore_rules_test.mjs`
- `test/emulator/integration.test.mjs`
- `docs/phase-3-report.md` and `docs/phase-3-readiness-report.md` now describe
  the Phase 3 rule restriction historically and link to this Phase 4 status.

No dependencies were added or removed. `firestore.indexes.json` required no
change.

## Testing and build results

- `flutter pub get` — passed; dependency manifest unchanged.
- `flutter analyze` — passed with no issues.
- `flutter test --reporter expanded` — passed, all 129 tests.
- `npm run test:rules` — passed, 63 Firebase Firestore rule tests.
- `npm run test:emulator` — passed, 15 Auth/Firestore integration tests.
- `flutter build apk --debug` — passed; produced
  `build/app/outputs/flutter-apk/app-debug.apk`.
- `git diff --check` — passed during final verification.

Firebase emulator tests used only `demo-aquaqueue` and disposable emulator
identities/data. Java was selected process-locally from Android Studio's JBR;
no production Firebase records were accessed or changed.

The Android build emitted non-blocking Java restricted-native-access and
Firebase Kotlin Gradle Plugin compatibility warnings.

## Deployment and live-test status

- No Firestore rules were deployed. A reviewed deployment remains a separate,
  deliberate action. After approval, the command is:

  ```powershell
  firebase deploy --only firestore:rules --project aquaqueue-af8d3
  ```

- Phase 3 documentation records that live rules predate its local order-create
  denial. Their current deployed state was not re-inspected for Phase 4. Do not
  assume production is protected by either the Phase 3 denial or the current
  Phase 4 validation until reviewed and deployed.
- `flutter devices` found no authorized device. Live Firebase app startup,
  physical/emulator interaction, map/location permission flow, and a production
  order write remain unverified. A hot restart could not be completed because
  no Flutter app was connected to the Dart Tooling Daemon.
- APK build and emulator tests are not claims of live Firebase or on-device
  validation.

## Remaining risks and recommended next step

1. Review the complete local rules, especially bounded product lookups and
   non-empty-only date/time validation; explicitly approve deployment before
   enabling/relying on live order writes.
2. Re-inspect deployed Firebase rules to establish production behavior.
3. Use an authorized Android emulator with the local Firebase emulators to
   verify Firebase initialization, catalog retrieval, checkout, and order
   history end-to-end before a controlled live test.
4. Decide whether fulfillment contact details should remain dynamically read
   from the customer profile or be snapshotted per order.

No Phase 5 work or rules deployment was started. Wait for review and approval
before proceeding.
