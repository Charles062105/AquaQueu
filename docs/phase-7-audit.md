# AquaQueue Phase 7 Initial Audit

## Audit scope and preservation

This audit records the repository before Phase 7 implementation changes. The
worktree already contained changes from earlier phases and untracked reports,
source files, tests, and `task.json`; none were reverted. No application files
were modified before this audit was completed. The security review was
performed separately by the required read-only security-review agent.

Production Firestore rules, live Firebase behavior, production Auth settings,
and privileged Firebase IAM access were not verified. No rules deployment is
authorized by this audit.

## Project and phase history

The project is an Android-first Flutter/Material 3 application using Provider,
named Navigator routes, Firebase Authentication, Cloud Firestore, OpenStreetMap
via `flutter_map`, Geolocator, `qr_flutter`, and `mobile_scanner`.

The reports document:

- Phase 1: the existing app foundation, palette, routes, and shared widgets.
- Phase 2: the customer UI and local demo flows.
- Phase 3: Firebase Authentication, trusted customer profiles, password
  recovery, repository boundaries, and product reads.
- Phase 4: cart/checkout order creation, product/total revalidation, order
  history, and delivery coordinates.
- Phase 5: administrator features already present and QR token creation,
  customer QR display, and administrator scanner lookup.
- Phase 6: administrator order/payment actions, immutable status history and
  audit records, and QR-required completion for QR-bearing orders.

The exact lifecycle and data schema remain documented in
[`phase-6-audit.md`](./phase-6-audit.md) and
[`phase-6-report.md`](./phase-6-report.md).

## Existing implementation findings

### Authentication, navigation, and state

- `lib/main.dart` initializes the configured Firebase app before injecting
  Firebase-backed services; a guarded, debug-only emulator mode uses the
  `demo-aquaqueue` project.
- `lib/app/app.dart` owns the app-level Provider registrations, named routes,
  and `AuthGate`; `lib/app/routes.dart` centralizes route names and typed
  product/order detail arguments.
- The authenticated Firestore user profile is the trusted role source.
  Public registration creates customer accounts; admin routes are gated by
  role. Customer-local cart and order providers are scoped to
  `CustomerShell`; admin state is scoped to `AdminShell`.
- Provider implementations cancel their Firestore subscriptions on disposal.

### Customer functions

- Product listing reads the Firestore catalog and provides search/category
  filtering, detail screens, and loading/error/empty states.
- The in-memory cart stores product IDs and bounded quantities; it permits at
  most three distinct products and clears only after successful order
  submission.
- Checkout supports pickup and delivery, requires an address/date/time for
  delivery, allows an optional map pin, prevents concurrent submissions, and
  preserves the cart on service errors.
- `FirestoreOrderService` re-reads current product data in a transaction,
  checks the displayed prices and availability, calculates order totals, and
  atomically reserves a QR token with new orders.
- Customer order history is scoped to the authenticated customer ID. Order
  details stream the order and status history, show the order QR when
  available, and render the optional delivery pin.
- The profile screen supports name, phone, and address edits, order navigation,
  and logout.

### Administrator functions

- The dashboard uses Firestore count/sum aggregations; recorded sales include
  only orders that are both Delivered and Paid.
- Product management includes search, availability filtering, create/edit, and
  enable/disable confirmation. Product documents are not deleted.
- Admin order management streams orders, resolves customer profile details,
  supports search/status filtering, shows order details/history, and performs
  the allowed lifecycle/payment actions through the admin service.
- The QR scanner resolves references, presents safe order summaries, and
  requires separate confirmed actions. Scanning alone is read-only.

### Map, QR, data, and rules

- `LocationPickerScreen` validates coordinate bounds, permits map pin
  selection/dragging, explains current-location access, and provides denied,
  permanently denied, and services-disabled handling. The typed address
  remains required.
- `OrderLocationMap` uses OpenStreetMap tiles and attribution. Delivery
  coordinates are optional and pickup orders omit them.
- QR references are random, versioned, and contain no customer data or order
  ID. QR lookup uses a separate reservation document. Legacy orders without a
  QR remain supported.
- `firestore.indexes.json` contains the customer-order history composite index
  and the dashboard aggregate query index.
