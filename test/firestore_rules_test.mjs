import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { before, test } from 'node:test';

const projectId = process.env.FIREBASE_PROJECT_ID ?? 'demo-aquaqueue';
const authUrl =
  process.env.FIREBASE_AUTH_EMULATOR_URL ??
  'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const documentsUrl =
  process.env.FIRESTORE_EMULATOR_URL ??
  `http://127.0.0.1:8080/v1/projects/${projectId}/databases/(default)/documents`;
const resourcePrefix =
  `projects/${projectId}/databases/(default)/documents`;
const runId = `${Date.now()}`;
let productAuditSequence = 0;

let customer;
let otherCustomer;
let admin;
let productId;
let secondProductId;
let thirdProductId;
let unavailableProductId;
let otherOrderId;
let ownedOrderId;
let deliverySlotSequence = 0;
let deliverySlotAuditSequence = 0;

const stringValue = (value) => ({ stringValue: value });
const integerValue = (value) => ({ integerValue: String(value) });
const doubleValue = (value) => ({ doubleValue: value });
const booleanValue = (value) => ({ booleanValue: value });
const geoPointValue = (latitude, longitude) => ({
  geoPointValue: { latitude, longitude },
});
const timestampValue = (value = new Date().toISOString()) => ({
  timestampValue: value,
});
const nullValue = () => ({ nullValue: null });
const mapValue = (fields) => ({ mapValue: { fields } });
const arrayValue = (values) => ({ arrayValue: { values } });

function orderItem(overrides = {}) {
  return mapValue({
    productId: stringValue(productId),
    productName: stringValue('Rules Test Water'),
    unitPrice: integerValue(50),
    quantity: integerValue(2),
    lineTotal: integerValue(100),
    ...overrides,
  });
}

async function assertOk(response) {
  if (!response.ok) {
    throw new Error(`${response.status}: ${await response.text()}`);
  }
}

async function createAuthUser(name) {
  const response = await fetch(
    `${authUrl}/accounts:signUp?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: `${name}-${runId}@example.com`,
        password: 'LocalTest123!',
        returnSecureToken: true,
      }),
    },
  );
  await assertOk(response);
  const result = await response.json();
  return { uid: result.localId, email: result.email, token: result.idToken };
}

async function commit(token, writes) {
  return fetch(`${documentsUrl}:commit`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ writes }),
  });
}

function documentWrite(path, fields, { mask, transforms } = {}) {
  const write = {
    update: { name: `${resourcePrefix}/${path}`, fields },
  };
  if (mask) write.updateMask = { fieldPaths: mask };
  if (transforms) write.updateTransforms = transforms;
  return write;
}

function orderWrite(orderId, customerId, overrides = {}) {
  const fields = {
    orderNumber: stringValue(orderId),
    customerId: stringValue(customerId),
    items: arrayValue([orderItem()]),
    deliveryType: stringValue('pickup'),
    recipientName: nullValue(),
    contactNumber: nullValue(),
    deliveryAddress: nullValue(),
    preferredDate: nullValue(),
    preferredTime: nullValue(),
    subtotal: integerValue(100),
    deliveryFee: integerValue(0),
    totalAmount: integerValue(100),
    paymentMethod: stringValue('Cash on Pickup'),
    paymentStatus: stringValue('Unpaid'),
    paidAmount: integerValue(0),
    orderStatus: stringValue('Pending'),
    ...overrides,
  };
  return documentWrite(`orders/${orderId}`, fields, {
    transforms: [
      { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
    ],
  });
}

function qrTokenFor(orderId) {
  return createHash('sha256').update(orderId).digest('base64url');
}

function qrReferenceWrite(reference, orderId, customerId) {
  return documentWrite(
    `orderQrReferences/${reference}`,
    {
      orderId: stringValue(orderId),
      customerId: stringValue(customerId),
    },
    { transforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }] },
  );
}

function productWrite(productId, overrides = {}, { mask, transforms } = {}) {
  const fields = {
    name: stringValue('Rules Test Water'),
    description: stringValue('Rules test product'),
    price: integerValue(50),
    category: stringValue('purified'),
    available: booleanValue(true),
    imageUrl: nullValue(),
    ...overrides,
  };
  return documentWrite(`products/${productId}`, fields, { mask, transforms });
}

function nextProductAuditId(productId) {
  productAuditSequence += 1;
  return `product-${productId}-${productAuditSequence}`;
}

function auditedProductCreateWrites(productId, overrides = {}) {
  const actionId = nextProductAuditId(productId);
  return [
    productWrite(productId, {
      ...overrides,
      lastAdminActionId: stringValue(actionId),
    }, {
      transforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
        { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
    adminActionWrite(actionId, 'product_created', productId),
  ];
}

function auditedProductUpdateWrites(
  productId,
  overrides = {},
  mask = Object.keys(overrides),
) {
  const actionId = nextProductAuditId(productId);
  const fields = {
    ...overrides,
    lastAdminActionId: stringValue(actionId),
  };
  return [
    productWrite(productId, fields, {
      mask: [...new Set([...mask, 'lastAdminActionId'])],
      transforms: [
        { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
    adminActionWrite(actionId, 'product_edited', productId),
  ];
}

function statusKey(status) {
  return {
    Pending: 'pending',
    Confirmed: 'confirmed',
    Preparing: 'preparing',
    'Out for Delivery': 'out_for_delivery',
    Delivered: 'delivered',
    Cancelled: 'cancelled',
  }[status];
}

function adminActionWrite(actionId, action, targetId, status, extraFields = {}) {
  const fields = {
    adminId: stringValue(admin.uid),
    action: stringValue(action),
    targetId: stringValue(targetId),
    ...extraFields,
  };
  if (status) fields.status = stringValue(status);
  return documentWrite(
    `adminActions/${actionId}`,
    fields,
    {
      transforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      ],
    },
  );
}

function deliverySlotCreateWrites(date, time, capacity) {
  deliverySlotAuditSequence += 1;
  const slotId = `${date}-${time}`;
  const actionId = `delivery-slot-create-${deliverySlotAuditSequence}-${runId}`;
  const startsAt = timestampValue(
    new Date(`${date}T${time}:00.000Z`).toISOString(),
  );
  return [
    documentWrite(
      `deliverySlots/${slotId}`,
      {
        date: stringValue(date),
        time: stringValue(time),
        startsAt,
        capacity: integerValue(capacity),
        bookedCount: integerValue(0),
        isOpen: booleanValue(true),
        lastAdminActionId: stringValue(actionId),
        lastReservationId: nullValue(),
      },
      {
        transforms: [
          { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
    adminActionWrite(
      actionId,
      'delivery_slot_created',
      slotId,
      undefined,
      {
        date: stringValue(date),
        time: stringValue(time),
        startsAt,
        capacity: integerValue(capacity),
        isOpen: booleanValue(true),
      },
    ),
  ];
}

function deliverySlotUpdateWrites(
  slotId,
  previousCapacity,
  capacity,
  previousIsOpen,
  isOpen,
) {
  deliverySlotAuditSequence += 1;
  const actionId = `delivery-slot-update-${deliverySlotAuditSequence}-${runId}`;
  return [
    documentWrite(
      `deliverySlots/${slotId}`,
      {
        capacity: integerValue(capacity),
        isOpen: booleanValue(isOpen),
        lastAdminActionId: stringValue(actionId),
      },
      {
        mask: ['capacity', 'isOpen', 'lastAdminActionId'],
        transforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
      },
    ),
    adminActionWrite(
      actionId,
      'delivery_slot_updated',
      slotId,
      undefined,
      {
        previousCapacity: integerValue(previousCapacity),
        capacity: integerValue(capacity),
        previousIsOpen: booleanValue(previousIsOpen),
        isOpen: booleanValue(isOpen),
      },
    ),
  ];
}

function deliveryOrderWrites(
  orderId,
  customerId,
  date,
  time,
  overrides = {},
  currentBookedCount = 0,
) {
  const slotId = `${date}-${time}`;
  const reference = overrides.qrReference ?? stringValue(qrTokenFor(orderId));
  const referenceValue = reference.stringValue ?? String(reference.integerValue);
  return [
    orderWrite(orderId, customerId, {
      ...overrides,
      deliveryType: stringValue('delivery'),
      recipientName:
        overrides.recipientName ?? stringValue('Rules Test Recipient'),
      contactNumber:
        overrides.contactNumber ?? stringValue('09171234567'),
      deliveryAddress:
        overrides.deliveryAddress ?? stringValue('12 Emulator Street'),
      preferredDate: overrides.preferredDate ?? stringValue(date),
      preferredTime: overrides.preferredTime ?? stringValue(time),
      deliveryFee: overrides.deliveryFee ?? integerValue(30),
      totalAmount: overrides.totalAmount ?? integerValue(130),
      paymentMethod:
        overrides.paymentMethod ?? stringValue('Cash on Delivery'),
      deliverySlotId: stringValue(slotId),
      qrReference: reference,
    }),
    qrReferenceWrite(referenceValue, orderId, customerId),
    ...deliveryReservationWrites(
      orderId,
      customerId,
      slotId,
      currentBookedCount,
    ),
  ];
}

function statusTransitionWrites(
  orderId,
  status,
  changedBy = admin.uid,
  previousStatus = ({
    Confirmed: 'Pending',
    Preparing: 'Confirmed',
    'Out for Delivery': 'Preparing',
    Delivered: 'Preparing',
    Cancelled: 'Pending',
  })[status],
  verifiedQrReference = status === 'Delivered' ? qrTokenFor(orderId) : null,
) {
  const key = statusKey(status);
  const transforms = [
    { fieldPath: 'statusUpdatedAt', setToServerValue: 'REQUEST_TIME' },
  ];
  if (status === 'Confirmed') {
    transforms.push({
      fieldPath: 'confirmedAt',
      setToServerValue: 'REQUEST_TIME',
    });
  }
  return [
    documentWrite(
      `orders/${orderId}`,
      { orderStatus: stringValue(status) },
      { mask: ['orderStatus'], transforms },
    ),
    documentWrite(
      `orders/${orderId}/statusHistory/${key}`,
      {
        status: stringValue(status),
        previousStatus: stringValue(previousStatus),
        actionDescription: stringValue(
          `Order status changed from ${previousStatus} to ${status}`,
        ),
        changedBy: stringValue(changedBy),
      },
      {
        transforms: [
          { fieldPath: 'changedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
    adminActionWrite(
      `status-${orderId}-${key}`,
      'order_status_changed',
      orderId,
      status,
      {
        previousStatus: stringValue(previousStatus),
        ...(verifiedQrReference
          ? { verifiedQrReference: stringValue(verifiedQrReference) }
          : {}),
      },
    ),
  ];
}

function deliveryReservationStatusWrites(orderId, slotId, event) {
  const writes = [];
  if (event === 'consumed' || event === 'released') {
    const status = event === 'consumed' ? 'Consumed' : 'Released';
    const timestampField =
      event === 'consumed' ? 'consumedAt' : 'releasedAt';
    writes.push(
      documentWrite(
        `deliverySlotReservations/${orderId}`,
        { status: stringValue(status) },
        {
          mask: ['status'],
          transforms: [
            { fieldPath: timestampField, setToServerValue: 'REQUEST_TIME' },
          ],
        },
      ),
    );
  }
  if (event === 'released') {
    writes.push(
      documentWrite(
        `deliverySlots/${slotId}`,
        { bookedCount: integerValue(0) },
        { mask: ['bookedCount'] },
      ),
    );
  }
  writes.push(
    documentWrite(
      `deliverySlotReservations/${orderId}/history/${event}`,
      {
        event: stringValue(event),
        orderId: stringValue(orderId),
        slotId: stringValue(slotId),
        actorId: stringValue(admin.uid),
      },
      { transforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }] },
    ),
  );
  return writes;
}

async function seedOrder(
  orderId,
  status,
  deliveryType,
  paymentMethodOverride = null,
) {
  const isDelivery = deliveryType === 'delivery';
  const qrReference = qrTokenFor(orderId);
  const response = await commit('owner', [
    orderWrite(orderId, customer.uid, {
      orderStatus: stringValue(status),
      deliveryType: stringValue(deliveryType),
      deliveryAddress: isDelivery
        ? stringValue('12 Emulator Street')
        : nullValue(),
      preferredDate: isDelivery ? stringValue('2030-01-01') : nullValue(),
      preferredTime: isDelivery ? stringValue('10:00 AM') : nullValue(),
      deliveryFee: integerValue(isDelivery ? 30 : 0),
      totalAmount: integerValue(isDelivery ? 130 : 100),
      paymentMethod: stringValue(
        paymentMethodOverride ??
          (isDelivery ? 'Cash on Delivery' : 'Cash on Pickup'),
      ),
      qrReference: stringValue(qrReference),
    }),
    qrReferenceWrite(qrReference, orderId, customer.uid),
  ]);
  await assertOk(response);
}

function paymentConfirmationWrites(orderId, amount = 100) {
  return [
    documentWrite(
      `orders/${orderId}`,
      {
        paymentStatus: stringValue('Paid'),
        paidAmount: integerValue(amount),
      },
      {
        mask: ['paymentStatus', 'paidAmount'],
        transforms: [{ fieldPath: 'paidAt', setToServerValue: 'REQUEST_TIME' }],
      },
    ),
    adminActionWrite(
      `payment-${orderId}`,
      'payment_confirmed',
      orderId,
      undefined,
      {
        previousPaymentStatus: stringValue('Unpaid'),
        paymentStatus: stringValue('Paid'),
        amount: integerValue(amount),
      },
    ),
  ];
}

function paymentClaimCreateWrite(
  orderId,
  claimId,
  customerId,
  amount,
  transferReference,
) {
  return documentWrite(
    `orders/${orderId}/paymentClaims/${claimId}`,
    {
      customerId: stringValue(customerId),
      amount: integerValue(amount),
      transferReference: stringValue(transferReference),
      status: stringValue('Pending'),
    },
    { transforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }] },
  );
}

function qrPaymentReviewWrites(
  orderId,
  claimId,
  amount,
  { approve, paidAmount = 0, reviewNote = 'Transfer could not be verified.' },
) {
  const nextPaidAmount = paidAmount + amount;
  const previousPaymentStatus =
    paidAmount === 0 ? 'Unpaid' : 'Partially Paid';
  const paymentStatus = approve
    ? nextPaidAmount === 100
      ? 'Paid'
      : 'Partially Paid'
    : previousPaymentStatus;
  const claimFields = {
    status: stringValue(approve ? 'Confirmed' : 'Rejected'),
    reviewedBy: stringValue(admin.uid),
  };
  const claimTransforms = [
    { fieldPath: 'reviewedAt', setToServerValue: 'REQUEST_TIME' },
  ];
  if (!approve) claimFields.reviewNote = stringValue(reviewNote);

  const writes = [
    documentWrite(
      `orders/${orderId}/paymentClaims/${claimId}`,
      claimFields,
      {
        mask: Object.keys(claimFields),
        transforms: claimTransforms,
      },
    ),
    documentWrite(
      `adminActions/qr-payment-${orderId}-${claimId}`,
      {
        adminId: stringValue(admin.uid),
        action: stringValue(
          approve ? 'qr_payment_confirmed' : 'qr_payment_rejected',
        ),
        targetId: stringValue(orderId),
        paymentClaimId: stringValue(claimId),
        paymentClaimStatus: stringValue(approve ? 'Confirmed' : 'Rejected'),
        previousPaymentStatus: stringValue(previousPaymentStatus),
        paymentStatus: stringValue(paymentStatus),
        amount: integerValue(amount),
        ...(!approve ? { reviewNote: stringValue(reviewNote) } : {}),
      },
      { transforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }] },
    ),
  ];
  if (approve) {
    const orderFields = {
      paidAmount: integerValue(nextPaidAmount),
      paymentStatus: stringValue(paymentStatus),
      lastPaymentClaimId: stringValue(claimId),
    };
    const transforms =
      paymentStatus === 'Paid'
        ? [{ fieldPath: 'paidAt', setToServerValue: 'REQUEST_TIME' }]
        : [];
    writes.push(
      documentWrite(`orders/${orderId}`, orderFields, {
        mask: Object.keys(orderFields),
        ...(transforms.length > 0 ? { transforms } : {}),
      }),
    );
  }
  return writes;
}

function refundWrites(orderId, status, amount = 100) {
  const isInitiated = status === 'Initiated';
  const key = isInitiated ? 'initiated' : 'returned';
  const action = isInitiated ? 'refund_initiated' : 'refund_returned';
  const fields = {
    refundStatus: stringValue(status),
    ...(isInitiated ? { refundAmount: integerValue(amount) } : {}),
  };
  return [
    documentWrite(
      `orders/${orderId}`,
      fields,
      { mask: Object.keys(fields) },
    ),
    documentWrite(
      `orders/${orderId}/refundHistory/${key}`,
      {
        status: stringValue(status),
        amount: integerValue(amount),
        adminId: stringValue(admin.uid),
      },
      {
        transforms: [
          { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
    adminActionWrite(
      `refund-${orderId}-${key}`,
      action,
      orderId,
      undefined,
      {
        refundStatus: stringValue(status),
        ...(isInitiated
          ? {}
          : { previousRefundStatus: stringValue('Initiated') }),
        amount: integerValue(amount),
      },
    ),
  ];
}

async function seedPaidCancelledOrder(orderId) {
  await seedOrder(orderId, 'Pending', 'pickup');
  await assertOk(
    await commit(admin.token, paymentConfirmationWrites(orderId)),
  );
  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(orderId, 'Cancelled', admin.uid, 'Pending'),
    ),
  );
}

async function commitUnauthenticated(writes) {
  return fetch(`${documentsUrl}:commit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ writes }),
  });
}

