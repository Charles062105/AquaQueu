# Development Roadmap and Current Status

This page summarizes the implemented phases and current verification boundary.
Detailed phase-time results and caveats remain in each linked report; historical
reports are not rewritten to imply that their earlier verification was
repeated later.

## Phase status

- **Phase 1 — Foundation:** Flutter app foundation, Material theme, shared
  widgets, and named navigation. See [phase-1-report.md](./phase-1-report.md).
- **Phase 2 — Customer interface:** Customer-facing catalog, cart, checkout,
  order, and profile experience. See the Phase 2 records in `docs/`.
- **Phase 3 — Firebase authentication:** Email/password authentication,
  customer profiles, product reads, and role-aware access. See
  [phase-3-report.md](./phase-3-report.md) and
  [phase-3-readiness-report.md](./phase-3-readiness-report.md).
- **Phase 4 — Customer ordering:** Provider-backed in-memory cart,
  transaction-based Firestore order creation, and customer order history and
  details. See [phase-4-report.md](./phase-4-report.md).
- **Phase 5 — Administrator and QR foundation:** Admin dashboard, product and
  order management, payment confirmation, audit records, and QR support. See
  [phase-5-report.md](./phase-5-report.md).
- **Phase 6 — Order processing:** Admin-only lifecycle transitions, append-only
  status history, customer status tracking, and QR verification controls. See
  [phase-6-report.md](./phase-6-report.md).
- **Phase 7 — Quality assurance and location:** QA coverage and optional
  OpenStreetMap delivery pins with foreground location selection. See
  [phase-7-report.md](./phase-7-report.md).
- **Phase 8 — Handover and release preparation:** Current documentation,
  release configuration audit, and regression results are recorded in
  [phase-8-report.md](./phase-8-report.md) when complete.

## Deployment boundary

Prior phase reports may describe deployment assumptions or phase-time status.
For current release preparation, use the explicit boundary documented in
[security.md](./security.md): checked-in rules/indexes and emulator results do
not verify production Firebase configuration. No Firebase rules/configuration
deployment is part of Phase 8.

## Current known work before distribution

- Replace the debug signing configuration with owner-controlled production
  signing, then verify the signed artifact.
- Have the Firebase owner verify production rules, indexes, Authentication,
  and administrator provisioning.
- Conduct controlled physical-device tests for camera and location permission
  flows and confirm live map/network behavior.
- Review operational/store requirements and perform an approved release
  review.

These items are release preparation requirements, not a start of a subsequent
development phase.
