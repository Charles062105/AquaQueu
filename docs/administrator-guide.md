# AquaQueue Administrator Guide

Administrator access must be provisioned by a trusted operator. The public
registration flow creates customer accounts only. Administrator screens being
visible is not proof of server authorization; the configured Firestore rules
must also authorize each operation.

## Sign in and dashboard

1. Sign in with the administrator account provisioned for the application.
2. The app reads the account profile role and opens the administrator area only
   for a recognized admin profile.
3. Review dashboard metrics. Recorded sales are based on orders that are both
   **Delivered** and **Paid**. Cash actually returned is shown separately from
   those sales; the dashboard refreshes after admin mutations.
4. Use the in-app logout action to end the session.

## Product management

- Review the product list and current availability.
- Create products with the required product fields and valid price/category.
- Edit supported product details and availability. Category is displayed but
  is not editable in the current edit flow.
- Product records cannot be deleted through the app. Disable availability
  instead. Existing order item snapshots remain unchanged when a product is
  edited.
- Product creation and edits are saved atomically with an immutable audit
  action tied to the product. A failed audit write means the product change
  is rejected as well.

## Order management

1. Open the order list to review recent orders. Search and filter using the
   controls available in the screen.
2. Open an order to inspect customer/order details, item snapshots, payment
   state, status history, and any delivery map pin.
3. Apply only an allowed lifecycle transition. The lifecycle is:
   - Pending → Confirmed or Cancelled
   - Confirmed → Preparing or Cancelled
   - Preparing → Out for Delivery for delivery orders; Delivered for pickups;
     either may be Cancelled
   - Out for Delivery → Delivered or Cancelled for delivery orders
   - Delivered and Cancelled are final
4. For QR-bearing orders, completing a delivery transition requires the
   matching scanned reference. Review the order and confirm the explicit
   action; scanning alone is read-only.
5. Payment confirmation is a separate action from order-status changes. For
   supported cash orders, mark the payment **Paid** only after confirming
   receipt. It does not automatically deliver or complete the order.
   For InstaPay QR orders, inspect each pending transfer reference and amount.
   Verify the transfer in the receiving account before choosing **Verify and
   apply payment**; reject unverifiable submissions with a reason. Approval
   updates the paid amount and remaining balance, and the final installment
   marks the order **Paid**. The app does not verify transfers automatically.
6. For a **Paid** and **Cancelled** order, initiate the full refund from the
   order details or QR lookup. This records the refund workflow as initiated,
   not cash returned. After the cash has actually been returned, use the
   separate **Record cash returned** action. The original payment remains
   recorded as **Paid**; refund milestones, amounts, administrator identities,
   and server timestamps are retained in the order's append-only history.

Status changes, payment confirmations, refund milestones, and applicable
product mutations write audit records. Status/refund history and audit entries
are read-only after creation.
Firestore rules are the authorization boundary; a client error or hidden
control is not a substitute for server-side permission.

## QR scanner

Use the scanner from the administrator area and grant camera permission when
Android requests it. Scan the order QR to resolve its reference and review the
result. Unknown or invalid references should not be treated as verified
orders. Use the separate confirmation/action flow to perform an allowed
operation. The scanner does not confirm payment.

Camera hardware/permission behavior has not been verified on a physical device
as part of this handover.

## Security and operational limitations

- Do not share administrator credentials or provision admin roles through the
  public app.
- Confirm production Firestore rules and indexes independently before using
  production accounts; repository files do not prove deployed configuration.
- Order lists currently stream matching orders without pagination. Large
  collections may affect performance and should be monitored.
- Do not use the app to record online payments, rider tracking, or other
  unsupported workflows.
