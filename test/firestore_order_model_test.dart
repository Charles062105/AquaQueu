import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/services/firestore_order_service.dart';

Map<String, dynamic> _orderData({
  required String deliveryType,
  String? recipientName,
  String? contactNumber,
}) {
  final data = <String, dynamic>{
    'orderNumber': 'AQ-MODEL-001',
    'customerId': 'customer-1',
    'items': [
      {
        'productId': 'water-1',
        'productName': 'Test Water',
        'unitPrice': 50,
        'quantity': 1,
        'lineTotal': 50,
      },
    ],
    'deliveryType': deliveryType,
    'deliveryAddress': deliveryType == 'delivery' ? '12 Test Street' : null,
    'preferredDate': deliveryType == 'delivery' ? '2030-01-01' : null,
    'preferredTime': deliveryType == 'delivery' ? '10:00' : null,
    'subtotal': 50,
    'deliveryFee': deliveryType == 'delivery' ? 30 : 0,
    'totalAmount': deliveryType == 'delivery' ? 80 : 50,
    'paymentMethod': deliveryType == 'delivery'
        ? 'Cash on Delivery'
        : 'Cash on Pickup',
    'paymentStatus': 'Unpaid',
    'paidAmount': 0,
    'orderStatus': 'Pending',
    'createdAt': Timestamp.fromDate(DateTime(2026, 11, 16)),
  };
  if (recipientName != null) data['recipientName'] = recipientName;
  if (contactNumber != null) data['contactNumber'] = contactNumber;
  return data;
}

void main() {
  test('reads delivery contact fields', () {
    final order = FirestoreOrderService.orderFromData(
      'AQ-MODEL-001',
      _orderData(
        deliveryType: 'delivery',
        recipientName: 'Test Recipient',
        contactNumber: '09171234567',
      ),
    );

    expect(order.isDelivery, isTrue);
    expect(order.recipientName, 'Test Recipient');
    expect(order.contactNumber, '09171234567');
    expect(order.address, '12 Test Street');
  });

  test('reads legacy orders without recipient and contact fields', () {
    final order = FirestoreOrderService.orderFromData(
      'AQ-MODEL-001',
      _orderData(deliveryType: 'delivery'),
    );

    expect(order.isDelivery, isTrue);
    expect(order.recipientName, isNull);
    expect(order.contactNumber, isNull);
    expect(order.address, '12 Test Street');
  });

  test('reads pickup orders without delivery-specific information', () {
    final order = FirestoreOrderService.orderFromData(
      'AQ-MODEL-001',
      _orderData(deliveryType: 'pickup'),
    );

    expect(order.isDelivery, isFalse);
    expect(order.recipientName, isNull);
    expect(order.contactNumber, isNull);
    expect(order.address, isNull);
  });

  test('maps out-for-delivery to its customer-facing status label', () {
    expect(OrderStatus.outForDelivery.label, 'Out for Delivery');
    expect(OrderStatus.outForDelivery.customerLabel, 'On Delivery');
    expect(
      OrderStatus.outForDelivery.customerDescription,
      'Your order is currently on delivery.',
    );
  });
}