- The local Firestore policy is default-deny and has emulator tests for role
  access, customer ownership, product writes, order lifecycle/payment writes,
  status history/audit records, and QR reference constraints.

## Security review

The required independent review found **no security vulnerabilities** in the
reviewed repository rules and relevant authentication/service code. The
existing emulator rules and integration suites provide additional negative
authorization coverage.

Still unverified: whether deployed production rules match `firestore.rules`,
production Authentication configuration, manual administrator provisioning,
and privileged backend/IAM access. Do not treat emulator results as proof of
production security and do not deploy rules without explicit approval.

## Incomplete verification and test gaps

- Existing Flutter/widget tests cover the customer and administrator flows
  using fake services. Emulator integration tests exercise Auth/order/admin
  operations against disposable emulator users and data.
- Existing phone-size widget coverage checks 360×800, 390×844, and 412×915,
  plus larger text at 360×800. It does not comprehensively exercise every
  checkout, admin, and scanner surface at each size or tablet breakpoints.
- Map-picker tests inject a fake map builder; coordinate validation and
  location-permission states are testable without device access. Actual
  OpenStreetMap tile loading, device GPS permissions, and external maps
  launching are not proven by those tests.
- QR tests invoke an injected scan callback and exercise modeled permission
  and camera-error UI. They do not prove physical camera permission prompts or
  camera hardware scanning.
- No live production Firebase or physical-device result is present in the
  reports.
- Baseline `flutter analyze` passed and `flutter test --reporter expanded`
  passed **146 tests** before Phase 7 changes. Emulator rules/integration
  suites and the Phase 7 APK build remain to be rerun for this phase.

## Duplicated implementations

- `features/products/models/product_model.dart` and
  `features/orders/models/order_model.dart` are compatibility exports/type
  aliases for the shared `lib/models` types, not duplicate model
  implementations.
- `features/products/data/mock_products.dart` re-exports
  `services/mock/mock_products.dart`; the data source is defined once and is
  used by tests.
- No second production cart, order repository, map implementation, or QR
  token schema was identified in the inspected code.

## Performance and maintainability observations

- Customer order history and the administrator order list stream all matching
  orders without pagination or a result limit. This preserves current search
  and live-update behavior but will grow in read cost and client memory with
  order volume. No production volume or measured latency was available to
  justify changing the current UX in this audit.
- Admin order updates resolve distinct customer profiles in bounded batches;
  dashboard totals use aggregate queries rather than downloading order
  documents.
- Per-order history/details subscriptions are disposed with their screens;
  customer/admin top-level order streams are disposed with their Providers.
- The map is tile-based and the scanner owns/disposes its controller. No
  evidence of an active subscription/controller leak was found in the reviewed
  paths.

## UI/UX and documentation findings

- Customer screens already cover common phone dimensions and larger text in
  widget tests. Tablet and broad admin/scanner layouts lack equivalent
  verification.
- Loading, empty, retry, error, form-validation, and confirmation states exist
  across primary flows. Actual camera permission, network tile, and external
  maps states need device/network validation.
- `README.md` is stale: it describes the application as a foundation and says
  QR dependencies are absent, while current code and `pubspec.yaml` include
  completed Firebase, ordering, map, QR, and admin work.
- `docs/project-overview.md` assigns map pins to Phase 7 and does not describe
  Phase 5 QR or Phase 6 lifecycle work. `docs/system-architecture.md` omits QR
  behavior and has role-fallback wording that should be reconciled with the
  current fail-closed role flow.

## Recommended corrections for Phase 7

1. Run the required dependency resolution, complete Flutter suite, Firestore
   rules suite, emulator integration suite, debug APK build, and diff checks;
   investigate any change from the Phase 6 baseline.
2. Extend focused responsive widget checks to cover admin/scanner and
   checkout/order surfaces at requested phone sizes and at least one tablet
   viewport. Record actual emulator/device limitations for map and camera.
3. Correct stale README/project overview/architecture documentation without
   changing established business behavior.
4. Keep unbounded history retrieval as a documented scaling concern unless
   tests or measured order volume establish pagination as a current
   requirement.
5. Preserve local-only Firestore rules and clearly report that production
   rules and live Firebase are unverified.

No product or order schema change, migration, new dependency, or production
rules change is proposed by this audit.