async function createOrder(token, orderId, customerId, overrides = {}) {
  const qrReference =
    overrides.qrReference ?? stringValue(qrTokenFor(orderId));
  const referenceValue = qrReference.stringValue ?? String(qrReference.integerValue);
  const isDelivery = overrides.deliveryType?.stringValue === 'delivery';
  const deliveryWrites = [];
  if (isDelivery) {
    deliverySlotSequence += 1;
    const date = overrides.preferredDate?.stringValue ?? '2030-01-01';
    const time = overrides.preferredTime?.stringValue ?? '10:00';
    const slotId = `${date}-${time}`;
    const start = new Date('2030-01-01T10:00:00.000Z');
    await assertOk(
      await commit('owner', [
        documentWrite(
          `deliverySlots/${slotId}`,
          {
            date: stringValue(date),
            time: stringValue(time),
            startsAt: timestampValue(start.toISOString()),
            capacity: integerValue(2),
            bookedCount: integerValue(0),
            isOpen: booleanValue(true),
            lastAdminActionId: stringValue(`fixture-action-${deliverySlotSequence}`),
            lastReservationId: nullValue(),
          },
          {
            transforms: [
              { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
              { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
            ],
          },
        ),
      ]),
    );
    return commit(
      token,
      deliveryOrderWrites(orderId, customerId, date, time, {
        ...overrides,
        qrReference,
      }),
    );
  }
  return commit(token, [
    orderWrite(orderId, customerId, { ...overrides, qrReference }),
    qrReferenceWrite(referenceValue, orderId, customerId),
    ...deliveryWrites,
  ]);
}

function deliveryReservationWrites(
  orderId,
  customerId,
  slotId,
  currentBookedCount = 0,
) {
  return [
    documentWrite(
      `deliverySlots/${slotId}`,
      {
        bookedCount: integerValue(currentBookedCount + 1),
        lastReservationId: stringValue(orderId),
      },
      { mask: ['bookedCount', 'lastReservationId'] },
    ),
    documentWrite(
      `deliverySlotReservations/${orderId}`,
      {
        orderId: stringValue(orderId),
        customerId: stringValue(customerId),
        slotId: stringValue(slotId),
        status: stringValue('Reserved'),
      },
      { transforms: [{ fieldPath: 'reservedAt', setToServerValue: 'REQUEST_TIME' }] },
    ),
    documentWrite(
      `deliverySlotReservations/${orderId}/history/reserved`,
      {
        event: stringValue('reserved'),
        orderId: stringValue(orderId),
        slotId: stringValue(slotId),
        actorId: stringValue(customerId),
      },
      { transforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }] },
    ),
  ];
}

