# AquaQueue Phase 5 Report

## Summary

The revised Phase 5 work audited existing administrator and order/payment
functionality, then added only QR generation, customer QR display, and a
read-only administrator QR scanner. Existing dashboard, product management,
order management, checkout, status, payment, and map/location functionality
were preserved. No production Firestore rules were inspected or deployed.

The implementation audit and schema/security details are in
[`phase-5-audit.md`](./phase-5-audit.md).

## Functionality already present

- The authenticated user's role is loaded from the trusted `users/{uid}`
  profile. Named admin routes and the admin shell gate admin screens, and
  Firestore rules independently enforce administrator permissions.
- The administrator dashboard, product management, and order management
  already existed. Existing admin order screens/service support the established
  order-status transitions and payment confirmation; they were not rebuilt or
  changed for QR scanning.
- Customer checkout submits Firestore-backed orders. The existing order
  service revalidates current products and prices, creates orders
  transactionally, and uses `AQ-<yyyyMMdd>-<Firestore auto-ID>` as both the
  order document ID and order number.
- New orders start `Pending` and `Unpaid`; the existing order/payment workflow
  and status history were left unchanged.
- The customer order-details view already displayed order details and status
  history. OpenStreetMap location picking and order maps already existed and
  were reused without modification.
- Before this work, neither `qr_flutter` nor `mobile_scanner`, nor QR
  generation/scanning implementation, was present.

## Implemented

- Added cryptographically secure 256-bit random, URL-safe QR references.
  Payloads use the versioned format `AQUAQUEUE:ORDER:1:<reference>` and do not
  contain personal information, credentials, or internal order identifiers.
- New orders store `qrReference` and create an associated reservation in the
  same Firestore transaction. A reservation is stored at
  `orderQrReferences/{qrReference}` and contains only `orderId`, `customerId`,
  and server `createdAt`. Create-only rules prevent a token reservation from
  being overwritten; an improbable token collision fails the atomic write
  rather than replacing an existing reservation. Automatic collision retries
  are not implemented.
- Customer order details display the QR and order reference separately, only
  after the authenticated order stream resolves successfully. Existing orders
  without QR data show a safe unavailable message.
- Added the admin-only `/admin/qr-scanner` route and admin-shell entry, using
  the existing trusted role gate.
- The scanner validates the versioned payload, prevents concurrent duplicate
  processing, and uses the admin service to resolve the reservation and
  cross-check its associated order. It displays only an order summary
  (reference, status, payment status, total, fulfillment type, and item names).
- Invalid, unknown, permission-denied, and camera-error states are surfaced.
  Scanning performs reads only and does not change order or payment status or
  create any records.

## Data and security changes

Collections and fields used:

- `orders/{orderId}`: existing order fields plus optional `qrReference` on new
  orders. The field is immutable after creation. Existing documents do not
  require migration.
- `orderQrReferences/{qrReference}`: new create-only reservation documents
  containing `orderId`, `customerId`, and server `createdAt`.
- Existing `users/{uid}` role and `orders/{orderId}` authorization continue to
  determine administrator and customer access.

Local `firestore.rules` changes require a valid reserved QR reference on new
orders and permit only atomic reservation creation linked to that same order
and customer. Reservations cannot be listed, updated, or deleted; direct reads
are administrator-only. Existing owner-scoped order reads, admin order access,
customer role restrictions, and order/payment status protections remain in
place. Emulator tests cover customer access denial, admin lookup authorization,
reservation association, immutability, and required references.

Repository rules are not assumed to match the deployed Firebase rules. Rules
were tested locally only. No deployment was performed. After explicit review
and approval, the deployment command would be:

```powershell
firebase deploy --only firestore:rules --project aquaqueue-af8d3
```

## Files changed for the revised QR scope

Created:

- `docs/phase-5-report.md`
- `lib/features/qr/models/order_qr_reference.dart`
- `lib/features/admin/models/scanned_order_summary.dart`
- `lib/features/admin/presentation/screens/admin_qr_scanner_screen.dart`
- `test/order_qr_test.dart`

Modified:

- `docs/phase-5-audit.md`
- `pubspec.yaml` and `pubspec.lock` (`qr_flutter`, `mobile_scanner`)
- `macos/Flutter/GeneratedPluginRegistrant.swift` (dependency-generated
  registrant update)
- `firestore.rules`
- `lib/models/order.dart`
- `lib/services/firestore_order_service.dart`
- `lib/services/admin_service.dart`
- `lib/services/firestore_admin_service.dart`
- `lib/features/orders/presentation/screens/order_details_screen.dart`
- `lib/features/admin/presentation/admin_shell.dart`
- `lib/app/routes.dart`
- `lib/app/app.dart`
- `test/firestore_rules_test.mjs`
- `test/emulator/integration.test.mjs`
- `test/test_dependencies.dart`
- `test/widget_test.dart`

No files were deleted. Other pre-existing worktree changes were left intact.

## Verification

| Check | Result |
|---|---|
| `flutter pub get` | Passed |
| `flutter analyze` | Passed; no issues found |
| `flutter test --reporter expanded` | Passed: 143 tests |
| `npm run test:rules` | Passed: 67 tests |
| `npm run test:emulator` | Passed: 15 integration tests |
| `flutter build apk --debug` | Passed; generated `build/app/outputs/flutter-apk/app-debug.apk` |
| `git diff --check` | Passed; Git emitted only line-ending conversion warnings for generated registrant/lock files |
| Dart hot restart | Passed on the connected Android emulator; no runtime errors were reported afterward |
| Production Firestore rules deployment | Not performed |
| Live Firebase testing | Not performed |
| Physical-device/camera interaction | Not performed |

The debug APK build emitted the existing Flutter/Kotlin Gradle Plugin
compatibility warning, but completed successfully. Emulator tests ran against
the local Firebase Emulator Suite using the `demo-aquaqueue` project.

## Limitations

- Production Firebase rules may not include these local QR permissions and
  schema requirements. Until reviewed and deployed with approval, production
  order creation and scanner lookup may not support the new QR flow.
- Existing orders have no QR reservation and intentionally display the
  unavailable state; no migration or backfill was performed.
- Camera permission and camera hardware behavior were not exercised on a
  physical device. The scanner shows explicit permission and camera-error
  states.
- A cryptographic token collision is exceptionally unlikely; if one occurs,
  create-only reservation rules reject the transaction. The client does not
  retry with a newly generated token automatically.
- No live Firebase project behavior was verified.

## Phase boundary

Phase 6 has not started. QR scanning is read-only: it does not confirm orders,
change order/payment status, create delivery records, or perform delivery
verification. Existing order/payment workflows, QR-based actions, and rider
tracking remain outside this implementation.
