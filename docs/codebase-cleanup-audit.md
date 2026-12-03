# AquaQueue Codebase Cleanup Audit

## Scope and preservation boundary

This audit records the repository as found for the controlled cleanup task.
The worktree already contains extensive modified and untracked application,
Firestore rules, dependency, test, platform, and documentation files. Those
changes are pre-existing user work and must be preserved. In particular,
`firestore.rules`, Firebase configuration, platform configuration, dependency
manifests, and existing feature implementations are outside the cleanup scope
unless a later finding demonstrates a narrowly safe need.

The supplied task status is authoritative: Phase 6 remains blocked pending
production backup and recovery evidence, and Phase 7 is not started. This
maintenance task does not change either status or advance either phase.

## Existing architecture

- Flutter uses feature-oriented presentation code under `lib/features/`,
  shared primitives under `lib/core/`, and named `Navigator` routes.
- Provider owns authentication, product/catalog, cart, order, and administrator
  presentation state.
- Services coordinate feature operations. Firestore-specific implementations
  live in services, while authentication/profile/product data also use
  repository interfaces and concrete repositories.
- Models define customer/product/order data and order lifecycle rules. Firestore
  rules independently enforce authorization and mirror selected business
  invariants; that duplication is a required trust-boundary check, not dead
  application code.
- Reusable buttons, fields, cards, empty states, loading indicators, status
  chips, and quantity controls already exist under `lib/core/widgets/`.
- Currency/date display is centralized in `AppFormatters`; shared colors,
  spacing, and application constants are also defined centrally.
- `docs/system-architecture.md`, `docs/database-design.md`,
  `docs/security.md`, and the phase reports describe the architecture and
  Firebase boundary. The deployed production rules/indexes and production
  backup/recovery evidence are not established by this repository audit.

## Baseline and worktree

Before implementation:

- `git status --short --untracked-files=all` showed extensive existing changes;
  no existing changes were discarded or overwritten.
- `flutter test --machine` completed successfully: 166 test events, 0 failed
  events, 0 error events. This is the repository's observed baseline for this
  checkout; it supersedes the prompt's expected 151-test baseline.
- `flutter analyze` completed with **No issues found**.
- `git diff --check` completed successfully. Git emitted line-ending
  normalization warnings for existing working-copy files, not whitespace
  errors.
- The test baseline is local Flutter test execution. No Firebase emulator,
  production, device, deployment, or release verification is claimed.

## Findings and opportunities

| Area | Finding | Severity | Proposed disposition |
|---|---|---:|---|
| UI/widgets | Shared UI primitives are already used across feature screens. Similar individual layouts have different data and actions; no safe broad widget extraction was established. | Low | Keep current widgets and feature-specific layouts. |
| Business logic | Dart order-transition logic is mirrored in Firestore rules. These implementations protect different execution boundaries and must remain aligned. | High risk if consolidated | Do not alter either lifecycle or rules in this cleanup. |
| Validation/utilities | Identical required-field checks and email syntax checks are separately implemented in login, registration, profile recovery, and checkout. Login also repeats its email syntax check for reset-email prevalidation. The trimming, regex, and displayed messages are consistent. | Medium | Add a small shared validator utility, retain context-specific messages and reset-flow behavior, and cover the shared behavior with tests. |
| Formatting/constants | Currency and date display already use `AppFormatters`; delivery fee and shared colors already have central definitions. | Low | No changes needed. |
| Data/services | Product/customer/order/admin Firestore access is separated according to use case. Query differences and transaction boundaries are functional; no redundant service method or query was proven safe to remove. | Medium | Preserve boundaries and Firestore behavior. |
| State/streams | Providers and stream subscriptions serve distinct screens and lifetimes. No duplicate listener or disposal defect was proven by this bounded review. | Medium | Do not merge state or stream handling without feature-specific evidence. |
| Navigation/auth | Named routes and role checks provide separate startup, route, and data authorization boundaries. They are intentionally layered. | High risk if consolidated | Preserve route guards, role checks, and authentication behavior. |
| Models/compatibility | Product aliases and theme/color export files preserve existing imports. Some are referenced by app code or tests; unused aliases are not assumed removable. | Low | Retain compatibility exports. |
| Unused code | `lib/app/theme/app_text_styles.dart` defines `AppTextStyles` but has no references in `lib/` or `test/`. It has no initialization or other required side effects. | Low | Remove this isolated, unreferenced style definition after recording the finding. |
| Dependencies/assets/docs | No dependency or asset was demonstrated to be unused. Existing roadmap and phase documents contain historical status that must not be rewritten as part of this cleanup. | Low | Do not change dependencies, assets, phase reports, Firebase files, or unrelated documentation. |

## Redundancy assessment

The strongest supported cleanup is the repeated field/email validation behavior.
Centralizing that exact behavior reduces drift without changing validation
messages, backend validation, or authentication semantics. Removing the
unreferenced `AppTextStyles` definition is a small dead-code cleanup; the
similarly named compatibility exports remain in place.

The other apparent overlaps—Dart and rules lifecycle validation, repeated
authorization checks at different boundaries, and shared versus feature-specific
widgets—are intentional or have not been proven redundant. No schema, document
field, payment, refund, lifecycle, permission, delivery-capacity, or inventory
behavior should change.

## Risks and dependencies

- Validation changes can affect form error text and whitespace handling.
  Existing messages and trim/regex semantics must remain unchanged, and tests
  must cover empty, whitespace-only, valid, and malformed input.
- The repository is already dirty in files spanning most critical features.
  Any unexpected overlap with existing changes must be stopped and reviewed;
  no reset, checkout, clean, or broad replacement is permitted.
- The rules and lifecycle policy are mirrored intentionally. This cleanup must
  not edit Firestore rules, indexes, Firebase production configuration, or
  deploy anything.
- Removing the unused style definition must not remove the theme, color
  compatibility exports, or other UI components.
- Full Flutter analysis and the full Flutter test suite are required after the
  cleanup changes. The test baseline is 166 events for this checkout.