async function getDocument(token, path) {
  return fetch(`${documentsUrl}/${path}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
}

before(async () => {
  customer = await createAuthUser('customer');
  otherCustomer = await createAuthUser('other-customer');
  admin = await createAuthUser('admin');
  productId = `rules-product-${runId}`;
  secondProductId = `rules-product-second-${runId}`;
  thirdProductId = `rules-product-third-${runId}`;
  unavailableProductId = `rules-product-unavailable-${runId}`;
  otherOrderId = `AQ-${runId}-OTHER`;
  ownedOrderId = `AQ-${runId}-OWNED`;

  for (const user of [customer, otherCustomer, admin]) {
    const response = await commit('owner', [
      documentWrite(`users/${user.uid}`, {
        fullName: stringValue('Rules Test User'),
        email: stringValue(user.email),
        phoneNumber: stringValue('09171234567'),
        address: stringValue('12 Emulator Street'),
        role: stringValue('customer'),
        createdAt: timestampValue(),
      }),
    ]);
    await assertOk(response);
  }

  await assertOk(
    await commit('owner', [
      documentWrite(
        `users/${admin.uid}`,
        { role: stringValue('admin') },
        { mask: ['role'] },
      ),
      documentWrite(`products/${productId}`, {
        name: stringValue('Rules Test Water'),
        description: stringValue('Rules test product'),
        price: integerValue(50),
        category: stringValue('purified'),
        available: booleanValue(true),
        imageUrl: nullValue(),
        createdAt: timestampValue(),
        updatedAt: timestampValue(),
      }),
      productWrite(secondProductId, {
        name: stringValue('Rules Test Mineral Water'),
        price: integerValue(60),
      }, {
        transforms: [
          { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      }),
      productWrite(thirdProductId, {
        name: stringValue('Rules Test Small Water'),
        price: integerValue(25),
      }, {
        transforms: [
          { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      }),
      productWrite(unavailableProductId, {
        name: stringValue('Unavailable Rules Test Water'),
        available: booleanValue(false),
      }, {
        transforms: [
          { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      }),
    ]),
  );

  await assertOk(
    await commit('owner', [
      orderWrite(otherOrderId, otherCustomer.uid),
      orderWrite(ownedOrderId, customer.uid),
    ]),
  );
});

test('admin can read all user profiles', async () => {
  const response = await getDocument(
    admin.token,
    `users/${otherCustomer.uid}`,
  );
  assert.equal(response.status, 200);
});

test('customer reads own profile', async () => {
  const response = await getDocument(customer.token, `users/${customer.uid}`);
  assert.equal(response.status, 200);
});

test('customer cannot read another profile', async () => {
  const response = await getDocument(
    customer.token,
    `users/${otherCustomer.uid}`,
  );
  assert.equal(response.status, 403);
});

test('customer cannot change own role', async () => {
  const response = await commit(customer.token, [
    documentWrite(
      `users/${customer.uid}`,
      { role: stringValue('admin') },
      { mask: ['role'] },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('administrator cannot grant or revoke roles through the client', async () => {
  const grant = await commit(admin.token, [
    documentWrite(
      `users/${customer.uid}`,
      { role: stringValue('admin') },
      { mask: ['role'] },
    ),
  ]);
  const revoke = await commit(admin.token, [
    documentWrite(
      `users/${otherCustomer.uid}`,
      { role: stringValue('customer') },
      { mask: ['role'] },
    ),
  ]);
  assert.equal(grant.status, 403);
  assert.equal(revoke.status, 403);
});

test('new customer can create only their own customer profile', async () => {
  const newUser = await createAuthUser('new-customer');
  const response = await commit(newUser.token, [
    documentWrite(`users/${newUser.uid}`, {
      fullName: stringValue('New Rules Customer'),
      email: stringValue(newUser.email),
      phoneNumber: stringValue('09171234567'),
      address: stringValue('12 Emulator Street'),
      role: stringValue('customer'),
    }, {
      transforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
  ]);
  await assertOk(response);
});

test('customer cannot change profile creation time', async () => {
  const response = await commit(customer.token, [
    documentWrite(
      `users/${customer.uid}`,
      { createdAt: timestampValue() },
      { mask: ['createdAt'] },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('customer can update only permitted profile fields', async () => {
  const allowed = await commit(customer.token, [
    documentWrite(
      `users/${customer.uid}`,
      {
        fullName: stringValue('Updated Rules Customer'),
        phoneNumber: stringValue('09179999999'),
        address: stringValue('Updated Emulator Street'),
      },
      { mask: ['fullName', 'phoneNumber', 'address'] },
    ),
  ]);
  await assertOk(allowed);

  const forbidden = await commit(customer.token, [
    documentWrite(
      `users/${customer.uid}`,
      { email: stringValue('changed@example.com') },
      { mask: ['email'] },
    ),
  ]);
  assert.equal(forbidden.status, 403);
});

test('customer profile creation cannot grant administrator role', async () => {
  const newUser = await createAuthUser('self-promoted-customer');
  const response = await commit(newUser.token, [
    documentWrite(`users/${newUser.uid}`, {
      fullName: stringValue('Self Promoted User'),
      email: stringValue(newUser.email),
      phoneNumber: stringValue('09171234567'),
      address: stringValue('12 Emulator Street'),
      role: stringValue('admin'),
    }, {
      transforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
  ]);
  assert.equal(response.status, 403);
});

test('customer cannot write a product', async () => {
  const response = await commit(customer.token, [
    productWrite(`customer-write-${runId}`),
  ]);
  assert.equal(response.status, 403);
});

test('admin can write a product', async () => {
  const productId = `admin-write-${runId}`;
  const response = await commit(admin.token, [
    ...auditedProductCreateWrites(
      productId,
      {
        name: stringValue('Administrator Product'),
        price: integerValue(55),
        imageUrl: stringValue('https://example.com/water.jpg'),
      },
    ),
  ]);
  await assertOk(response);
});

test('product creation requires a matching administrator audit action', async () => {
  const missingAuditId = `product-no-audit-${runId}`;
  const withoutAudit = await commit(admin.token, [
    productWrite(
      missingAuditId,
      { lastAdminActionId: stringValue(`missing-${runId}`) },
      {
        transforms: [
          { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
  ]);
  assert.equal(withoutAudit.status, 403);

  const mismatchedProductId = `product-mismatch-${runId}`;
  const actionId = nextProductAuditId(mismatchedProductId);
  const mismatchedAction = await commit(admin.token, [
    productWrite(mismatchedProductId, {
      lastAdminActionId: stringValue(actionId),
    }, {
      transforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
        { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
    adminActionWrite(actionId, 'product_created', 'different-product'),
  ]);
  assert.equal(mismatchedAction.status, 403);

  const wrongAdminProductId = `product-wrong-admin-${runId}`;
  const wrongAdminActionId = nextProductAuditId(wrongAdminProductId);
  const wrongAdmin = await commit(admin.token, [
    productWrite(wrongAdminProductId, {
      lastAdminActionId: stringValue(wrongAdminActionId),
    }, {
      transforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
        { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
    adminActionWrite(
      wrongAdminActionId,
      'product_created',
      wrongAdminProductId,
      undefined,
      { adminId: stringValue(customer.uid) },
    ),
  ]);
  assert.equal(wrongAdmin.status, 403);
});

test('admin can edit and disable a product without deleting it', async () => {
  const disableId = `disable-product-${runId}`;
  await assertOk(
    await commit('owner', [
      ...auditedProductCreateWrites(disableId),
    ]),
  );
  const response = await commit(admin.token, [
    ...auditedProductUpdateWrites(
      disableId,
      {
        name: stringValue('Updated Rules Test Water'),
        price: integerValue(65),
        available: booleanValue(false),
      },
      ['name', 'price', 'available'],
    ),
  ]);
  await assertOk(response);
  const updated = await getDocument(admin.token, `products/${disableId}`);
  const updatedProduct = await updated.json();
  assert.equal(updatedProduct.fields.name.stringValue, 'Updated Rules Test Water');
  assert.equal(updatedProduct.fields.price.integerValue, '65');
  assert.equal(updatedProduct.fields.available.booleanValue, false);
});

test('product edits require a fresh matching audit action', async () => {
  const productId = `product-edit-audit-${runId}`;
  await assertOk(
    await commit(admin.token, auditedProductCreateWrites(productId)),
  );
  const withoutAudit = await commit(admin.token, [
    productWrite(
      productId,
      { available: booleanValue(false) },
      {
        mask: ['available'],
        transforms: [
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
  ]);
  assert.equal(withoutAudit.status, 403);

  const actionId = nextProductAuditId(productId);
  const wrongTarget = await commit(admin.token, [
    productWrite(productId, {
      lastAdminActionId: stringValue(actionId),
      available: booleanValue(false),
    }, {
      mask: ['available', 'lastAdminActionId'],
      transforms: [
        { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
      ],
    }),
    adminActionWrite(actionId, 'product_edited', 'different-product'),
  ]);
  assert.equal(wrongTarget.status, 403);
});

test('admin product create rejects invalid fields', async () => {
  const response = await commit(admin.token, [
    ...auditedProductCreateWrites(
      `invalid-product-${runId}`,
      {
        price: integerValue(0),
        imageUrl: stringValue('not-a-url'),
      },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('admin product create rejects whitespace names and fractional prices', async () => {
  const whitespaceName = await commit(admin.token, [
    ...auditedProductCreateWrites(
      `invalid-name-${runId}`,
      { name: stringValue('   ') },
    ),
  ]);
  assert.equal(whitespaceName.status, 403);

  const fractionalPrice = await commit(admin.token, [
    ...auditedProductCreateWrites(
      `fractional-price-${runId}`,
      { price: doubleValue(50.5) },
    ),
  ]);
  assert.equal(fractionalPrice.status, 403);
});

test('customer cannot update product availability', async () => {
  const response = await commit(customer.token, [
    productWrite(
      productId,
      { available: booleanValue(false) },
      {
        mask: ['available'],
        transforms: [
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('product deletion is denied to admins', async () => {
  const response = await fetch(`${documentsUrl}/products/${productId}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${admin.token}` },
  });
  assert.equal(response.status, 403);
});

test('customer can read another signed-in user product', async () => {
  const response = await getDocument(
    customer.token,
    `products/${productId}`,
  );
  assert.equal(response.status, 200);
});

test('customer can list catalog products', async () => {
  const response = await fetch(`${documentsUrl}/products`, {
    headers: { Authorization: 'Bearer ' + customer.token },
  });
  assert.equal(response.status, 200);
  const result = await response.json();
  assert.ok(result.documents.some((document) => document.name.endsWith(productId)));
});

test('customer can create a valid pickup order with server-validated totals', async () => {
  const orderId = `AQ-${runId}-PICKUP`;
  const response = await createOrder(customer.token, orderId, customer.uid);
  await assertOk(response);
  const savedOrder = await getDocument(customer.token, `orders/${orderId}`);
  assert.equal(savedOrder.status, 200);
  const order = await savedOrder.json();
  assert.equal(order.fields.recipientName.nullValue, null);
  assert.equal(order.fields.contactNumber.nullValue, null);
});

test('order QR references are private, admin-resolvable, and immutable', async () => {
  const orderId = `AQ-${runId}-QR-ACCESS`;
  const reference = qrTokenFor(orderId);
  await assertOk(await createOrder(customer.token, orderId, customer.uid));

  const ownOrder = await getDocument(customer.token, `orders/${orderId}`);
  assert.equal(ownOrder.status, 200);
  const ownOrderData = await ownOrder.json();
  assert.equal(ownOrderData.fields.qrReference.stringValue, reference);

  const customerReferenceRead = await getDocument(
    customer.token,
    `orderQrReferences/${reference}`,
  );
  assert.equal(customerReferenceRead.status, 403);
  const otherCustomerOrder = await getDocument(
    otherCustomer.token,
    `orders/${orderId}`,
  );
  assert.equal(otherCustomerOrder.status, 403);

  const adminReference = await getDocument(
    admin.token,
    `orderQrReferences/${reference}`,
  );
  assert.equal(adminReference.status, 200);
  const referenceData = (await adminReference.json()).fields;
  assert.equal(referenceData.orderId.stringValue, orderId);
  assert.equal(referenceData.customerId.stringValue, customer.uid);
  const adminOrder = await getDocument(admin.token, `orders/${orderId}`);
  assert.equal(adminOrder.status, 200);
  const beforeScan = (await adminOrder.json()).fields;
  assert.equal(beforeScan.orderStatus.stringValue, 'Pending');
  assert.equal(beforeScan.paymentStatus.stringValue, 'Unpaid');

  const customerChange = await commit(customer.token, [
    documentWrite(
      `orders/${orderId}`,
      { qrReference: stringValue('A'.repeat(43)) },
      { mask: ['qrReference'] },
    ),
  ]);
  assert.equal(customerChange.status, 403);

  const customerCreatesReferenceForExistingOrder = await commit(
    customer.token,
    [qrReferenceWrite('B'.repeat(43), orderId, customer.uid)],
  );
  assert.equal(customerCreatesReferenceForExistingOrder.status, 403);

  const duplicateReferenceOrder = await createOrder(
    customer.token,
    `AQ-${runId}-QR-DUPLICATE`,
    customer.uid,
    { qrReference: stringValue(reference) },
  );
  assert.equal(duplicateReferenceOrder.status, 403);

  const referenceUpdate = await commit(admin.token, [
    documentWrite(
      `orderQrReferences/${reference}`,
      { orderId: stringValue(`AQ-${runId}-OTHER-ORDER`) },
      { mask: ['orderId'] },
    ),
  ]);
  assert.equal(referenceUpdate.status, 403);
  const referenceDelete = await fetch(
    `${documentsUrl}/orderQrReferences/${reference}`,
    {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${admin.token}` },
    },
  );
  assert.equal(referenceDelete.status, 403);

  const afterScan = await getDocument(admin.token, `orders/${orderId}`);
  const afterScanData = (await afterScan.json()).fields;
  assert.equal(afterScanData.orderStatus.stringValue, 'Pending');
  assert.equal(afterScanData.paymentStatus.stringValue, 'Unpaid');
});

