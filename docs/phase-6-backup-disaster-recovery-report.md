# Phase 6: Backup and Disaster Recovery Verification

## Status

**Repository and local emulator verification complete. Production backup and
restore verification remains blocked.** A read-only Firebase CLI query of the
configured production project's native Firestore backup schedules returned an
empty list, and its backup inventory returned an empty result. This does not
rule out exports or backups managed outside Firestore's native backup service.
No restore exercise or evidence for the other requested controls was available.

## Initial audit

- [`firebase.json`](../firebase.json) configures the Firestore rules and
  indexes files, and local Auth/Firestore emulators. It contains no scheduled
  backup, point-in-time recovery, retention, or restore configuration.
- [`package.json`](../package.json) provides local emulator seeding and test
  commands, but no production backup/export or restore workflow.
- [`docs/emulator-testing.md`](./emulator-testing.md) describes isolated demo
  emulators; it does not describe a production backup or disaster recovery
  runbook.
- Firestore data includes profiles, products, orders, delivery slots, audit
  actions, and QR references. Firebase Authentication users are managed by a
  separate service and are not represented by a Firestore-only export.
- No production Firebase/GCP backup configuration, backup inventory,
  retention policy, recovery objectives, or restore evidence was available
  from the repository. Production state remains unverified.
- On 2026-11-08, read-only Firebase CLI queries against the configured project
  `aquaqueue-af8d3` returned `[]` for
  `firebase firestore:backups:schedules:list` and `{}` for
  `firebase firestore:backups:list`. This confirms that no native Firestore
  backup schedules or backups were returned by those APIs at query time. It
  does not inspect Cloud Storage exports, third-party backups, or other
  externally managed recovery systems.

## Approved scope and plan

The approved Phase 6 scope is verification, not production deployment. The
work performed was:

1. Inspect checked-in Firebase configuration, scripts, and emulator
   documentation for backup/restore capability.
2. Exercise the existing Firebase Emulator Suite export and import with
   synthetic demo data, without changing project files or using production.
3. Record what is confirmed, absent, and blocked, and identify the evidence
   required for production acceptance.

No application code, Firestore rules, indexes, Firebase configuration,
migrations, or production settings were changed.

## Findings register

| ID | Classification | Module | Existing implementation and verified behavior | Expected behavior | Severity | Recommended correction |
|---|---|---|---|---|---|---|
| BDR-01 | CONFIRMED (native Firestore backups only) | Production Firestore backup API | Read-only CLI calls returned an empty Firestore backup-schedule list and empty backup inventory for `aquaqueue-af8d3` on 2026-11-08. External exports/backups were not inspected. | Production data should have an owner-approved, recoverable backup strategy with defined retention and recovery objectives. | HIGH | Have the Firebase/GCP owner confirm whether another approved backup system exists; if not, configure one and verify its schedule. |
| BDR-02 | CONFIRMED | Local Auth/Firestore emulator | Exported seeded demo Auth/Firestore data, started the emulators using that export, signed in to the restored Auth fixture, and read its administrator profile and a seeded product. The round-trip succeeded. | Local recovery fixtures should be importable for repeatable development/testing. | LOW | Keep emulator export/import as a local test aid only; do not use it as the production backup plan. |
| BDR-03 | PARTIALLY VERIFIED | Production Firebase/GCP | Native Firestore backup API returned no schedules or backup entries; Cloud Storage or third-party backup configuration, coverage, IAM, retention, and any production restore were not verifiable. | Verify actual backup coverage, schedule, retention, encryption/location, last successful backup, and restoration into an isolated target. | HIGH | Obtain redacted evidence from the project owner for external backup systems and perform an owner-approved, non-production restore drill. |
| BDR-04 | NOT PRESENT | Recovery policy | No repository record defines RPO, RTO, retention, or an end-to-end recovery procedure for Firestore and Auth. | Document recovery objectives, service ownership, restore order, validation, and escalation steps. | MEDIUM | Establish and approve operational recovery objectives and a runbook before release. |

## Reproduction and test evidence

The local-only rehearsal used the existing `test/emulator/seed.mjs` fixture
with the `demo-aquaqueue` project:

1. Started only the Auth and Firestore emulators and seeded three test users
   and three products.
2. Exported emulator data on clean shutdown.
3. Restarted the same emulators with the export imported.
4. Signed in as the seeded test administrator and verified the restored
   profile role and a seeded product through authenticated Firestore reads.
5. Stopped the emulators and removed the temporary export.

All emulator endpoints were loopback and no production data or accounts were
used. This demonstrates that the local emulator export/import path works; it
does **not** test managed Firestore backups, Firebase Authentication recovery
from production, configured retention, IAM, or a production restore.

Separate read-only production metadata checks were run:

- `firebase firestore:backups:schedules:list --project aquaqueue-af8d3 --json`
  returned `{"status":"success","result":[]}`.
- `firebase firestore:backups:list --project aquaqueue-af8d3 --json` returned
  `{"status":"success","result":{}}`.

These queries did not modify project data or settings. They do not establish
whether scheduled exports to Cloud Storage or backups managed outside the
Firestore backup API exist. No new test code was added, and no production
restore or physical-device test was performed.

## Dependencies and regression risks

- Production verification depends on an authorized Firebase/GCP owner
  confirming any external backup configuration and approving an isolated
  restore test.
- Firestore-only recovery may omit Firebase Authentication accounts and other
  project configuration. The recovery plan must account for each required
  service separately, including rules and indexes.
- Restore exercises must target an isolated non-production project to avoid
  overwriting or exposing live customer data.
- Backup retention, location, encryption, and restore access must follow the
  organization's legal, privacy, and operational policies.

## Phase acceptance

- Initial audit and scoped plan: complete.
- Repository backup capability: verified absent.
- Local export/import test: passed.
- Native Firestore backup schedule and inventory: queried; none returned.
- External backup coverage, retention, permissions, restore procedure, restore
  test, RPO, and RTO: **not verified**.
- Production changes/deployment: none.

The production objective of Phase 6 remains blocked pending Firebase/GCP
owner evidence and an approved isolated restore drill. Phase 7 has not started.
