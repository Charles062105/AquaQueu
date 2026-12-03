# AquaQueue Phase 4 Audit

## Scope and preservation

This audit records the existing project state before Phase 4 code changes. The
worktree already contains Phase 3 implementation changes and other earlier
uncommitted work; those changes are being preserved. Firebase rules have not
been deployed, and live app interaction has not been verified.

## Existing implementation

- **Reusable UI:** Material 3 theme and shared spacing/color tokens; `AppButton`,
  `AppTextField`, `AppEmptyState`, loading/error states, `QuantitySelector`,
  product cards, order cards, and order status timeline.
- **Cart:** `CartProvider` is already registered for the lifetime of
  `CustomerShell`, holds only product IDs and quantities, blocks unavailable
  products, enforces quantity 1–99 and at most three distinct products, and
  supports quantity changes, remove, and clear. The shell joins cart IDs to the
  current catalog data for display. It is intentionally in-memory.
- **Checkout:** The existing `CheckoutScreen` has pickup/delivery selection,
  delivery address, optional map pin, preferred date/time, cash payment method,
  subtotal and delivery fee display, form validation, submission loading/error
  handling, and an order success dialog. It clears the cart through
  `CustomerShell.onOrderPlaced` only after `OrderService.createOrder`
  completes. Delivery fee is defined as ₱30; pickup is ₱0.
- **Location:** `LocationPickerScreen`, `DeliveryLocation`, map rendering, and
  `flutter_map`, `latlong2`, and `geolocator` already exist. No additional map
  dependency is needed. The checkout passes a location only for delivery.
- **Models:** `models/order.dart`, `models/order_item.dart`, `models/cart_item.dart`,
  and `models/delivery_location.dart` are the active order and cart models.
  `features/orders/models/order_model.dart` re-exports the existing order types;
  it is not a second schema.
- **Services:** `OrderService` is the app-facing boundary. `FirestoreOrderService`
  runs a transaction, fetches current product documents, rejects deleted,
  unavailable, malformed, or repriced products, calculates the snapshot item
  prices/totals from Firestore data, writes the order, watches the authenticated
  customer's query, and streams order and status history. The `Order` model
  retains name/price snapshots through `OrderItem`.
- **Order history/details:** `OrdersProvider` watches
  `orders.where('customerId', isEqualTo: uid).orderBy('createdAt', descending: true)`.
  The composite index for those fields is already in `firestore.indexes.json`.
  Details refresh from Firestore and show the existing status timeline; status
  history is read from `orders/{orderId}/statusHistory`.
- **Current order fields:** `orderNumber`, `customerId`, `items` (each with
  `productId`, `productName`, `unitPrice`, `quantity`, `lineTotal`),
  `deliveryType`, nullable `deliveryAddress`, nullable `preferredDate` and
  `preferredTime`, `subtotal`, optional `deliveryLocation` GeoPoint,
  `deliveryFee`, `totalAmount`, `paymentMethod`, `paymentStatus`, `orderStatus`,
  and `createdAt`. Current initial status values are `Pending` and `Unpaid`.
- **Products:** Existing Firestore documents use `name`, `description`, `price`,
  `category`, `available`, optional `imageUrl`, `createdAt`, and `updatedAt`.
  Product reads use the existing Firestore product service/repository.
- **Routes/state:** Named routes are preserved. `CustomerShell` owns the cart and
  order providers. Firebase initialization, Auth, customer profile, products,
  orders, and admin services are supplied through the existing app providers.

## Security rules audit

- The rules use a default-deny fallback.
- Customers may read only their own user profile and update only
  `fullName`, `phoneNumber`, and `address`; customer creation assigns only the
  customer role.
- Signed-in users may read products; writes require the authenticated user's
  Firestore profile to have the trusted `admin` role.
- Order get/list is restricted to an administrator or the matching
  `customerId`. The existing customer query satisfies this rule shape.
- Order updates require the trusted admin role and only permit the existing
  status lifecycle or payment-confirmation transition. Customers cannot update
  order/payment status or delete orders.
- Admin actions and status-history writes remain admin-gated.
- **Order creation is currently denied for everyone** by
  `allow create: if false`. A dormant `validOrderCreate` helper already checks
  authenticated ownership, up to three product snapshots against current
  product availability/name/price, line totals, aggregate subtotal and total,
  pickup/delivery fee/address/payment fields, initial statuses, and server
  timestamp. It does not currently reject repeated product IDs. It must not be
  enabled unchanged.
- Rules are local and have not been deployed. Existing emulator coverage is in
  `test/firestore_rules_test.mjs` and `test/emulator/integration.test.mjs`.

## Gaps and proposed Phase 4 work

1. Re-enable order creation only after tightening the existing rules helper,
   adding duplicate-item and profile/customer-data checks as appropriate, and
   proving the allowed/denied cases in the Firestore emulator.
2. Keep the existing in-memory cart, checkout, Firestore transaction, order
   model, and customer-scoped history. Add focused tests for uncovered cart
   limits, revalidation cases, checkout edge cases, persistence behavior, and
   rule enforcement rather than adding duplicate abstractions.
3. Ensure displayed price changes force a refreshed review before retrying,
   deleted/unavailable products remain visible as errors, and a failed order
   write never clears cart state.
4. Verify own-order reads versus cross-customer reads, order/payment status
   updates, product availability/price checks, and admin restrictions using
   disposable emulator identities and fixture data.
5. Keep `firestore.indexes.json` if the existing customer query remains
   unchanged; confirm emulator/live index requirements in the report.

Likely files to modify are `firestore.rules`,
`lib/services/firestore_order_service.dart`,
`lib/features/customer/presentation/cart_provider.dart`,
`lib/features/customer/presentation/screens/checkout_screen.dart`,
`lib/features/customer/presentation/customer_shell.dart`, and the focused
existing tests (`test/cart_provider_test.dart`, `test/widget_test.dart`,
`test/firestore_rules_test.mjs`, and emulator integration fixtures). Add files
only if testing or the existing repository pattern requires them. Final scope
may narrow after tracing existing test and service seams. The completed
implementation, rule proposal, test results, and remaining deployment risks
will be recorded in `docs/phase-4-report.md`.

## Files and configuration reviewed

Project tree and Git status; Phase 3 implementation and readiness reports;
`pubspec.yaml`; `firestore.rules`; `firestore.indexes.json`; Firebase app
initialization and Provider/routes; cart and checkout screens/providers;
product/order/location models and services; customer order history/details and
status timeline; existing cart, widget, emulator, and Firestore rule tests.