test('customer order creation requires a valid reserved QR reference', async () => {
  const missingReference = await commit(customer.token, [
    orderWrite(`AQ-${runId}-QR-MISSING`, customer.uid),
  ]);
  assert.equal(missingReference.status, 403);

  const invalidReference = await createOrder(
    customer.token,
    `AQ-${runId}-QR-INVALID`,
    customer.uid,
    { qrReference: stringValue('short-reference') },
  );
  assert.equal(invalidReference.status, 403);
});

test('customer can create a valid delivery order with server-validated totals', async () => {
  const orderId = `AQ-${runId}-DELIVERY`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    deliveryType: stringValue('delivery'),
    contactNumber: stringValue('+639171234567'),
    deliveryAddress: stringValue('12 Emulator Street'),
    preferredDate: stringValue('2030-01-01'),
    preferredTime: stringValue('10:00 AM'),
    deliveryFee: integerValue(30),
    totalAmount: integerValue(130),
    paymentMethod: stringValue('Cash on Delivery'),
  });
  await assertOk(response);
  const savedOrder = await getDocument(customer.token, `orders/${orderId}`);
  assert.equal(savedOrder.status, 200);
  const order = await savedOrder.json();
  assert.equal(order.fields.recipientName.stringValue, 'Rules Test Recipient');
  assert.equal(order.fields.contactNumber.stringValue, '+639171234567');
});

test('only audited administrator writes can configure delivery slots', async () => {
  const date = '2030-02-01';
  const time = '09:30';
  const slotId = `${date}-${time}`;
  await assertOk(
    await commit(
      admin.token,
      deliverySlotCreateWrites(date, time, 4),
    ),
  );

  const customerRead = await getDocument(
    customer.token,
    `deliverySlots/${slotId}`,
  );
  assert.equal(customerRead.status, 200);

  const unauditedUpdate = await commit(admin.token, [
    documentWrite(
      `deliverySlots/${slotId}`,
      { isOpen: booleanValue(false) },
      {
        mask: ['isOpen'],
        transforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
      },
    ),
  ]);
  assert.equal(unauditedUpdate.status, 403);

  const customerUpdate = await commit(customer.token, [
    documentWrite(
      `deliverySlots/${slotId}`,
      { isOpen: booleanValue(false) },
      { mask: ['isOpen'] },
    ),
  ]);
  assert.equal(customerUpdate.status, 403);

  await assertOk(
    await commit(
      admin.token,
      deliverySlotUpdateWrites(slotId, 4, 5, true, false),
    ),
  );
  const updated = await getDocument(admin.token, `deliverySlots/${slotId}`);
  const updatedFields = (await updated.json()).fields;
  assert.equal(updatedFields.capacity.integerValue, '5');
  assert.equal(updatedFields.isOpen.booleanValue, false);

  const standaloneAction = await commit(admin.token, [
    adminActionWrite(
      `slot-standalone-${runId}`,
      'delivery_slot_created',
      slotId,
      undefined,
      {
        date: stringValue(date),
        time: stringValue(time),
        startsAt: timestampValue('2030-02-01T09:30:00.000Z'),
        capacity: integerValue(5),
        isOpen: booleanValue(true),
      },
    ),
  ]);
  assert.equal(standaloneAction.status, 403);
});

test('capacity prevents full-slot bookings and serializes competing writes', async () => {
  const date = '2030-02-02';
  const time = '10:00';
  const slotId = `${date}-${time}`;
  await assertOk(
    await commit(admin.token, deliverySlotCreateWrites(date, time, 1)),
  );
  const missingReservationOrderId = `AQ-${runId}-NO-CAPACITY-RESERVATION`;
  const missingReservation = await commit(
    customer.token,
    deliveryOrderWrites(
      missingReservationOrderId,
      customer.uid,
      date,
      time,
    ).slice(0, 2),
  );
  assert.equal(missingReservation.status, 403);

  const firstOrderId = `AQ-${runId}-CAPACITY-FIRST`;
  await assertOk(
    await commit(
      customer.token,
      deliveryOrderWrites(firstOrderId, customer.uid, date, time),
    ),
  );
  const secondOrderId = `AQ-${runId}-CAPACITY-SECOND`;
  const fullSlotAttempt = await commit(
    otherCustomer.token,
    deliveryOrderWrites(secondOrderId, otherCustomer.uid, date, time, {}, 1),
  );
  assert.equal(fullSlotAttempt.status, 403);
  const fullSlot = await getDocument(admin.token, `deliverySlots/${slotId}`);
  assert.equal((await fullSlot.json()).fields.bookedCount.integerValue, '1');

  const concurrentDate = '2030-02-03';
  const concurrentTime = '11:00';
  const concurrentSlotId = `${concurrentDate}-${concurrentTime}`;
  await assertOk(
    await commit(
      admin.token,
      deliverySlotCreateWrites(concurrentDate, concurrentTime, 1),
    ),
  );
  const concurrentWrites = [
    commit(
      customer.token,
      deliveryOrderWrites(
        `AQ-${runId}-CONCURRENT-ONE`,
        customer.uid,
        concurrentDate,
        concurrentTime,
      ),
    ),
    commit(
      otherCustomer.token,
      deliveryOrderWrites(
        `AQ-${runId}-CONCURRENT-TWO`,
        otherCustomer.uid,
        concurrentDate,
        concurrentTime,
      ),
    ),
  ];
  const results = await Promise.all(concurrentWrites);
  assert.equal(results.filter((response) => response.ok).length, 1);
  assert.equal(results.filter((response) => response.status === 403).length, 1);
  const concurrentSlot = await getDocument(
    admin.token,
    `deliverySlots/${concurrentSlotId}`,
  );
  assert.equal((await concurrentSlot.json()).fields.bookedCount.integerValue, '1');
});

