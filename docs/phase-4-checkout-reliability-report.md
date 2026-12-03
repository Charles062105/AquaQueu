# Phase 4: Checkout Reliability — Completion Report

## 1. Initial audit

Checkout caught only `OrderServiceFailure`. An unexpected exception could
leave `_isSubmitting` true, preventing another attempt. The stable order ID was
already retained after a failed request, but the idempotency match did not
compare the requested display prices with the stored order snapshot.

## 2. Approved scope

- Handle unexpected submission errors and always restore the submission state.
- Preserve the cart when the order result is not confirmed.
- Reuse a stable order ID when retrying the same request after an uncertain
  network result.
- Avoid duplicate creation while not treating a changed cart as the same
  request.
- Keep existing authentication, order validation, and payment workflows.

## 3. Implemented behavior

- Checkout now catches unexpected request errors, logs the error and stack,
  displays a safe recovery message, and uses `finally` to reset submission
  state.
- The cart is cleared only after `createOrder` returns successfully. On an
  uncertain failure, the order ID remains available so the same request can be
  retried.
- Successful submission clears the retained order ID. Cart updates that change
  product identity/name/price/availability or quantity invalidate the prior
  request ID.
- The Firestore idempotency match now compares stored item prices with the
  prices displayed for the retried request, in addition to customer, order ID,
  fulfillment details, quantities, and location.
- Existing Firestore transaction behavior remains responsible for retrying
  transient transaction conflicts; `unavailable` and `deadline-exceeded`
  errors already map to a user-facing connection message.

## 4. Files changed for this phase

- [checkout_screen.dart](../lib/features/customer/presentation/screens/checkout_screen.dart)
- [firestore_order_service.dart](../lib/services/firestore_order_service.dart)
- [test_dependencies.dart](../test/test_dependencies.dart)
- [widget_test.dart](../test/widget_test.dart)

The Phase 3 report was updated to clarify its approval checkpoint. No Firebase
rules, dependencies, or production configuration were changed in Phase 4.

## 5. Tests and execution results

- `flutter analyze` — passed; no issues found.
- `flutter test` — passed; 154 tests.
- `npm run test:emulator` — passed; 17/17 Auth/Firestore emulator integration
  tests.
- `git diff --check` — passed, with existing line-ending advisories for the
  generated macOS registrant and lockfile.

A widget test simulates a lost response after the fake service has recorded
the order. It verifies the cart remains visible, submission can be retried,
the same order ID is used, and only one order exists after recovery. Existing
tests continue to cover ordinary service failures, cart preservation, and
duplicate taps.

## 6. Regression verification

The full Flutter suite passed, including pickup and delivery checkout,
availability/price validation, order submission, cart preservation, and the
delivery-slot selection flow from Phase 3. The Auth/Firestore emulator
integration suite also passed.

## 7. Limitations

- The lost-response test uses a fake service; a real Flutter Firestore-client
  transaction was not exercised end-to-end.
- Firebase emulator tests are not production Firebase or physical-device
  tests.
- A final debug APK build succeeded, but the emulator installation attempt
  failed with `Failure calling service package: Broken pipe (32)`. The
  hot-restart request also found no active app connection.

## 8. Phase acceptance

Checkout error handling, submission-state recovery, cart preservation, and
same-request retry behavior are implemented and covered by local tests.
Production/device network-failure verification remains outstanding. Phase 5
has not been started and requires explicit approval.
