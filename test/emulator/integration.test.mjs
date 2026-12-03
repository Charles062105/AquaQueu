import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { before, test } from 'node:test';

import {
  arrayValue,
  assertEmulatorEnvironment,
  authRequest,
  booleanValue,
  commit,
  commitAsEmulatorOwner,
  documentWrite,
  documentsUrl,
  emulatorOnlyPassword,
  getDocument,
  integerValue,
  mapValue,
  passwordResetRequest,
  responseJson,
  signIn,
  stringField,
  stringValue,
  timestampTransform,
} from './emulator_helpers.mjs';
import { seedEmulatorData } from './seed.mjs';

let admin;
let customerOne;
let customerTwo;
let product;
let pickupOrderId;
let deliveryOrderId;

function statusKey(status) {
  return {
    Confirmed: 'confirmed',
    Preparing: 'preparing',
    'Out for Delivery': 'out_for_delivery',
    Delivered: 'delivered',
  }[status];
}

function qrTokenFor(orderId) {
  return createHash('sha256').update(orderId).digest('base64url');
}

function statusTransitionWrites(orderId, status, adminId, previousStatus) {
  const key = statusKey(status);
  const orderTransforms = [timestampTransform('statusUpdatedAt')];
  if (status === 'Confirmed') {
    orderTransforms.push(timestampTransform('confirmedAt'));
  }
  return [
    documentWrite(
      `orders/${orderId}`,
      { orderStatus: stringValue(status) },
      { mask: ['orderStatus'], transforms: orderTransforms },
    ),
    documentWrite(
      `orders/${orderId}/statusHistory/${key}`,
      {
        status: stringValue(status),
        previousStatus: stringValue(previousStatus),
        actionDescription: stringValue(
          `Order status changed from ${previousStatus} to ${status}`,
        ),
        changedBy: stringValue(adminId),
      },
      { transforms: [timestampTransform('changedAt')] },
    ),
    documentWrite(
      `adminActions/status-${orderId}-${key}`,
      {
        adminId: stringValue(adminId),
        action: stringValue('order_status_changed'),
        targetId: stringValue(orderId),
        previousStatus: stringValue(previousStatus),
        status: stringValue(status),
        ...(status === 'Delivered'
          ? { verifiedQrReference: stringValue(qrTokenFor(orderId)) }
          : {}),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
  ];
}

function paymentConfirmationWrites(orderId) {
  return [
    documentWrite(
      `orders/${orderId}`,
      {
        paymentStatus: stringValue('Paid'),
        paidAmount: integerValue(100),
      },
      {
        mask: ['paymentStatus', 'paidAmount'],
        transforms: [timestampTransform('paidAt')],
      },
    ),
    documentWrite(
      `adminActions/payment-${orderId}`,
      {
        adminId: stringValue(admin.localId),
        action: stringValue('payment_confirmed'),
        targetId: stringValue(orderId),
        previousPaymentStatus: stringValue('Unpaid'),
        paymentStatus: stringValue('Paid'),
        amount: integerValue(100),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
  ];
}

function orderWrites(customerId, orderId, deliveryType) {
  const delivery = deliveryType === 'delivery';
  const quantity = 2;
  const unitPrice = 50;
  const subtotal = quantity * unitPrice;
  const deliveryFee = delivery ? 30 : 0;
  const qrReference = createHash('sha256')
    .update(orderId)
    .digest('base64url');
  return [
    documentWrite(
      `orders/${orderId}`,
      {
        orderNumber: stringValue(orderId),
        customerId: stringValue(customerId),
        items: arrayValue([
          mapValue({
            productId: stringValue(product.id),
            productName: stringValue(product.name),
            unitPrice: integerValue(unitPrice),
            quantity: integerValue(quantity),
            lineTotal: integerValue(subtotal),
          }),
        ]),
        deliveryType: stringValue(deliveryType),
        recipientName: delivery
          ? stringValue('Integration Test Recipient')
          : { nullValue: null },
        contactNumber: delivery
          ? stringValue('09171234567')
          : { nullValue: null },
        deliveryAddress: delivery
          ? stringValue('12 Emulator Street')
          : { nullValue: null },
        preferredDate: delivery
          ? stringValue('2030-01-01')
          : { nullValue: null },
        preferredTime: delivery
          ? stringValue('10:00 AM')
          : { nullValue: null },
        subtotal: integerValue(subtotal),
        deliveryFee: integerValue(deliveryFee),
        totalAmount: integerValue(subtotal + deliveryFee),
        paymentMethod: stringValue(
          delivery ? 'Cash on Delivery' : 'Cash on Pickup',
        ),
        paymentStatus: stringValue('Unpaid'),
        paidAmount: integerValue(0),
        orderStatus: stringValue('Pending'),
        qrReference: stringValue(qrReference),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
    documentWrite(
      `orderQrReferences/${qrReference}`,
      {
        orderId: stringValue(orderId),
        customerId: stringValue(customerId),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
  ];
}

async function seedOrder(customerId, orderId, deliveryType) {
  const response = await commitAsEmulatorOwner(
    orderWrites(customerId, orderId, deliveryType),
  );
  assert.equal(
    response.ok,
    true,
    `Emulator fixture failed (${response.status}): ${await response.text()}`,
  );
}

async function walkOrder(orderId, statuses) {
  let currentStatus = 'Pending';
  for (const status of statuses) {
    const response = await commit(
      admin.idToken,
      statusTransitionWrites(orderId, status, admin.localId, currentStatus),
    );
    assert.equal(
      response.ok,
      true,
      `${status} transition failed (${response.status}): ${await response.text()}`,
    );
    const orderResponse = await getDocument(
      admin.idToken,
      `orders/${orderId}`,
    );
    assert.equal(orderResponse.status, 200);
    assert.equal(
      stringField(await responseJson(orderResponse), 'orderStatus'),
      status,
    );
    currentStatus = status;
  }
}

async function queryOrders(token, customerId) {
  return fetch(`${documentsUrl}:runQuery`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'orders' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'customerId' },
            op: 'EQUAL',
            value: stringValue(customerId),
          },
        },
        orderBy: [
          {
            field: { fieldPath: 'createdAt' },
            direction: 'DESCENDING',
          },
        ],
      },
    }),
  });
}

before(async () => {
  assertEmulatorEnvironment();
  const fixtures = await seedEmulatorData();
  const adminFixture = fixtures.users.find((user) => user.key === 'admin');
  const customerOneFixture = fixtures.users.find(
    (user) => user.key === 'customerOne',
  );
  const customerTwoFixture = fixtures.users.find(
    (user) => user.key === 'customerTwo',
  );
  product = fixtures.products[0];
  admin = await signIn(adminFixture.email);
  customerOne = await signIn(customerOneFixture.email);
  customerTwo = await signIn(customerTwoFixture.email);
  pickupOrderId = `AQ-EMULATOR-${Date.now()}-PICKUP`;
  deliveryOrderId = `AQ-EMULATOR-${Date.now()}-DELIVERY`;
});

test('registers a customer and signs in through the Auth emulator', async () => {
  const email = `registered-${Date.now()}@aquaqueue.test`;
  const signup = await authRequest('signup', email, emulatorOnlyPassword);
  const signupBody = await signup.text();
  assert.equal(signup.ok, true, signupBody);
  const created = JSON.parse(signupBody);
  const profileWrite = await commit(created.idToken, [
    documentWrite(
      `users/${created.localId}`,
      {
        fullName: stringValue('New Emulator Customer'),
        email: stringValue(email),
        phoneNumber: stringValue('09171111111'),
        address: stringValue('New Emulator Address'),
        role: stringValue('customer'),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
  ]);
  assert.equal(profileWrite.ok, true, await profileWrite.text());

  const login = await signIn(email);
  const ownProfile = await getDocument(
    login.idToken,
    `users/${created.localId}`,
  );
  assert.equal(ownProfile.status, 200);
  const profile = await responseJson(ownProfile);
  assert.equal(stringField(profile, 'role'), 'customer');
  assert.equal(stringField(profile, 'email'), email);
});

test('Auth emulator rejects duplicate registration and invalid credentials', async () => {
  const duplicate = await authRequest(
    'signup',
    customerOne.email,
    emulatorOnlyPassword,
  );
  assert.equal(duplicate.ok, false);
  assert.equal((await responseJson(duplicate)).error.message, 'EMAIL_EXISTS');

  const invalidLogin = await authRequest(
    'signin',
    customerOne.email,
    'WrongPassword123!',
  );
  assert.equal(invalidLogin.ok, false);
});

test('Auth emulator accepts a password reset email request', async () => {
  const response = await passwordResetRequest(customerOne.email);
  assert.equal(response.ok, true, await response.text());
});

test('seeded users can log in and customers have distinct identities', () => {
  assert.notEqual(customerOne.localId, customerTwo.localId);
  assert.notEqual(admin.localId, customerOne.localId);
});

test('customers can create orders with rule-validated product and total snapshots', async () => {
  const orderId = `AQ-ORDER-CREATE-${Date.now()}`;
  const response = await commit(
    customerOne.idToken,
    orderWrites(customerOne.localId, orderId, 'pickup'),
  );
  assert.equal(response.ok, true, await response.text());

  const savedOrder = await getDocument(
    customerOne.idToken,
    `orders/${orderId}`,
  );
  assert.equal(savedOrder.status, 200);
  const savedFields = (await responseJson(savedOrder)).fields;
  assert.equal(stringField({ fields: savedFields }, 'customerId'), customerOne.localId);
  assert.equal(stringField({ fields: savedFields }, 'orderStatus'), 'Pending');
  assert.equal(stringField({ fields: savedFields }, 'paymentStatus'), 'Unpaid');
  assert.equal(savedFields.subtotal.integerValue, '100');
  assert.equal(savedFields.totalAmount.integerValue, '100');
  const qrReference = stringField({ fields: savedFields }, 'qrReference');
  assert.equal(qrReference.length, 43);
  const ownerReference = await getDocument(
    customerOne.idToken,
    `orderQrReferences/${qrReference}`,
  );
  assert.equal(ownerReference.status, 403);
  const adminReference = await getDocument(
    admin.idToken,
    `orderQrReferences/${qrReference}`,
  );
  assert.equal(adminReference.status, 200);
  const adminOrderBeforeScan = await getDocument(
    admin.idToken,
    `orders/${orderId}`,
  );
  const beforeFields = (await responseJson(adminOrderBeforeScan)).fields;
  assert.equal(stringField({ fields: beforeFields }, 'orderStatus'), 'Pending');
  assert.equal(stringField({ fields: beforeFields }, 'paymentStatus'), 'Unpaid');
  const adminOrderAfterScan = await getDocument(
    admin.idToken,
    `orders/${orderId}`,
  );
  const afterFields = (await responseJson(adminOrderAfterScan)).fields;
  assert.equal(stringField({ fields: afterFields }, 'orderStatus'), 'Pending');
  assert.equal(stringField({ fields: afterFields }, 'paymentStatus'), 'Unpaid');

  const otherCustomerRead = await getDocument(
    customerTwo.idToken,
    `orders/${orderId}`,
  );
  assert.equal(otherCustomerRead.status, 403);

  const ownList = await queryOrders(customerOne.idToken, customerOne.localId);
  assert.equal(ownList.ok, true);
  const ownDocuments = await ownList.json();
  assert.equal(
    ownDocuments.some((entry) => entry.document?.name.endsWith(`/orders/${orderId}`)),
    true,
  );
  const otherList = await queryOrders(
    customerTwo.idToken,
    customerOne.localId,
  );
  assert.equal(otherList.status, 403);
});

test('customers cannot write totals that differ from current product snapshots', async () => {
  const writes = orderWrites(
    customerOne.localId,
    `AQ-ORDER-TAMPER-${Date.now()}`,
    'pickup',
  );
  writes[0].update.fields.items.arrayValue.values[0].mapValue.fields.unitPrice =
    { integerValue: '51' };
  writes[0].update.fields.items.arrayValue.values[0].mapValue.fields.lineTotal =
    { integerValue: '102' };
  writes[0].update.fields.subtotal = { integerValue: '102' };
  writes[0].update.fields.totalAmount = { integerValue: '102' };
  const response = await commit(customerOne.idToken, writes);
  assert.equal(response.status, 403);
});

test('customer reads only their own emulator-seeded orders', async () => {
  await seedOrder(
    customerOne.localId,
    pickupOrderId,
    'pickup',
  );
  const ownerRead = await getDocument(
    customerOne.idToken,
    `orders/${pickupOrderId}`,
  );
  assert.equal(ownerRead.status, 200);
  const otherRead = await getDocument(
    customerTwo.idToken,
    `orders/${pickupOrderId}`,
  );
  assert.equal(otherRead.status, 403);
});

test('admins can read emulator-seeded customer delivery orders', async () => {
  await seedOrder(
    customerOne.localId,
    deliveryOrderId,
    'delivery',
  );
  const adminRead = await getDocument(
    admin.idToken,
    `orders/${deliveryOrderId}`,
  );
  assert.equal(adminRead.status, 200);
});

test('customers can read Firestore products', async () => {
  const response = await getDocument(
    customerOne.idToken,
    `products/${product.id}`,
  );
  assert.equal(response.status, 200);
  const productDocument = await responseJson(response);
  assert.equal(stringField(productDocument, 'name'), product.name);
  assert.equal(productDocument.fields.price.integerValue, '50');
});

test('admins can perform the pickup lifecycle with atomic history and audit', async () => {
  await walkOrder(pickupOrderId, ['Confirmed', 'Preparing', 'Delivered']);
  const history = await getDocument(
    admin.idToken,
    `orders/${pickupOrderId}/statusHistory/delivered`,
  );
  assert.equal(history.status, 200);
  const action = await getDocument(
    admin.idToken,
    `adminActions/status-${pickupOrderId}-delivered`,
  );
  assert.equal(action.status, 200);
  const payment = await commit(
    admin.idToken,
    paymentConfirmationWrites(pickupOrderId),
  );
  assert.equal(payment.ok, true, await payment.text());
  const paidOrder = await getDocument(
    admin.idToken,
    `orders/${pickupOrderId}`,
  );
  const paidFields = (await responseJson(paidOrder)).fields;
  assert.equal(stringField({ fields: paidFields }, 'orderStatus'), 'Delivered');
  assert.equal(stringField({ fields: paidFields }, 'paymentStatus'), 'Paid');
});

test('admins can perform the delivery lifecycle with atomic history and audit', async () => {
  await walkOrder(deliveryOrderId, [
    'Confirmed',
    'Preparing',
    'Out for Delivery',
    'Delivered',
  ]);
  const history = await getDocument(
    admin.idToken,
    `orders/${deliveryOrderId}/statusHistory/out_for_delivery`,
  );
  assert.equal(history.status, 200);
});

test('concurrent status actions commit one transition and one history entry', async () => {
  const orderId = `AQ-EMULATOR-CONCURRENT-${Date.now()}`;
  await seedOrder(customerOne.localId, orderId, 'pickup');
  const writes = statusTransitionWrites(
    orderId,
    'Confirmed',
    admin.localId,
    'Pending',
  );
  const responses = await Promise.all([
    commit(admin.idToken, writes),
    commit(admin.idToken, writes),
  ]);
  assert.equal(responses.filter((response) => response.ok).length, 1);
  const order = await getDocument(admin.idToken, `orders/${orderId}`);
  const history = await getDocument(
    admin.idToken,
    `orders/${orderId}/statusHistory/confirmed`,
  );
  const action = await getDocument(
    admin.idToken,
    `adminActions/status-${orderId}-confirmed`,
  );
  assert.equal(stringField(await responseJson(order), 'orderStatus'), 'Confirmed');
  assert.equal(history.status, 200);
  assert.equal(action.status, 200);
});

test('payment confirmation remains independent and duplicate-safe', async () => {
  const orderId = `AQ-EMULATOR-PAYMENT-${Date.now()}`;
  await seedOrder(customerOne.localId, orderId, 'pickup');
  const responses = await Promise.all([
    commit(admin.idToken, paymentConfirmationWrites(orderId)),
    commit(admin.idToken, paymentConfirmationWrites(orderId)),
  ]);
  assert.equal(responses.filter((response) => response.ok).length, 1);
  const order = await getDocument(admin.idToken, `orders/${orderId}`);
  const fields = (await responseJson(order)).fields;
  assert.equal(stringField({ fields }, 'orderStatus'), 'Pending');
  assert.equal(stringField({ fields }, 'paymentStatus'), 'Paid');
  const action = await getDocument(
    admin.idToken,
    `adminActions/payment-${orderId}`,
  );
  assert.equal(action.status, 200);
});

test('customers cannot change order status or write catalog products', async () => {
  const statusResponse = await commit(customerOne.idToken, [
    documentWrite(
      `orders/${deliveryOrderId}`,
      { orderStatus: stringValue('Cancelled') },
      { mask: ['orderStatus'] },
    ),
  ]);
  assert.equal(statusResponse.status, 403);

  const productResponse = await commit(customerOne.idToken, [
    documentWrite(
      `products/customer-forbidden-${Date.now()}`,
      {
        name: stringValue('Customer Attempt'),
        description: stringValue('Not allowed'),
        price: integerValue(5),
        category: stringValue('purified'),
        available: booleanValue(true),
      },
      {
        transforms: [
          timestampTransform('createdAt'),
          timestampTransform('updatedAt'),
        ],
      },
    ),
  ]);
  assert.equal(productResponse.status, 403);
});

test('admin can write a product and read customer profiles', async () => {
  const productId = `emulator-admin-product-${Date.now()}`;
  const createActionId = `product-create-${productId}`;
  const createProduct = await commit(admin.idToken, [
    documentWrite(
      `products/${productId}`,
      {
        name: stringValue('Admin Emulator Product'),
        description: stringValue('Created by the emulator admin test.'),
        price: integerValue(42),
        category: stringValue('purified'),
        available: booleanValue(true),
        lastAdminActionId: stringValue(createActionId),
      },
      {
        transforms: [
          timestampTransform('createdAt'),
          timestampTransform('updatedAt'),
        ],
      },
    ),
    documentWrite(
      `adminActions/${createActionId}`,
      {
        adminId: stringValue(admin.localId),
        action: stringValue('product_created'),
        targetId: stringValue(productId),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
  ]);
  assert.equal(createProduct.ok, true, await createProduct.text());

  const updateActionId = `product-edit-${productId}`;
  const updateProduct = await commit(admin.idToken, [
    documentWrite(
      `products/${productId}`,
      {
        price: integerValue(47),
        lastAdminActionId: stringValue(updateActionId),
      },
      {
        mask: ['price', 'lastAdminActionId'],
        transforms: [timestampTransform('updatedAt')],
      },
    ),
    documentWrite(
      `adminActions/${updateActionId}`,
      {
        adminId: stringValue(admin.localId),
        action: stringValue('product_edited'),
        targetId: stringValue(productId),
      },
      { transforms: [timestampTransform('createdAt')] },
    ),
  ]);
  assert.equal(updateProduct.ok, true, await updateProduct.text());

  const updatedProduct = await getDocument(
    admin.idToken,
    `products/${productId}`,
  );
  assert.equal(updatedProduct.status, 200);
  const updatedProductFields = (await responseJson(updatedProduct)).fields;
  assert.equal(updatedProductFields.price.integerValue, '47');
  assert.equal(
    stringField({ fields: updatedProductFields }, 'lastAdminActionId'),
    updateActionId,
  );
  for (const [actionId, action] of [
    [createActionId, 'product_created'],
    [updateActionId, 'product_edited'],
  ]) {
    const auditResponse = await getDocument(
      admin.idToken,
      `adminActions/${actionId}`,
    );
    assert.equal(auditResponse.status, 200);
    const auditFields = (await responseJson(auditResponse)).fields;
    assert.equal(stringField({ fields: auditFields }, 'action'), action);
    assert.equal(stringField({ fields: auditFields }, 'targetId'), productId);
    assert.equal(stringField({ fields: auditFields }, 'adminId'), admin.localId);
  }

  const profile = await getDocument(
    admin.idToken,
    `users/${customerTwo.localId}`,
  );
  assert.equal(profile.status, 200);
});

test('customers cannot change their own role or read another profile', async () => {
  const roleChange = await commit(customerOne.idToken, [
    documentWrite(
      `users/${customerOne.localId}`,
      { role: stringValue('admin') },
      { mask: ['role'] },
    ),
  ]);
  assert.equal(roleChange.status, 403);

  const otherProfile = await getDocument(
    customerOne.idToken,
    `users/${customerTwo.localId}`,
  );
  assert.equal(otherProfile.status, 403);
});

test('only the debug Android manifest permits local emulator cleartext', async () => {
  const [debugManifest, mainManifest] = await Promise.all([
    readFile('android/app/src/debug/AndroidManifest.xml', 'utf8'),
    readFile('android/app/src/main/AndroidManifest.xml', 'utf8'),
  ]);
  assert.match(debugManifest, /android:usesCleartextTraffic="true"/);
  assert.match(debugManifest, /com\.google\.firebase\.provider\.FirebaseInitProvider/);
  assert.match(debugManifest, /tools:node="remove"/);
  assert.doesNotMatch(mainManifest, /android:usesCleartextTraffic="true"/);
});
