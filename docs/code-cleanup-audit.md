# AquaQueue Code Cleanup Audit

## Scope and preservation

The review covers Flutter source and tests, documentation, assets, Android and
Firebase configuration, dependency declarations, routing, state management,
services, repositories, models, and shared widgets. `integration_test/` is not
present. The worktree was already extensively modified before this cleanup;
those edits are treated as user work and must be preserved. In particular,
Firestore rules, Firebase project configuration, platform configuration,
dependency versions, business workflows, and historical phase reports are not
cleanup targets.

## Baseline

Before cleanup:

- `flutter analyze`: no issues found.
- `flutter test`: passed; the runner reported 165 tests (`+165`, zero failures).
- `dart format --output=none --set-exit-if-changed .`: reported three files
  needing formatting: `admin_orders_screen.dart`,
  `admin_qr_scanner_screen.dart`, and `checkout_screen.dart`.
- No Firebase rules or integration emulator tests were run at baseline. The
  Firebase CLI requires Java 21 or newer; the available Java runtime is 17.
- An Android debug build had succeeded during the preceding QR-payment work.
  No baseline APK rebuild is claimed for this cleanup.
- `git status --short` showed extensive pre-existing modifications and
  untracked files. No pre-existing changes were reverted.

## Findings

| Area | Finding | Disposition |
|---|---|---|
| Architecture | Feature folders, Provider state, named Navigator routes, service/repository boundaries, and shared widgets are established and connected. | Retain. Avoid cosmetic moves or state/routing changes. |
| Firebase and business rules | Dart lifecycle, payment, refund, authorization, delivery-capacity, and sales rules intentionally overlap with Firestore Rules at separate trust boundaries. | Retain both implementations; do not modify rules, schemas, Firebase configuration, or deploy. |
| Formatting | Three Dart files fail the repository formatter check. | Apply `dart format` to those files only. |
| Mock products | `MockProducts.all` and `byId` are used by test fixtures. `MockProductsService` has no references in source, tests, routes, or scripts. | Keep test data; remove only the unused service wrapper. |
| Duplicate path/exports | `lib/features/products/data/mock_products.dart` only re-exports `services/mock/mock_products.dart` and has no in-repository imports. The service file remains the canonical sample-data implementation. | Remove the unreferenced forwarding file after confirming references. |
| Theme compatibility export | `lib/app/theme/app_colors.dart` forwards to core colors and is imported by a widget test. | Retain; it is referenced. |
| Formatting and validation | Currency/date formatting and required/email validation are already centralized in `AppFormatters` and `AppValidators`. | Reuse existing helpers; do not add another utility layer. |
| Dependencies/assets | All declared runtime dependencies have source or platform integration references. The declared InstaPay QR asset is used by the payment panel. | Remove no dependencies or assets. |
| Tests and docs | Existing tests cover customer/admin flows and payment/QR behavior; security, setup, and historical phase documents are present. | Preserve tests and historical reports; update only cleanup-specific documentation. |
| Initialization | `main.dart` selects production versus debug-only emulator options, initializes the app idempotently, configures emulator endpoints, and composes service implementations. | Retain; no safe simplification is demonstrated. |

## Planned changes and risks

1. Format the three identified Dart files. This is whitespace-only, but the
   formatted diff will be reviewed to ensure it does not alter behavior.
2. Remove the unused `MockProductsService` wrapper and the unused forwarding
   export file. Keep the sample products because tests rely on them.
3. Do not remove any dependencies, assets, Firebase/platform files, test
   coverage, compatibility exports that are referenced, or historical
   documentation.
4. Run formatting verification, Flutter analysis and tests, Firebase emulator
   tests, and an Android debug APK build after cleanup. Emulator tests may
   remain blocked by the local Java version.

The main risk in deleting the forwarding export is an out-of-repository
consumer; this is a private application (`publish_to: none`), and a
repository-wide reference search found no consumers. No schema or business
behavior changes are planned.
