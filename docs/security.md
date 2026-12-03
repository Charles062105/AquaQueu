# AquaQueue Security Model and Deployment Boundary

## Scope and source of truth

This document describes the client and the rules currently in this repository.
It is not evidence that the production Firebase project uses the same rules,
indexes, or settings. The rules in [`../firestore.rules`](../firestore.rules)
and emulator tests are local source. No Firebase deployment or live
production-rule comparison was performed for this handover.

## Authentication and role verification

- Firebase Authentication uses email and password.
- Protected application areas require a signed-in identity and a corresponding
  `users/{uid}` profile.
- The role in the profile controls customer/admin UI routing, but UI gating is
  not the authorization boundary.
- Repository rules look up the caller's profile and require its role to be
  `customer` or `admin` for the relevant operations.
- Public registration creates a customer profile. The profile rules require
  the role to be `customer` and the email to match the authenticated token.
  Profile updates are restricted to permitted personal fields; a customer
  cannot change their role through the rules.
- Administrator provisioning must be performed by a trusted operator. Do not
  expose role assignment through public registration or client UI.

### Administrator provisioning and revocation

The application has no administrator-management screen. A trusted Firebase
project owner must verify the person and account UID, then provision the
administrator role through the Firebase Console or another controlled
privileged process. Public registration creates only customer profiles, and
the app's client rules do not permit customers or administrators to grant or
revoke roles. Keep the approver, target UID, reason, and effective time in the
organization's access-change record; these privileged console changes are not
written to the app's `adminActions` collection.

To revoke administrator access, a project owner must change the profile role
to `customer` (or remove the profile) through the trusted process. For an
urgent account compromise, also disable the Firebase Authentication account
and revoke its refresh tokens. Firestore rules check the profile role on
requests; the app now watches the signed-in profile and removes the
administrator experience when the role changes while the client is connected.
Offline clients can retain cached UI/data until they reconnect, and Firebase
Authentication account disablement alone may not invalidate an already-issued
ID token immediately. Do not rely on hiding admin screens as the security
boundary.

Email/password authentication is used. This repository does not configure
multi-factor authentication or an administrator idle timeout. Project owners
should review Firebase Authentication controls and establish an operational
session policy before production use.

## Repository Firestore permissions

These are the permissions encoded in the checked-in rules, not a statement
about deployed production rules:

| Data | Read | Create | Update | Delete |
|---|---|---|---|---|
| `users/{uid}` | Owner can get own profile; admin can get/list | Owner can create a valid customer profile | Owner may change permitted personal fields without changing role/identity fields | Denied |
| `products/{productId}` | Signed-in users | Admin only, with validated fields | Admin only, with validated fields and immutable purchase snapshots unaffected | Denied |
| `orders/{orderId}` | Owner's own order or admin; query must satisfy the rules | Customer only, for self, with validated product snapshots, totals, delivery and initial states | Admin only, for valid lifecycle or payment changes with required audit records | Denied |
| `orders/{orderId}/statusHistory/{entryId}` | Order owner or admin | Admin only, with matching status transition/audit writes | Denied | Denied |
| `adminActions/{actionId}` | Admin only | Admin only, validated and linked to the operation | Denied | Denied |
| `orderQrReferences/{reference}` | Admin can resolve an exact reference; listing is denied | Created atomically with the corresponding order by its customer | Denied | Denied |

Unmatched documents are denied by the final catch-all rule.

### Customer data and location

Customer profiles contain name, email, phone number, and address. Owners may
read their own profile; administrators can read profiles and list users. The
dashboard uses an aggregate customer count, which requires the administrator
profile-list permission. As a result, every administrator can enumerate the
full user documents, not merely the fields needed for order fulfillment.
Preserving the customer-count feature was an explicit Phase 5 decision; reduce
this access only with an approved dashboard/schema redesign.

Orders are readable by their owner and administrators. An optional delivery
pin is stored as coordinates on the delivery order, is immutable after order
creation, and is not collected in the background. The location picker explains
the use before requesting foreground device location and still requires a
typed delivery address. OpenStreetMap tile requests disclose the approximate
map viewport to its tile service. Exact coordinates are sent to Google Maps
only if a user explicitly chooses **Open in Maps**.

The application has no in-app account deletion or defined customer-data
retention/erasure schedule. Profiles and orders must therefore be retained or
removed only under an owner-approved operational and legal policy; no
automatic deletion is implemented.

## Order, payment, and audit controls

- Customer order creation validates ownership, current product availability and
  prices, item arithmetic, subtotal, delivery fee, total, delivery/pickup
  fields, initial `Pending` order status, initial `Unpaid` payment status, and
  creation timestamp.
- Customers cannot update or delete orders. Admin status changes must follow
  the lifecycle in the application model and are checked in rules.
- Payment state is separate from the order lifecycle. The repository supports
  cash methods and an admin confirmation from `Unpaid` to `Paid`; the order
  status and payment status are not interchangeable.
- Admin status/payment operations require matching server-timestamped records
  in `statusHistory` and/or `adminActions` in the same atomic write.
  History/audit records cannot be changed or deleted by clients.
- Product writes are admin-only. Product deletion is denied.

## QR behavior

- An order receives a random reference and a corresponding
  `orderQrReferences/{reference}` record in the same atomic creation.
- The reference resolves to an order for admin lookup; collection listing is
  denied. The app's scanner is restricted to the administrator experience.
- Scanning is read-only and does not by itself mark an order delivered or paid.
  A separate confirmed admin action is required. QR-bearing delivery
  transitions require the matching scanned reference.
- A repository rule or emulator test does not establish that the production
  rules are identical.

## Deployment and operational cautions

1. Before release, an authorized Firebase owner must compare and review the
   deployed rules and indexes against the checked-in versions.
2. Deploy rules/indexes only through the project's approved change process;
   this documentation task did not deploy them.
3. Configure and review administrator accounts using a trusted process. Never
   trust a client-provided role or a hidden/visible UI control.
4. Use emulator tests for local policy checks and non-production fixtures.
   Never point the repository's emulator scripts at production.
5. Treat Firebase client configuration as public application configuration,
   not as a substitute for rules. Do not publish private credentials, user
   information, signing credentials, or service-account keys.
6. This review did not test live accounts, production rules, production data,
   or physical-device camera/location behavior.
