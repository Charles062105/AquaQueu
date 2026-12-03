# Delivery Information and Order Status Update

## Checkout requirements

Delivery checkout requires all three values:

- **Recipient Name** — non-whitespace name of the recipient.
- **Contact Number** — Philippine mobile number in `09XXXXXXXXX`,
  `+639XXXXXXXXX`, or `639XXXXXXXXX` format.
- **Delivery Address** — non-whitespace complete address.

Each field is marked required and validated beside the field. The name and
address use text keyboards; the contact field uses a phone keyboard. Invalid
values keep their entered contents. Values are trimmed before the order is
created, and the order service repeats validation for non-UI callers.

Pickup hides the three fields and does not send their values to the order
service. Pickup documents store `recipientName` and `contactNumber` as null,
consistent with the existing explicit-null convention for delivery fields.

## Model, Firestore, and security

`Order` now exposes nullable `recipientName` and `contactNumber` fields.
Firestore order creation writes both fields, the address, existing scheduled
date/time and slot reference, payment details, and order details in the existing
transaction. The order model reader treats the two new fields as optional so
older documents remain readable.

Creation rules require a non-whitespace recipient name and a valid Philippine
mobile number for delivery. Pickup requires both values to be null. Existing
admin-only order updates still allow only lifecycle, payment, and refund
changes; delivery information remains protected. Status history, immutable
admin audit records, payment/refund separation, and delivery capacity
reservations are unchanged. Rules were tested locally and **were not deployed**.

## Customer and administrator screens

The order confirmation includes the submitted delivery details and schedule.
Customer order details show a current status badge and description, timeline,
order reference, recipient/contact/address, and schedule where present. The
customer-facing label for stored `Out for Delivery` is **On Delivery**;
the internal enum, Firestore value, admin actions, and transition lifecycle
remain unchanged. Delivered and Cancelled retain their existing labels.

Administrators continue to see the recipient name, recipient contact number,
full address, schedule, status actions, and status history/audit context.
Customer address picking and static destination pins are retained.

## Changed files

- `lib/core/utils/app_validators.dart`
- `lib/features/admin/presentation/screens/admin_orders_screen.dart`
- `lib/features/customer/presentation/screens/checkout_screen.dart`
- `lib/features/customer/presentation/screens/home_screen.dart`
- `lib/features/orders/presentation/screens/order_details_screen.dart`
- `lib/features/orders/presentation/screens/orders_screen.dart`
- `lib/features/orders/presentation/widgets/order_card.dart`
- `lib/features/orders/presentation/widgets/order_status_timeline.dart`
- `lib/models/order.dart`
- `lib/services/firestore_order_service.dart`
- `lib/services/order_service.dart`
- `firestore.rules`
- `docs/database-design.md`
- `test/app_validators_test.dart`
- `test/cart_provider_test.dart`
- `test/firestore_order_model_test.dart`
- `test/firestore_rules_test.mjs`
- `test/order_status_timeline_test.dart`
- `test/test_dependencies.dart`
- `test/widget_test.dart`
- `test/emulator/integration.test.mjs`

No files were deleted by this update.

## Validation results

- `dart format .` — passed; no further formatting changes after the final run.
- `flutter analyze` — passed with no issues.
- `flutter test` — passed (174 tests).
- `npm run test:emulator` — passed (17 tests).
- `npm run test:rules` — 91 passed; one unrelated existing payment-claim test
  fails because it reads the same response body twice (`response.json()`).
- Delivery-filtered Firestore rules tests — passed (16 tests), including valid
  international-format contact data and protected-field update rejection.
- `flutter build apk --debug` — passed. Gradle emitted existing Kotlin plugin
  migration and Android SDK XML version warnings.
- Firestore rules were not deployed.

## Remaining limitations

Older delivery orders may not have recipient/contact details and remain
readable; those details are not invented or backfilled. The Firestore rules
suite has the existing payment-claim test failure described above. No
authorized Flutter device was connected for a hot restart.
