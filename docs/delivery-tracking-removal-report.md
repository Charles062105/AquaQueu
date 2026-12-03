# Delivery Tracking Removal Report

## Audit findings

The application source was audited for rider GPS streams/subscriptions,
continuous location writes, moving-rider markers, automatic route updates,
background location work, and tracking-only navigation/actions. No such
real-time rider-tracking implementation or location listener was present in
the current code. In particular, there are no `getPositionStream` or
`positionStream` subscriptions in `lib/`.

The existing location functions serve address selection: the customer
OpenStreetMap picker uses a one-time current-position lookup and allows the
customer to pin/verify the delivery destination. `OrderLocationMap` displays a
static destination pin, not a rider. These features remain in place.

No map/location package, Android/iOS permission, or source file was removed:
`flutter_map`, `latlong2`, and Geolocator are still required by address
selection and destination display. No tracking-specific files existed to
delete, and no live tracking, automatic route refresh, or automatic status
change was added.

## Replacement customer experience

Order details show:

- The current status badge and a plain-language status description.
- The order reference and chronological status timeline.
- Recipient name, contact number, delivery address, and scheduled slot for
  delivery orders.
- The retained static destination pin when the order has selected coordinates.

Stored `Out for Delivery` is shown to customers as **On Delivery** in details,
the timeline, and customer order lists. Administrator actions and stored
status/history values remain `Out for Delivery`. Delivery/delivered/cancelled
state changes continue to require authorized administrator actions, valid
transitions, and existing history/audit records.

## Changed files

The implementation files and tests changed for this update are listed in
[delivery-information-update.md](./delivery-information-update.md#changed-files).
This report itself is new. No files were deleted by this update.

## Validation results

- Source audit found no real-time rider location subscription or continuous
  tracking code.
- `flutter analyze` — passed.
- `flutter test` — passed (174 tests).
- `npm run test:emulator` — passed (17 tests).
- `npm run test:rules` — 91 passed; one unrelated existing payment-claim test
  reads a response body twice and fails.
- Delivery-filtered Firestore rules tests — passed (16 tests).
- `flutter build apk --debug` — passed.
- No rules deployment occurred.

## Remaining limitations

There is no rider location or live ETA capability. Current delivery progress
depends on administrators updating order status through the existing lifecycle.
Orders created before recipient/contact fields were introduced remain readable
but may not show those fields.