test('pre-dispatch cancellation releases capacity and preserves reservation history', async () => {
  const date = '2030-02-04';
  const time = '12:00';
  const slotId = `${date}-${time}`;
  const orderId = `AQ-${runId}-RELEASE-CAPACITY`;
  await assertOk(
    await commit(admin.token, deliverySlotCreateWrites(date, time, 1)),
  );
  await assertOk(
    await commit(
      customer.token,
      deliveryOrderWrites(orderId, customer.uid, date, time),
    ),
  );
  await assertOk(
    await commit(admin.token, [
      ...statusTransitionWrites(orderId, 'Cancelled', admin.uid, 'Pending'),
      ...deliveryReservationStatusWrites(orderId, slotId, 'released'),
    ]),
  );

  const slot = await getDocument(admin.token, `deliverySlots/${slotId}`);
  assert.equal((await slot.json()).fields.bookedCount.integerValue, '0');
  const reservation = await getDocument(
    admin.token,
    `deliverySlotReservations/${orderId}`,
  );
  assert.equal((await reservation.json()).fields.status.stringValue, 'Released');
  const releaseHistory = await getDocument(
    admin.token,
    `deliverySlotReservations/${orderId}/history/released`,
  );
  assert.equal(
    (await releaseHistory.json()).fields.event.stringValue,
    'released',
  );

  const replacementOrderId = `AQ-${runId}-REBOOK-AFTER-RELEASE`;
  await assertOk(
    await commit(
      otherCustomer.token,
      deliveryOrderWrites(replacementOrderId, otherCustomer.uid, date, time),
    ),
  );
});

test('post-dispatch cancellation retains consumed slot capacity', async () => {
  const date = '2030-02-05';
  const time = '13:00';
  const slotId = `${date}-${time}`;
  const orderId = `AQ-${runId}-KEEP-CAPACITY`;
  await assertOk(
    await commit(admin.token, deliverySlotCreateWrites(date, time, 2)),
  );
  await assertOk(
    await commit(
      customer.token,
      deliveryOrderWrites(orderId, customer.uid, date, time),
    ),
  );

  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(orderId, 'Confirmed', admin.uid, 'Pending'),
    ),
  );
  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(orderId, 'Preparing', admin.uid, 'Confirmed'),
    ),
  );
  await assertOk(
    await commit(admin.token, [
      ...statusTransitionWrites(
        orderId,
        'Out for Delivery',
        admin.uid,
        'Preparing',
      ),
      ...deliveryReservationStatusWrites(orderId, slotId, 'consumed'),
    ]),
  );
  await assertOk(
    await commit(admin.token, [
      ...statusTransitionWrites(
        orderId,
        'Cancelled',
        admin.uid,
        'Out for Delivery',
      ),
      ...deliveryReservationStatusWrites(
        orderId,
        slotId,
        'cancelled_after_dispatch',
      ),
    ]),
  );

  const slot = await getDocument(admin.token, `deliverySlots/${slotId}`);
  assert.equal((await slot.json()).fields.bookedCount.integerValue, '1');
  const reservation = await getDocument(
    admin.token,
    `deliverySlotReservations/${orderId}`,
  );
  assert.equal(
    (await reservation.json()).fields.status.stringValue,
    'Consumed',
  );
  const cancelledHistory = await getDocument(
    admin.token,
    `deliverySlotReservations/${orderId}/history/cancelled_after_dispatch`,
  );
  assert.equal(
    (await cancelledHistory.json()).fields.event.stringValue,
    'cancelled_after_dispatch',
  );

  const reducedBelowBookings = await commit(
    admin.token,
    deliverySlotUpdateWrites(slotId, 2, 0, true, true),
  );
  assert.equal(reducedBelowBookings.status, 403);
});

test('only authenticated customers with a profile can create orders', async () => {
  const adminOrder = await createOrder(
    admin.token,
    `AQ-${runId}-ADMIN-CREATE`,
    admin.uid,
  );
  const unauthenticated = await commitUnauthenticated([
    orderWrite(`AQ-${runId}-UNAUTHENTICATED-CREATE`, customer.uid),
  ]);
  const unprofiledUser = await createAuthUser('unprofiled-order');
  const missingProfile = await createOrder(
    unprofiledUser.token,
    `AQ-${runId}-MISSING-PROFILE`,
    unprofiledUser.uid,
  );
  assert.equal(adminOrder.status, 403);
  assert.equal(unauthenticated.status, 403);
  assert.equal(missingProfile.status, 403);
});

test('delivery orders may include an in-range location pin', async () => {
  const orderId = `AQ-${runId}-DELIVERY-LOCATION`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    deliveryType: stringValue('delivery'),
    deliveryAddress: stringValue('12 Emulator Street'),
    preferredDate: stringValue('2030-01-01'),
    preferredTime: stringValue('10:00 AM'),
    deliveryFee: integerValue(30),
    totalAmount: integerValue(130),
    paymentMethod: stringValue('Cash on Delivery'),
    deliveryLocation: geoPointValue(6.9214, 122.079),
  });
  await assertOk(response);
});

test('customer order may contain three distinct current catalog products', async () => {
  const orderId = `AQ-${runId}-THREE-PRODUCTS`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    items: arrayValue([
      orderItem(),
      orderItem({
        productId: stringValue(secondProductId),
        productName: stringValue('Rules Test Mineral Water'),
        unitPrice: integerValue(60),
        lineTotal: integerValue(120),
      }),
      orderItem({
        productId: stringValue(thirdProductId),
        productName: stringValue('Rules Test Small Water'),
        unitPrice: integerValue(25),
        lineTotal: integerValue(50),
      }),
    ]),
    subtotal: integerValue(270),
    totalAmount: integerValue(270),
  });
  await assertOk(response);
});

test('customer order rejects duplicate product IDs and more than three items', async () => {
  const duplicated = await createOrder(
    customer.token,
    `AQ-${runId}-DUPLICATE-PRODUCT`,
    customer.uid,
    {
      items: arrayValue([orderItem(), orderItem()]),
      subtotal: integerValue(200),
      totalAmount: integerValue(200),
    },
  );
  assert.equal(duplicated.status, 403);

  const tooMany = await createOrder(
    customer.token,
    `AQ-${runId}-TOO-MANY-ITEMS`,
    customer.uid,
    {
      items: arrayValue([
        orderItem(),
        orderItem({
          productId: stringValue(secondProductId),
          productName: stringValue('Rules Test Mineral Water'),
          unitPrice: integerValue(60),
          lineTotal: integerValue(120),
        }),
        orderItem({
          productId: stringValue(thirdProductId),
          productName: stringValue('Rules Test Small Water'),
          unitPrice: integerValue(25),
          lineTotal: integerValue(50),
        }),
        orderItem(),
      ]),
      subtotal: integerValue(370),
      totalAmount: integerValue(370),
    },
  );
  assert.equal(tooMany.status, 403);
});

test('customer order rejects stale product price, name, and availability', async () => {
  const stalePrice = await createOrder(
    customer.token,
    `AQ-${runId}-STALE-PRICE`,
    customer.uid,
    {
      items: arrayValue([
        orderItem({
          unitPrice: integerValue(51),
          lineTotal: integerValue(102),
        }),
      ]),
      subtotal: integerValue(102),
      totalAmount: integerValue(102),
    },
  );
  const staleName = await createOrder(
    customer.token,
    `AQ-${runId}-STALE-NAME`,
    customer.uid,
    {
      items: arrayValue([
        orderItem({ productName: stringValue('Outdated Product Name') }),
      ]),
    },
  );
  const unavailable = await createOrder(
    customer.token,
    `AQ-${runId}-UNAVAILABLE`,
    customer.uid,
    {
      items: arrayValue([
        orderItem({
          productId: stringValue(unavailableProductId),
          productName: stringValue('Unavailable Rules Test Water'),
        }),
      ]),
    },
  );
  const deleted = await createOrder(
    customer.token,
    `AQ-${runId}-DELETED`,
    customer.uid,
    {
      items: arrayValue([
        orderItem({ productId: stringValue(`missing-product-${runId}`) }),
      ]),
    },
  );
  assert.equal(stalePrice.status, 403);
  assert.equal(staleName.status, 403);
  assert.equal(unavailable.status, 403);
  assert.equal(deleted.status, 403);
});

test('customer order rejects invalid quantities and item subtotals', async () => {
  const invalidQuantity = await createOrder(
    customer.token,
    `AQ-${runId}-INVALID-QUANTITY`,
    customer.uid,
    {
      items: arrayValue([
        orderItem({
          quantity: integerValue(0),
          lineTotal: integerValue(0),
        }),
      ]),
      subtotal: integerValue(0),
      totalAmount: integerValue(0),
    },
  );
  const invalidLineTotal = await createOrder(
    customer.token,
    `AQ-${runId}-INVALID-LINE-TOTAL`,
    customer.uid,
    {
      items: arrayValue([orderItem({ lineTotal: integerValue(99) })]),
      subtotal: integerValue(99),
      totalAmount: integerValue(99),
    },
  );
  assert.equal(invalidQuantity.status, 403);
  assert.equal(invalidLineTotal.status, 403);
});

test('pickup order with a delivery location is denied', async () => {
  const response = await createOrder(
    customer.token,
    `AQ-${runId}-PICKUP-LOCATION`,
    customer.uid,
    { deliveryLocation: geoPointValue(6.9214, 122.079) },
  );
  assert.equal(response.status, 403);
});

test('delivery order requires a non-empty typed address', async () => {
  const response = await createOrder(
    customer.token,
    `AQ-${runId}-EMPTY-ADDRESS`,
    customer.uid,
    {
      deliveryType: stringValue('delivery'),
      deliveryAddress: stringValue('  '),
      preferredDate: stringValue('2030-01-01'),
      preferredTime: stringValue('10:00 AM'),
      deliveryFee: integerValue(30),
      totalAmount: integerValue(130),
      paymentMethod: stringValue('Cash on Delivery'),
    },
  );
  assert.equal(response.status, 403);
});

