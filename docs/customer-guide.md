# AquaQueue Customer Guide

This guide covers customer functionality present in the current app. Labels
may vary slightly by screen size or app version.

## Create an account and sign in

1. Open the app and choose **Register**.
2. Enter the requested name, email, phone number, address, and password, then
   submit the form. Public registration creates a customer account.
3. Sign in with the registered email and password. Use the password-reset
   action on the login screen if you cannot sign in.
4. Use **Logout** from the profile/account area to end the signed-in session.

If authentication succeeds but the profile cannot be loaded, follow the
in-app recovery guidance; do not attempt to edit account roles.

## Browse products and manage the cart

1. Open the product catalog to see available products.
2. Search by product name and use the available category/filter controls.
3. Open a product to review its information and add it to the cart.
4. In the cart, adjust quantities or remove items. The cart is held in memory;
   it is not a server-side saved cart and can be lost when the app is closed.
5. Checkout revalidates current product price and availability before order
   creation. The order stores a snapshot of its items and prices.

## Choose pickup or delivery and submit an order

- **Pickup:** Choose pickup and review the cash-on-pickup or QR-payment total. Pickup has no
  delivery fee, address, preferred delivery date/time, or map coordinate.
- **Delivery:** Enter the required delivery address and preferred date/time.
  The current delivery fee is shown during checkout. Optionally select a map
  pin or request foreground current location after the location explanation
  and permission prompt. A map pin supplements, but does not replace, the
  required address.
- Choose InstaPay QR or the applicable cash option (cash on pickup or cash on
  delivery). QR transfers use a static code, so enter the amount shown in your
  banking or e-wallet app.

Review the order before submitting. If the submit button is unavailable while
the request is in progress, wait for the result rather than repeatedly
submitting. A successful order begins as **Pending** and **Unpaid**.

## Follow orders and view the QR code

Open order history to see your orders, then open an order for its details and
live status timeline. The app subscribes to status/history updates while
viewing details. The order QR code is available in the order details; it is a
reference for administrator verification, not proof of payment.

For an InstaPay QR order, open the order details, choose half of the remaining
balance or the full remaining balance, scan the payment QR in your banking or
e-wallet app, then submit the transfer reference. A submitted claim stays
pending until an administrator verifies the transfer; the app does not verify
bank transfers automatically. The payment QR is separate from the order QR
shown for order handover verification.

Only an administrator can use the scanner. Scanning does not automatically
change payment or delivery status. Contact the administrator if a QR code
cannot be read or an order appears incorrect.

## Profile

Open the profile/account area to view or update permitted personal information
and to log out. Role changes are not customer profile functionality.

## Limitations

- The cart is not persisted between app sessions.
- InstaPay claims are manually reviewed; do not treat a submitted reference as
  confirmation that a transfer was received.
- Map tiles and current-location behavior depend on network, device location
  services, and permission settings.
- Physical-device camera/location behavior and live production Firebase
  behavior have not been established by the repository's automated tests.