test('delivery order requires a non-empty recipient name', async () => {
  const response = await createOrder(
    customer.token,
    `AQ-${runId}-EMPTY-RECIPIENT`,
    customer.uid,
    {
      deliveryType: stringValue('delivery'),
      recipientName: stringValue('  '),
      preferredDate: stringValue('2030-01-01'),
      preferredTime: stringValue('10:00 AM'),
      deliveryFee: integerValue(30),
      totalAmount: integerValue(130),
      paymentMethod: stringValue('Cash on Delivery'),
    },
  );
  assert.equal(response.status, 403);
});

test('delivery order requires a valid Philippine contact number', async () => {
  const response = await createOrder(
    customer.token,
    `AQ-${runId}-INVALID-CONTACT`,
    customer.uid,
    {
      deliveryType: stringValue('delivery'),
      contactNumber: stringValue('12345'),
      preferredDate: stringValue('2030-01-01'),
      preferredTime: stringValue('10:00 AM'),
      deliveryFee: integerValue(30),
      totalAmount: integerValue(130),
      paymentMethod: stringValue('Cash on Delivery'),
    },
  );
  assert.equal(response.status, 403);
});

test('delivery order with wrong deliveryLocation type is denied', async () => {
  const response = await createOrder(
    customer.token,
    `AQ-${runId}-LOCATION-TYPE`,
    customer.uid,
    {
      deliveryType: stringValue('delivery'),
      deliveryAddress: stringValue('12 Emulator Street'),
      preferredDate: stringValue('2030-01-01'),
      preferredTime: stringValue('10:00 AM'),
      deliveryFee: integerValue(30),
      totalAmount: integerValue(130),
      paymentMethod: stringValue('Cash on Delivery'),
      deliveryLocation: stringValue('6.9214,122.079'),
    },
  );
  assert.equal(response.status, 403);
});

test('delivery order with out-of-range coordinates is denied', async () => {
  const response = await createOrder(
    customer.token,
    `AQ-${runId}-LOCATION-RANGE`,
    customer.uid,
    {
      deliveryType: stringValue('delivery'),
      deliveryAddress: stringValue('12 Emulator Street'),
      preferredDate: stringValue('2030-01-01'),
      preferredTime: stringValue('10:00 AM'),
      deliveryFee: integerValue(30),
      totalAmount: integerValue(130),
      paymentMethod: stringValue('Cash on Delivery'),
      deliveryLocation: geoPointValue(91, 122.079),
    },
  );
  // Firestore rejects out-of-range GeoPoints before evaluating security rules.
  assert.equal(response.status, 400);
});

test('admin cannot change a delivery location after order creation', async () => {
  const orderId = `AQ-${runId}-LOCATION-IMMUTABLE`;
  await assertOk(
    await createOrder('owner', orderId, customer.uid, {
      deliveryType: stringValue('delivery'),
      deliveryAddress: stringValue('12 Emulator Street'),
      preferredDate: stringValue('2030-01-01'),
      preferredTime: stringValue('10:00 AM'),
      deliveryFee: integerValue(30),
      totalAmount: integerValue(130),
      paymentMethod: stringValue('Cash on Delivery'),
      deliveryLocation: geoPointValue(6.9214, 122.079),
    }),
  );
  const response = await commit(admin.token, [
    documentWrite(
      `orders/${orderId}`,
      { deliveryLocation: geoPointValue(7, 123) },
      { mask: ['deliveryLocation'] },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('pickup order with a delivery fee is denied', async () => {
  const orderId = `AQ-${runId}-PICKUP-FEE`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    deliveryFee: integerValue(30),
    totalAmount: integerValue(130),
  });
  assert.equal(response.status, 403);
});

test('order with a wrong total is denied', async () => {
  const orderId = `AQ-${runId}-WRONG-TOTAL`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    totalAmount: integerValue(101),
  });
  assert.equal(response.status, 403);
});

test('customer cannot create an order for another customerId', async () => {
  const orderId = `AQ-${runId}-FOREIGN-OWNER`;
  const response = await createOrder(
    customer.token,
    orderId,
    otherCustomer.uid,
  );
  assert.equal(response.status, 403);
});

test('order with a status other than Pending is denied', async () => {
  const orderId = `AQ-${runId}-STATUS`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    orderStatus: stringValue('Confirmed'),
  });
  assert.equal(response.status, 403);
});

test('order with payment status other than Unpaid is denied', async () => {
  const orderId = `AQ-${runId}-PAYMENT`;
  const response = await createOrder(customer.token, orderId, customer.uid, {
    paymentStatus: stringValue('Paid'),
  });
  assert.equal(response.status, 403);
});

test('customer cannot read another customer order', async () => {
  const response = await getDocument(
    customer.token,
    `orders/${otherOrderId}`,
  );
  assert.equal(response.status, 403);
});

test('admin can read all customer orders', async () => {
  const response = await getDocument(admin.token, `orders/${otherOrderId}`);
  assert.equal(response.status, 200);
});

const allowedTransitions = [
  ['Pending', 'Confirmed', 'pickup'],
  ['Pending', 'Cancelled', 'pickup'],
  ['Confirmed', 'Preparing', 'pickup'],
  ['Confirmed', 'Cancelled', 'delivery'],
  ['Preparing', 'Out for Delivery', 'delivery'],
  ['Preparing', 'Delivered', 'pickup'],
  ['Preparing', 'Cancelled', 'pickup'],
  ['Out for Delivery', 'Delivered', 'delivery'],
  ['Out for Delivery', 'Cancelled', 'delivery'],
];

for (const [fromStatus, toStatus, deliveryType] of allowedTransitions) {
  test(`admin may transition ${fromStatus} to ${toStatus} (${deliveryType})`, async () => {
    const orderId = `AQ-${runId}-ALLOW-${statusKey(fromStatus)}-${statusKey(toStatus)}-${deliveryType}`;
    await seedOrder(orderId, fromStatus, deliveryType);
    await assertOk(
      await commit(
        admin.token,
        statusTransitionWrites(orderId, toStatus, admin.uid, fromStatus),
      ),
    );
    const historyResponse = await getDocument(
      customer.token,
      `orders/${orderId}/statusHistory/${statusKey(toStatus)}`,
    );
    const historyListResponse = await getDocument(
      customer.token,
      `orders/${orderId}/statusHistory`,
    );
    const actionResponse = await getDocument(
      admin.token,
      `adminActions/status-${orderId}-${statusKey(toStatus)}`,
    );
    assert.equal(historyResponse.status, 200);
    assert.equal(historyListResponse.status, 200);
    assert.equal(actionResponse.status, 200);
    const historyData = (await historyResponse.json()).fields;
    assert.equal(historyData.previousStatus.stringValue, fromStatus);
    assert.equal(
      historyData.actionDescription.stringValue,
      `Order status changed from ${fromStatus} to ${toStatus}`,
    );
  });
}

test('admin status update without history and audit records is denied', async () => {
  const orderId = `AQ-${runId}-NO-HISTORY`;
  await seedOrder(orderId, 'Pending', 'pickup');
  const response = await commit(admin.token, [
    documentWrite(
      `orders/${orderId}`,
      { orderStatus: stringValue('Confirmed') },
      {
        mask: ['orderStatus'],
        transforms: [
          { fieldPath: 'statusUpdatedAt', setToServerValue: 'REQUEST_TIME' },
          { fieldPath: 'confirmedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('customers cannot read another customer order status history', async () => {
  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(otherOrderId, 'Confirmed'),
    ),
  );
  const response = await getDocument(
    customer.token,
    `orders/${otherOrderId}/statusHistory/confirmed`,
  );
  assert.equal(response.status, 403);
});

test('admin can confirm payment and create an audit record', async () => {
  const response = await commit(
    admin.token,
    paymentConfirmationWrites(ownedOrderId),
  );
  await assertOk(response);
  const action = await getDocument(
    admin.token,
    `adminActions/payment-${ownedOrderId}`,
  );
  const order = await getDocument(admin.token, `orders/${ownedOrderId}`);
  assert.equal(action.status, 200);
  assert.equal(
    (await action.json()).fields.amount.integerValue,
    '100',
  );
  assert.equal((await order.json()).fields.paymentStatus.stringValue, 'Paid');
});

test('payment update without its matching audit entry is denied atomically', async () => {
  const orderId = `AQ-${runId}-PAYMENT-NO-AUDIT`;
  await seedOrder(orderId, 'Pending', 'pickup');
  const response = await commit(admin.token, [
    documentWrite(
      `orders/${orderId}`,
      { paymentStatus: stringValue('Paid') },
      {
        mask: ['paymentStatus'],
        transforms: [{ fieldPath: 'paidAt', setToServerValue: 'REQUEST_TIME' }],
      },
    ),
  ]);
  assert.equal(response.status, 403);
  const order = await getDocument(admin.token, `orders/${orderId}`);
  assert.equal((await order.json()).fields.paymentStatus.stringValue, 'Unpaid');
});

test('payment audit must be deterministic and match the full order amount', async () => {
  const orderId = `AQ-${runId}-PAYMENT-INVALID-AUDIT`;
  await seedOrder(orderId, 'Pending', 'pickup');
  const wrongAmount = await commit(
    admin.token,
    paymentConfirmationWrites(orderId, 99),
  );
  assert.equal(wrongAmount.status, 403);
  const alternateId = paymentConfirmationWrites(orderId);
  alternateId[1].update.name =
    `${resourcePrefix}/adminActions/another-payment-${orderId}`;
  const wrongId = await commit(admin.token, alternateId);
  assert.equal(wrongId.status, 403);
});

test('repeated payment requests cannot create a second audit entry', async () => {
  const orderId = `AQ-${runId}-PAYMENT-REPEATED`;
  await seedOrder(orderId, 'Pending', 'pickup');
  const writes = paymentConfirmationWrites(orderId);
  await assertOk(await commit(admin.token, writes));
  const retry = await commit(admin.token, writes);
  assert.equal(retry.status, 403);
  const order = await getDocument(admin.token, `orders/${orderId}`);
  const action = await getDocument(
    admin.token,
    `adminActions/payment-${orderId}`,
  );
  assert.equal((await order.json()).fields.paymentStatus.stringValue, 'Paid');
  assert.equal(action.status, 200);
});

test('cancelled orders cannot be paid and payment status remains independent', async () => {
  const cancelledOrderId = `AQ-${runId}-CANCELLED-PAYMENT`;
  await seedOrder(cancelledOrderId, 'Cancelled', 'pickup');
  const cancelledPayment = await commit(
    admin.token,
    paymentConfirmationWrites(cancelledOrderId),
  );
  assert.equal(cancelledPayment.status, 403);

  const deliveredOrderId = `AQ-${runId}-DELIVERED-UNPAID`;
  await seedOrder(deliveredOrderId, 'Delivered', 'pickup');
  const unpaid = await getDocument(admin.token, `orders/${deliveredOrderId}`);
  assert.equal((await unpaid.json()).fields.paymentStatus.stringValue, 'Unpaid');
  await assertOk(
    await commit(
      admin.token,
      paymentConfirmationWrites(deliveredOrderId),
    ),
  );
  const paid = await getDocument(admin.token, `orders/${deliveredOrderId}`);
  const paidFields = (await paid.json()).fields;
  assert.equal(paidFields.orderStatus.stringValue, 'Delivered');
  assert.equal(paidFields.paymentStatus.stringValue, 'Paid');
});

test('only supported cash methods can be confirmed as paid', async () => {
  const orderId = `AQ-${runId}-UNSUPPORTED-PAYMENT`;
  await seedOrder(orderId, 'Pending', 'pickup', 'Online');
  const response = await commit(
    admin.token,
    paymentConfirmationWrites(orderId),
  );
  assert.equal(response.status, 403);
  const order = await getDocument(admin.token, `orders/${orderId}`);
  assert.equal((await order.json()).fields.paymentStatus.stringValue, 'Unpaid');
});

test('customers can submit only their own QR payment claims', async () => {
  const orderId = `AQ-${runId}-QR-CLAIM-OWNER`;
  await seedOrder(orderId, 'Pending', 'pickup', 'InstaPay QR');
  const claimId = 'owner-claim';
  await assertOk(
    await commit(customer.token, [
      paymentClaimCreateWrite(
        orderId,
        claimId,
        customer.uid,
        50,
        'TRANSFER-OWNER-001',
      ),
    ]),
  );

  const anotherCustomerClaim = await commit(otherCustomer.token, [
    paymentClaimCreateWrite(
      orderId,
      'other-customer-claim',
      otherCustomer.uid,
      50,
      'TRANSFER-OTHER-001',
    ),
  ]);
  assert.equal(anotherCustomerClaim.status, 403);

  const cashOrderId = `AQ-${runId}-CASH-CLAIM`;
  await seedOrder(cashOrderId, 'Pending', 'pickup');
  const cashClaim = await commit(customer.token, [
    paymentClaimCreateWrite(
      cashOrderId,
      'cash-claim',
      customer.uid,
      50,
      'TRANSFER-CASH-001',
    ),
  ]);
  assert.equal(cashClaim.status, 403);
});

test('admin can verify a partial QR payment once and update the balance', async () => {
  const orderId = `AQ-${runId}-QR-PARTIAL`;
  const claimId = 'partial-claim';
  await seedOrder(orderId, 'Pending', 'pickup', 'InstaPay QR');
  await assertOk(
    await commit(customer.token, [
      paymentClaimCreateWrite(
        orderId,
        claimId,
        customer.uid,
        50,
        'TRANSFER-PARTIAL-001',
      ),
    ]),
  );

  const unauthorizedReview = await commit(
    customer.token,
    qrPaymentReviewWrites(orderId, claimId, 50, { approve: true }),
  );
  assert.equal(unauthorizedReview.status, 403);
  await assertOk(
    await commit(
      admin.token,
      qrPaymentReviewWrites(orderId, claimId, 50, { approve: true }),
    ),
  );

  const order = await getDocument(admin.token, `orders/${orderId}`);
  const fields = (await order.json()).fields;
  assert.equal(fields.paidAmount.integerValue, '50');
  assert.equal(fields.paymentStatus.stringValue, 'Partially Paid');
  assert.equal(fields.lastPaymentClaimId.stringValue, claimId);

  const duplicateReview = await commit(
    admin.token,
    qrPaymentReviewWrites(orderId, claimId, 50, { approve: true }),
  );
  assert.equal(duplicateReview.status, 403);
});

test('QR claims cannot exceed the remaining balance and can complete payment', async () => {
  const orderId = `AQ-${runId}-QR-REMAINDER`;
  const claimId = 'remainder-claim';
  await seedOrder(orderId, 'Pending', 'pickup', 'InstaPay QR');
  await assertOk(
    await commit('owner', [
      documentWrite(
        `orders/${orderId}`,
        {
          paymentStatus: stringValue('Partially Paid'),
          paidAmount: integerValue(80),
        },
        { mask: ['paymentStatus', 'paidAmount'] },
      ),
    ]),
  );

  const overpaymentClaim = await commit(customer.token, [
    paymentClaimCreateWrite(
      orderId,
      'overpayment-claim',
      customer.uid,
      21,
      'TRANSFER-OVERPAY-001',
    ),
  ]);
  assert.equal(overpaymentClaim.status, 403);
  await assertOk(
    await commit(customer.token, [
      paymentClaimCreateWrite(
        orderId,
        claimId,
        customer.uid,
        20,
        'TRANSFER-REMAINDER-001',
      ),
    ]),
  );
  await assertOk(
    await commit(
      admin.token,
      qrPaymentReviewWrites(orderId, claimId, 20, {
        approve: true,
        paidAmount: 80,
      }),
    ),
  );

  const order = await getDocument(admin.token, `orders/${orderId}`);
  const fields = (await order.json()).fields;
  assert.equal(fields.paidAmount.integerValue, '100');
  assert.equal(fields.paymentStatus.stringValue, 'Paid');
  assert.ok(fields.paidAt.timestampValue);
});

test('admin can reject a cancelled order claim with a reason', async () => {
  const orderId = `AQ-${runId}-QR-REJECT`;
  const claimId = 'rejected-claim';
  await seedOrder(orderId, 'Pending', 'pickup', 'InstaPay QR');
  await assertOk(
    await commit(customer.token, [
      paymentClaimCreateWrite(
        orderId,
        claimId,
        customer.uid,
        50,
        'TRANSFER-REJECT-001',
      ),
    ]),
  );
  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(orderId, 'Cancelled', admin.uid, 'Pending'),
    ),
  );

  const missingNote = await commit(
    admin.token,
    qrPaymentReviewWrites(orderId, claimId, 50, {
      approve: false,
      reviewNote: '',
    }),
  );
  assert.equal(missingNote.status, 403);
  await assertOk(
    await commit(
      admin.token,
      qrPaymentReviewWrites(orderId, claimId, 50, { approve: false }),
    ),
  );

  const order = await getDocument(admin.token, `orders/${orderId}`);
  const claim = await getDocument(
    admin.token,
    `orders/${orderId}/paymentClaims/${claimId}`,
  );
  assert.equal((await order.json()).fields.orderStatus.stringValue, 'Cancelled');
  assert.equal((await order.json()).fields.paidAmount.integerValue, '0');
  assert.equal((await order.json()).fields.paymentStatus.stringValue, 'Unpaid');
  assert.equal((await claim.json()).fields.status.stringValue, 'Rejected');
});

test('full refund initiation and cash return are separately audited', async () => {
  const orderId = `AQ-${runId}-REFUND-FULL`;
  await seedPaidCancelledOrder(orderId);

  await assertOk(
    await commit(admin.token, refundWrites(orderId, 'Initiated')),
  );
  const initiatedOrder = await getDocument(admin.token, `orders/${orderId}`);
  const initiatedFields = (await initiatedOrder.json()).fields;
  assert.equal(initiatedFields.paymentStatus.stringValue, 'Paid');
  assert.equal(initiatedFields.refundStatus.stringValue, 'Initiated');
  assert.equal(initiatedFields.refundAmount.integerValue, '100');
  assert.equal(initiatedFields.orderStatus.stringValue, 'Cancelled');

  await assertOk(
    await commit(admin.token, refundWrites(orderId, 'Returned')),
  );
  const returnedOrder = await getDocument(admin.token, `orders/${orderId}`);
  const returnedFields = (await returnedOrder.json()).fields;
  assert.equal(returnedFields.paymentStatus.stringValue, 'Paid');
  assert.equal(returnedFields.refundStatus.stringValue, 'Returned');
  assert.equal(returnedFields.refundAmount.integerValue, '100');

  for (const [key, status, action] of [
    ['initiated', 'Initiated', 'refund_initiated'],
    ['returned', 'Returned', 'refund_returned'],
  ]) {
    const history = await getDocument(
      customer.token,
      `orders/${orderId}/refundHistory/${key}`,
    );
    const audit = await getDocument(
      admin.token,
      `adminActions/refund-${orderId}-${key}`,
    );
    assert.equal(history.status, 200);
    assert.equal(audit.status, 200);
    const historyFields = (await history.json()).fields;
    const auditFields = (await audit.json()).fields;
    assert.equal(historyFields.status.stringValue, status);
    assert.equal(auditFields.action.stringValue, action);
    assert.equal(auditFields.adminId.stringValue, admin.uid);
  }
});

test('refunds require cancelled paid orders and the full order amount', async () => {
  const unpaidId = `AQ-${runId}-REFUND-UNPAID`;
  await seedOrder(unpaidId, 'Cancelled', 'pickup');
  assert.equal(
    (
      await commit(admin.token, refundWrites(unpaidId, 'Initiated'))
    ).status,
    403,
  );

  const wrongAmountId = `AQ-${runId}-REFUND-AMOUNT`;
  await seedPaidCancelledOrder(wrongAmountId);
  assert.equal(
    (
      await commit(
        admin.token,
        refundWrites(wrongAmountId, 'Initiated', 99),
      )
    ).status,
    403,
  );
});

test('refund order updates and audit entries cannot be written separately', async () => {
  const orderId = `AQ-${runId}-REFUND-NO-AUDIT`;
  await seedPaidCancelledOrder(orderId);
  const writes = refundWrites(orderId, 'Initiated');
  const orderOnly = await commit(admin.token, [writes[0]]);
  const auditOnly = await commit(admin.token, [writes[2]]);
  const historyOnly = await commit(admin.token, [writes[1]]);
  assert.equal(orderOnly.status, 403);
  assert.equal(auditOnly.status, 403);
  assert.equal(historyOnly.status, 403);
});

test('concurrent refund initiation allows only one immutable history entry', async () => {
  const orderId = `AQ-${runId}-REFUND-RACE`;
  await seedPaidCancelledOrder(orderId);
  const writes = refundWrites(orderId, 'Initiated');
  const responses = await Promise.all([
    commit(admin.token, writes),
    commit(admin.token, writes),
  ]);
  assert.equal(responses.filter((response) => response.ok).length, 1);
  assert.equal(responses.filter((response) => response.status === 403).length, 1);
  const retry = await commit(admin.token, writes);
  assert.equal(retry.status, 403);
});

test('customer cannot confirm an order or payment', async () => {
  const orderResponse = await commit(customer.token, [
    documentWrite(
      `orders/${otherOrderId}`,
      { orderStatus: stringValue('Confirmed') },
      {
        mask: ['orderStatus'],
        transforms: [
          { fieldPath: 'confirmedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    ),
  ]);
  const paymentResponse = await commit(customer.token, [
    documentWrite(
      `orders/${otherOrderId}`,
      { paymentStatus: stringValue('Paid') },
      {
        mask: ['paymentStatus'],
        transforms: [{ fieldPath: 'paidAt', setToServerValue: 'REQUEST_TIME' }],
      },
    ),
  ]);
  assert.equal(orderResponse.status, 403);
  assert.equal(paymentResponse.status, 403);
});

test('admin cannot alter order totals or customer data', async () => {
  const totalResponse = await commit(admin.token, [
    documentWrite(
      `orders/${otherOrderId}`,
      { totalAmount: integerValue(999) },
      { mask: ['totalAmount'] },
    ),
  ]);
  const customerResponse = await commit(admin.token, [
    documentWrite(
      `orders/${otherOrderId}`,
      { customerId: stringValue(admin.uid) },
      { mask: ['customerId'] },
    ),
  ]);
  assert.equal(totalResponse.status, 403);
  assert.equal(customerResponse.status, 403);
});

test('admin cannot edit another user profile', async () => {
  const response = await commit(admin.token, [
    documentWrite(
      `users/${otherCustomer.uid}`,
      { fullName: stringValue('Changed by admin') },
      { mask: ['fullName'] },
    ),
  ]);
  assert.equal(response.status, 403);
});

async function assertStatusDenied(orderId, fromStatus, toStatus, deliveryType, token = admin.token) {
  await seedOrder(orderId, fromStatus, deliveryType);
  const response = await commit(
    token,
    statusTransitionWrites(orderId, toStatus, admin.uid, fromStatus),
  );
  assert.equal(response.status, 403);
}

test('status changes cannot skip steps', async () => {
  await assertStatusDenied(
    `AQ-${runId}-SKIP`,
    'Pending',
    'Preparing',
    'delivery',
  );
});

test('status changes cannot move backward', async () => {
  await assertStatusDenied(
    `AQ-${runId}-BACKWARD`,
    'Confirmed',
    'Pending',
    'pickup',
  );
});

test('cancelled orders cannot become delivered', async () => {
  await assertStatusDenied(
    `AQ-${runId}-CANCELLED-DELIVERED`,
    'Cancelled',
    'Delivered',
    'delivery',
  );
});

test('delivered orders are final', async () => {
  await assertStatusDenied(
    `AQ-${runId}-DELIVERED-FINAL`,
    'Delivered',
    'Cancelled',
    'pickup',
  );
});

test('cancelled orders are final', async () => {
  await assertStatusDenied(
    `AQ-${runId}-CANCELLED-FINAL`,
    'Cancelled',
    'Confirmed',
    'delivery',
  );
});

test('pickup orders cannot use Out for Delivery', async () => {
  await assertStatusDenied(
    `AQ-${runId}-PICKUP-OUT`,
    'Preparing',
    'Out for Delivery',
    'pickup',
  );
});

test('QR-bearing orders cannot complete without matching QR verification', async () => {
  const orderId = `AQ-${runId}-DELIVERED-WITHOUT-QR`;
  await seedOrder(orderId, 'Preparing', 'delivery');
  const missingProof = await commit(
    admin.token,
    statusTransitionWrites(
      orderId,
      'Out for Delivery',
      admin.uid,
      'Preparing',
    ),
  );
  assert.equal(missingProof.status, 200);

  const deliveredWithoutProof = await commit(
    admin.token,
    statusTransitionWrites(
      orderId,
      'Delivered',
      admin.uid,
      'Out for Delivery',
      null,
    ),
  );
  assert.equal(deliveredWithoutProof.status, 403);
  const deliveredWithWrongProof = await commit(
    admin.token,
    statusTransitionWrites(
      orderId,
      'Delivered',
      admin.uid,
      'Out for Delivery',
      'B'.repeat(43),
    ),
  );
  assert.equal(deliveredWithWrongProof.status, 403);
  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(
        orderId,
        'Delivered',
        admin.uid,
        'Out for Delivery',
        qrTokenFor(orderId),
      ),
    ),
  );
});

test('customers cannot change order status', async () => {
  await assertStatusDenied(
    `AQ-${runId}-CUSTOMER-STATUS`,
    'Pending',
    'Confirmed',
    'pickup',
    customer.token,
  );
});

test('unauthenticated clients cannot change order status', async () => {
  const orderId = `AQ-${runId}-UNAUTHENTICATED`;
  await seedOrder(orderId, 'Pending', 'delivery');
  const response = await commitUnauthenticated(
    statusTransitionWrites(orderId, 'Confirmed'),
  );
  assert.equal(response.status, 403);
});

test('status history entries cannot be updated or deleted', async () => {
  const orderId = `AQ-${runId}-IMMUTABLE-HISTORY`;
  await seedOrder(orderId, 'Pending', 'pickup');
  await assertOk(
    await commit(
      admin.token,
      statusTransitionWrites(orderId, 'Confirmed'),
    ),
  );
  const historyPath = `orders/${orderId}/statusHistory/confirmed`;
  const updateResponse = await commit(admin.token, [
    documentWrite(historyPath, { changedBy: stringValue('other-admin') }, {
      mask: ['changedBy'],
    }),
  ]);
  const deleteResponse = await fetch(`${documentsUrl}/${historyPath}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${admin.token}` },
  });
  assert.equal(updateResponse.status, 403);
  assert.equal(deleteResponse.status, 403);
});

test('repeated status requests cannot create duplicate history or audit records', async () => {
  const orderId = `AQ-${runId}-STATUS-REPEATED`;
  await seedOrder(orderId, 'Pending', 'pickup');
  const writes = statusTransitionWrites(
    orderId,
    'Confirmed',
    admin.uid,
    'Pending',
  );
  await assertOk(await commit(admin.token, writes));
  const retry = await commit(admin.token, writes);
  assert.equal(retry.status, 403);
  const order = await getDocument(admin.token, `orders/${orderId}`);
  const history = await getDocument(
    admin.token,
    `orders/${orderId}/statusHistory/confirmed`,
  );
  const action = await getDocument(
    admin.token,
    `adminActions/status-${orderId}-confirmed`,
  );
  assert.equal((await order.json()).fields.orderStatus.stringValue, 'Confirmed');
  assert.equal(history.status, 200);
  assert.equal(action.status, 200);
});

test('customer cannot create or read admin actions', async () => {
  const createResponse = await commit(customer.token, [
    adminActionWrite(`customer-action-${runId}`, 'product_edited', productId),
  ]);
  const readResponse = await getDocument(
    customer.token,
    `adminActions/confirm-order-${runId}`,
  );
  assert.equal(createResponse.status, 403);
  assert.equal(readResponse.status, 403);
});

test('admin-created audit actions cannot be updated or deleted', async () => {
  const productId = `immutable-product-${runId}`;
  const writes = auditedProductCreateWrites(productId);
  const actionId = writes[1].update.name.split('/').pop();
  const standaloneAction = await commit(admin.token, [
    adminActionWrite(
      `standalone-product-audit-${runId}`,
      'product_edited',
      productId,
    ),
  ]);
  assert.equal(standaloneAction.status, 403);
  await assertOk(
    await commit(admin.token, writes),
  );
  const updateResponse = await commit(admin.token, [
    documentWrite(
      `adminActions/${actionId}`,
      { targetId: stringValue('changed-target') },
      { mask: ['targetId'] },
    ),
  ]);
  const deleteResponse = await fetch(
    `${documentsUrl}/adminActions/${actionId}`,
    {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${admin.token}` },
    },
  );
  assert.equal(updateResponse.status, 403);
  assert.equal(deleteResponse.status, 403);
});

test('customer cannot update an order', async () => {
  const response = await commit(customer.token, [
    documentWrite(
      `orders/${ownedOrderId}`,
      { paymentStatus: stringValue('Paid') },
      { mask: ['paymentStatus'] },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('customer cannot modify protected delivery information', async () => {
  const orderId = `AQ-${runId}-DELIVERY-IMMUTABLE`;
  await assertOk(
    await createOrder(customer.token, orderId, customer.uid, {
      deliveryType: stringValue('delivery'),
    }),
  );
  const response = await commit(customer.token, [
    documentWrite(
      `orders/${orderId}`,
      { recipientName: stringValue('Changed Recipient') },
      { mask: ['recipientName'] },
    ),
  ]);
  assert.equal(response.status, 403);
});

test('customer cannot delete an order', async () => {
  const response = await fetch(`${documentsUrl}/orders/${ownedOrderId}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${customer.token}` },
  });
  assert.equal(response.status, 403);
});
