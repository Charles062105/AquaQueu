import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/order_qr_reference.dart';
import 'package:aquaqueu/models/delivery_location.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/order_item.dart';
import 'package:aquaqueu/models/order_payment_claim.dart';
import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/models/delivery_slot.dart';

import 'order_service.dart';

class FirestoreOrderService implements OrderService {
  FirestoreOrderService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _firestore.collection('orders');
  CollectionReference<Map<String, dynamic>> get _qrReferences =>
      _firestore.collection('orderQrReferences');
  CollectionReference<Map<String, dynamic>> get _deliverySlots =>
      _firestore.collection('deliverySlots');
  CollectionReference<Map<String, dynamic>> get _deliveryReservations =>
      _firestore.collection('deliverySlotReservations');
  CollectionReference<Map<String, dynamic>> get _notifications =>
      _firestore.collection('notifications');

  @override
  String generateOrderId() {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
    final autoId = _orders.doc().id;
    return 'AQ-$date-$autoId';
  }

  @override
  Future<Order> createOrder({
    required String orderId,
    required String customerId,
    required Map<String, int> quantities,
    required Map<String, int> displayedPrices,
    required bool isDelivery,
    String? paymentMethod,
    required String? recipientName,
    required String? contactNumber,
    required String? deliveryAddress,
    required String? deliverySlotId,
    DeliveryLocation? deliveryLocation,
  }) async {
    final selectedPaymentMethod =
        paymentMethod ?? (isDelivery ? 'Cash on Delivery' : 'Cash on Pickup');
    if (selectedPaymentMethod != 'InstaPay QR' &&
        selectedPaymentMethod !=
            (isDelivery ? 'Cash on Delivery' : 'Cash on Pickup')) {
      throw const OrderValidationFailure('Select a valid payment method.');
    }
    _validateRequest(
      quantities: quantities,
      isDelivery: isDelivery,
      recipientName: recipientName,
      contactNumber: contactNumber,
      deliveryAddress: deliveryAddress,
      deliverySlotId: deliverySlotId,
      deliveryLocation: deliveryLocation,
    );

    final orderReference = _orders.doc(orderId);
    final slotReference = isDelivery
        ? _deliverySlots.doc(deliverySlotId)
        : null;
    final reservationReference = isDelivery
        ? _deliveryReservations.doc(orderId)
        : null;
    final reservationHistoryReference = isDelivery
        ? reservationReference!.collection('history').doc('reserved')
        : null;
    final qrReference = OrderQrReference.generateToken();
    final qrReferenceDocument = _qrReferences.doc(qrReference);
    try {
      return await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(orderReference);
        if (existing.exists) {
          final data = existing.data()!;
          if (_matchesRequest(
            data: data,
            customerId: customerId,
            orderId: orderId,
            quantities: quantities,
            displayedPrices: displayedPrices,
            isDelivery: isDelivery,
            paymentMethod: selectedPaymentMethod,
            recipientName: recipientName,
            contactNumber: contactNumber,
            deliveryAddress: deliveryAddress,
            deliverySlotId: deliverySlotId,
            deliveryLocation: deliveryLocation,
          )) {
            return orderFromData(existing.id, data);
          }
          throw const OrderServiceFailure(
            'This order attempt already exists with different details. '
            'Please review your cart and try again.',
          );
        }

        Map<String, dynamic>? slotData;
        if (slotReference != null) {
          final slotSnapshot = await transaction.get(slotReference);
          if (!slotSnapshot.exists) {
            throw const OrderValidationFailure(
              'That delivery slot is no longer available. Choose another slot.',
            );
          }
          slotData = slotSnapshot.data()!;
          final slotCount = slotData['bookedCount'];
          final capacity = slotData['capacity'];
          final startsAt = slotData['startsAt'];
          if (slotData['isOpen'] != true ||
              slotCount is! int ||
              capacity is! int ||
              slotCount >= capacity ||
              startsAt is! Timestamp ||
              !startsAt.toDate().isAfter(DateTime.now())) {
            throw const OrderValidationFailure(
              'That delivery slot is no longer available. Choose another slot.',
            );
          }
          if (slotData['date'] is! String || slotData['time'] is! String) {
            throw const OrderValidationFailure(
              'That delivery slot has invalid schedule information.',
            );
          }
        }

        final productSnapshots =
            <String, DocumentSnapshot<Map<String, dynamic>>>{};
        for (final productId in quantities.keys) {
          final reference = _firestore.collection('products').doc(productId);
          productSnapshots[productId] = await transaction.get(reference);
        }

        final items = <Map<String, dynamic>>[];
        final orderItems = <OrderItem>[];
        var subtotal = 0;
        for (final entry in quantities.entries) {
          final snapshot = productSnapshots[entry.key]!;
          if (!snapshot.exists) {
            throw OrderValidationFailure(
              'A product in your cart is no longer available. '
              'Remove it and review your cart.',
            );
          }
          final data = snapshot.data()!;
          final productName = data['name'];
          final rawPrice = data['price'];
          final available = data['available'];
          if (productName is! String ||
              rawPrice is! num ||
              available is! bool) {
            throw const OrderValidationFailure(
              'A product in your cart has invalid catalog information. '
              'Refresh the catalog and try again.',
            );
          }
          if (!available) {
            throw OrderValidationFailure(
              '$productName is no longer available. Remove it from your cart '
              'before placing the order.',
            );
          }
          if (rawPrice != rawPrice.toInt()) {
            throw OrderValidationFailure(
              '$productName has an unsupported price. Please contact the shop.',
            );
          }
          final unitPrice = rawPrice.toInt();
          if (displayedPrices[entry.key] != unitPrice) {
            throw OrderValidationFailure(
              'The price of $productName has changed. The catalog is being '
              'refreshed; please review the updated cart total.',
            );
          }

          final lineTotal = unitPrice * entry.value;
          subtotal += lineTotal;
          items.add({
            'productId': entry.key,
            'productName': productName,
            'unitPrice': unitPrice,
            'quantity': entry.value,
            'lineTotal': lineTotal,
          });
          orderItems.add(
            OrderItem(
              product: Product(
                id: entry.key,
                name: productName,
                description: '',
                price: unitPrice,
                category: ProductCategory.purified,
              ),
              quantity: entry.value,
            ),
          );
        }

        final deliveryFee = isDelivery ? AppConstants.deliveryFee : 0;
        final totalAmount = subtotal + deliveryFee;
        final preferredDateString = isDelivery
            ? slotData!['date'] as String
            : null;
        final preferredTime = isDelivery ? slotData!['time'] as String : null;
        final orderNumber = orderId;
        final orderData = <String, dynamic>{
          'orderNumber': orderNumber,
          'customerId': customerId,
          'items': items,
          'deliveryType': isDelivery ? 'delivery' : 'pickup',
          'recipientName': isDelivery ? recipientName!.trim() : null,
          'contactNumber': isDelivery ? contactNumber!.trim() : null,
          'deliveryAddress': isDelivery ? deliveryAddress!.trim() : null,
          'preferredDate': preferredDateString,
          'preferredTime': isDelivery ? preferredTime : null,
          if (isDelivery) 'deliverySlotId': deliverySlotId,
          'subtotal': subtotal,
          'deliveryFee': deliveryFee,
          'totalAmount': totalAmount,
          'paymentMethod': selectedPaymentMethod,
          'paymentStatus': 'Unpaid',
          'paidAmount': 0,
          'orderStatus': 'Pending',
          'qrReference': qrReference,
          'createdAt': FieldValue.serverTimestamp(),
          if (isDelivery && deliveryLocation != null)
            'deliveryLocation': GeoPoint(
              deliveryLocation.latitude,
              deliveryLocation.longitude,
            ),
        };
        transaction.set(orderReference, orderData);
        transaction.set(_notifications.doc('order-$orderId-confirmed'), {
          'userId': customerId,
          'orderId': orderId,
          'title': 'Order received',
          'message': 'Your AquaQueue order $orderId has been received.',
          'type': 'order_confirmation',
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.set(qrReferenceDocument, {
          'orderId': orderId,
          'customerId': customerId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        if (slotReference != null) {
          transaction.update(slotReference, {
            'bookedCount': FieldValue.increment(1),
            'lastReservationId': orderId,
          });
          transaction.set(reservationReference!, {
            'orderId': orderId,
            'customerId': customerId,
            'slotId': deliverySlotId,
            'status': 'Reserved',
            'reservedAt': FieldValue.serverTimestamp(),
          });
          transaction.set(reservationHistoryReference!, {
            'event': 'reserved',
            'orderId': orderId,
            'slotId': deliverySlotId,
            'actorId': customerId,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }

        return Order(
          id: orderNumber,
          date: DateTime.now(),
          items: List.unmodifiable(orderItems),
          status: OrderStatus.pending,
          isDelivery: isDelivery,
          paymentMethod: selectedPaymentMethod,
          paymentStatus: 'Unpaid',
          subtotal: subtotal,
          deliveryFee: deliveryFee,
          total: totalAmount,
          paidAmount: 0,
          address: isDelivery ? deliveryAddress!.trim() : null,
          recipientName: isDelivery ? recipientName!.trim() : null,
          contactNumber: isDelivery ? contactNumber!.trim() : null,
          deliveryDate: preferredDateString,
          deliveryTime: isDelivery ? preferredTime : null,
          deliveryLocation: isDelivery ? deliveryLocation : null,
          deliverySlotId: deliverySlotId,
          qrReference: qrReference,
        );
      });
    } on OrderServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        final slotConflict = await _deliverySlotConflict(deliverySlotId);
        if (slotConflict != null) throw slotConflict;
        final catalogConflict = await _catalogConflict(
          quantities: quantities,
          displayedPrices: displayedPrices,
        );
        if (catalogConflict != null) throw catalogConflict;
      }
      throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Stream<List<DeliverySlot>> watchAvailableDeliverySlots(String date) {
    return _deliverySlots
        .where('date', isEqualTo: date)
        .snapshots()
        .map((snapshot) {
          final now = DateTime.now();
          final slots = <DeliverySlot>[];
          for (final document in snapshot.docs) {
            final slot = _deliverySlotFromData(document.id, document.data());
            final startsAt = document.data()['startsAt'];
            if (slot.hasCapacity &&
                startsAt is Timestamp &&
                startsAt.toDate().isAfter(now)) {
              slots.add(slot);
            }
          }
          slots.sort((first, second) => first.time.compareTo(second.time));
          return List<DeliverySlot>.unmodifiable(slots);
        })
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Stream<List<Order>> watchMyOrders(String customerId) {
    return _orders
        .where('customerId', isEqualTo: customerId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => List<Order>.unmodifiable(
            snapshot.docs.map(
              (document) => orderFromData(document.id, document.data()),
            ),
          ),
        )
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Future<List<Order>> getMyOrders(String customerId) async {
    try {
      final snapshot = await _orders
          .where('customerId', isEqualTo: customerId)
          .orderBy('createdAt', descending: true)
          .get();
      return List<Order>.unmodifiable(
        snapshot.docs.map(
          (document) => orderFromData(document.id, document.data()),
        ),
      );
    } on FirebaseException catch (error) {
      throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Stream<Order> watchOrder(String orderId) {
    return _orders
        .doc(orderId)
        .snapshots()
        .map((snapshot) {
          if (!snapshot.exists) {
            throw const OrderServiceFailure(
              'This order is no longer available.',
            );
          }
          return orderFromData(snapshot.id, snapshot.data()!);
        })
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Stream<List<OrderStatusHistoryEntry>> watchStatusHistory(String orderId) {
    return _orders
        .doc(orderId)
        .collection('statusHistory')
        .orderBy('changedAt')
        .snapshots()
        .map(
          (snapshot) => List<OrderStatusHistoryEntry>.unmodifiable(
            snapshot.docs.map((document) {
              final data = document.data();
              final status = _statusFromValue(data['status']);
              final changedBy = data['changedBy'];
              final changedAt = data['changedAt'];
              if (changedBy is! String) {
                throw const FormatException(
                  'This order has invalid status history.',
                );
              }
              return OrderStatusHistoryEntry(
                status: status,
                changedBy: changedBy,
                changedAt: changedAt is Timestamp ? changedAt.toDate() : null,
                previousStatus: data['previousStatus'] == null
                    ? null
                    : _statusFromValue(data['previousStatus']),
                actionDescription: data['actionDescription'] is String
                    ? data['actionDescription'] as String
                    : null,
              );
            }),
          ),
        )
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Stream<List<OrderPaymentClaim>> watchPaymentClaims(String orderId) {
    return _orders
        .doc(orderId)
        .collection('paymentClaims')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => List<OrderPaymentClaim>.unmodifiable(
            snapshot.docs.map(
              (document) => _paymentClaimFromData(document.id, document.data()),
            ),
          ),
        )
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Future<void> submitPaymentClaim({
    required String orderId,
    required String customerId,
    required int amount,
    required String transferReference,
  }) async {
    final reference = transferReference.trim();
    if (amount <= 0 || reference.isEmpty || reference.length > 120) {
      throw const OrderValidationFailure(
        'Enter a valid payment amount and transfer reference.',
      );
    }
    try {
      await _orders.doc(orderId).collection('paymentClaims').add({
        'customerId': customerId,
        'amount': amount,
        'transferReference': reference,
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw OrderServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  static void _validateRequest({
    required Map<String, int> quantities,
    required bool isDelivery,
    required String? recipientName,
    required String? contactNumber,
    required String? deliveryAddress,
    required String? deliverySlotId,
    required DeliveryLocation? deliveryLocation,
  }) {
    if (quantities.isEmpty) {
      throw const OrderValidationFailure(
        'Your cart is empty. Add a product before placing an order.',
      );
    }
    if (quantities.length > 3) {
      throw const OrderValidationFailure(
        'An order can include up to three different products.',
      );
    }
    if (quantities.values.any((quantity) => quantity < 1 || quantity > 99)) {
      throw const OrderValidationFailure(
        'Product quantities must be between 1 and 99.',
      );
    }
    if (isDelivery) {
      if (recipientName == null || recipientName.trim().isEmpty) {
        throw const OrderValidationFailure('Enter the recipient name.');
      }
      if (contactNumber == null || contactNumber.trim().isEmpty) {
        throw const OrderValidationFailure('Enter a contact number.');
      }
      if (!RegExp(r'^(09[0-9]{9}|\+639[0-9]{9}|639[0-9]{9})$')
          .hasMatch(contactNumber.trim())) {
        throw const OrderValidationFailure(
          'Enter a valid Philippine contact number.',
        );
      }
      if (deliveryAddress == null || deliveryAddress.trim().isEmpty) {
        throw const OrderValidationFailure(
          'Enter a complete delivery address.',
        );
      }
      if (deliverySlotId == null || deliverySlotId.trim().isEmpty) {
        throw const OrderValidationFailure(
          'Choose an available delivery slot.',
        );
      }
      if (deliveryLocation != null && !deliveryLocation.isValid) {
        throw const OrderValidationFailure(
          'Choose a valid delivery location on the map.',
        );
      }
    } else if (deliveryLocation != null) {
      throw const OrderValidationFailure(
        'Pickup orders cannot include a delivery location.',
      );
    } else if (recipientName != null || contactNumber != null) {
      throw const OrderValidationFailure(
        'Pickup orders cannot include delivery information.',
      );
    }
  }

  Future<OrderValidationFailure?> _catalogConflict({
    required Map<String, int> quantities,
    required Map<String, int> displayedPrices,
  }) async {
    try {
      for (final productId in quantities.keys) {
        final snapshot = await _firestore
            .collection('products')
            .doc(productId)
            .get();
        final data = snapshot.data();
        if (!snapshot.exists || data == null || data['available'] != true) {
          return const OrderValidationFailure(
            'A product in your cart is no longer available. '
            'Review your cart before trying again.',
          );
        }
        final productName = data['name'];
        final currentPrice = data['price'];
        if (productName is String &&
            currentPrice is num &&
            displayedPrices[productId] != currentPrice.toInt()) {
          return OrderValidationFailure(
            'The price of $productName has changed. '
            'Review the updated cart total before trying again.',
          );
        }
      }
    } on FirebaseException {
      return null;
    }
    return null;
  }

  static bool _matchesRequest({
    required Map<String, dynamic> data,
    required String customerId,
    required String orderId,
    required Map<String, int> quantities,
    required Map<String, int> displayedPrices,
    required bool isDelivery,
    required String paymentMethod,
    required String? recipientName,
    required String? contactNumber,
    required String? deliveryAddress,
    required String? deliverySlotId,
    required DeliveryLocation? deliveryLocation,
  }) {
    final items = data['items'];
    if (data['customerId'] != customerId ||
        data['orderNumber'] != orderId ||
        data['deliveryType'] != (isDelivery ? 'delivery' : 'pickup') ||
        data['recipientName'] != (isDelivery ? recipientName?.trim() : null) ||
        data['contactNumber'] != (isDelivery ? contactNumber?.trim() : null) ||
        data['deliveryAddress'] !=
            (isDelivery ? deliveryAddress?.trim() : null) ||
        data['deliverySlotId'] != (isDelivery ? deliverySlotId : null) ||
        !_matchesLocation(data, isDelivery ? deliveryLocation : null) ||
        data['paymentMethod'] != paymentMethod ||
        items is! List ||
        items.length != quantities.length) {
      return false;
    }
    for (final item in items) {
      if (item is! Map<String, dynamic> ||
          quantities[item['productId']] != item['quantity'] ||
          displayedPrices[item['productId']] != item['unitPrice']) {
        return false;
      }
    }
    return true;
  }

  static bool _matchesLocation(
    Map<String, dynamic> data,
    DeliveryLocation? location,
  ) {
    final stored = data['deliveryLocation'];
    if (location == null) return !data.containsKey('deliveryLocation');
    return stored is GeoPoint &&
        stored.latitude == location.latitude &&
        stored.longitude == location.longitude;
  }

  static Order orderFromData(String documentId, Map<String, dynamic> data) {
    final rawItems = data['items'];
    final createdAt = data['createdAt'];
    if (rawItems is! List || createdAt is! Timestamp) {
      throw const FormatException('This order has invalid stored data.');
    }
    final items = <OrderItem>[];
    for (final rawItem in rawItems) {
      if (rawItem is! Map<String, dynamic>) {
        throw const FormatException('This order contains an invalid item.');
      }
      final productId = rawItem['productId'];
      final productName = rawItem['productName'];
      final unitPrice = rawItem['unitPrice'];
      final quantity = rawItem['quantity'];
      final lineTotal = rawItem['lineTotal'];
      if (productId is! String ||
          productName is! String ||
          unitPrice is! num ||
          quantity is! int ||
          lineTotal != unitPrice * quantity) {
        throw const FormatException('This order contains an invalid item.');
      }
      items.add(
        OrderItem(
          product: Product(
            id: productId,
            name: productName,
            description: '',
            price: unitPrice.toInt(),
            category: ProductCategory.purified,
          ),
          quantity: quantity,
        ),
      );
    }

    final orderNumber = data['orderNumber'];
    final deliveryType = data['deliveryType'];
    final subtotal = data['subtotal'];
    final deliveryFee = data['deliveryFee'];
    final totalAmount = data['totalAmount'];
    final paymentMethod = data['paymentMethod'];
    final paymentStatus = data['paymentStatus'];
    final storedPaidAmount = data['paidAmount'];
    final orderStatus = data['orderStatus'];
    final refundStatus = orderRefundStatusFromValue(data['refundStatus']);
    final refundAmount = data['refundAmount'];
    if (orderNumber is! String ||
        deliveryType is! String ||
        subtotal is! num ||
        deliveryFee is! num ||
        totalAmount is! num ||
        paymentMethod is! String ||
        paymentStatus is! String ||
        (storedPaidAmount != null && storedPaidAmount is! int) ||
        orderStatus is! String) {
      throw const FormatException('This order has invalid stored data.');
    }
    if ((refundStatus == null && refundAmount != null) ||
        (refundStatus != null &&
            (refundAmount is! int ||
                refundAmount <= 0 ||
                refundAmount != totalAmount))) {
      throw const FormatException('This order has invalid refund data.');
    }
    final paidAmount = storedPaidAmount is int
        ? storedPaidAmount
        : (paymentStatus == 'Paid' ? totalAmount.toInt() : 0);
    if (paidAmount < 0 ||
        paidAmount > totalAmount ||
        (paymentStatus == 'Unpaid' && paidAmount != 0) ||
        (paymentStatus == 'Partially Paid' &&
            (paidAmount == 0 || paidAmount >= totalAmount)) ||
        (paymentStatus == 'Paid' && paidAmount != totalAmount)) {
      throw const FormatException('This order has invalid payment data.');
    }
    final status = _statusFromValue(orderStatus);
    final isDelivery = deliveryType == 'delivery';
    final deliverySlotId = data['deliverySlotId'];
    final recipientName = data['recipientName'];
    final contactNumber = data['contactNumber'];
    if ((deliverySlotId != null && deliverySlotId is! String) ||
        (recipientName != null && recipientName is! String) ||
        (contactNumber != null && contactNumber is! String)) {
      throw const FormatException(
        'This order has invalid delivery information.',
      );
    }
    return Order(
      id: orderNumber,
      date: createdAt.toDate(),
      items: List.unmodifiable(items),
      status: status,
      isDelivery: isDelivery,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      subtotal: subtotal.toInt(),
      deliveryFee: deliveryFee.toInt(),
      total: totalAmount.toInt(),
      paidAmount: paidAmount,
      address: data['deliveryAddress'] as String?,
      recipientName: recipientName as String?,
      contactNumber: contactNumber as String?,
      deliveryDate: data['preferredDate'] as String?,
      deliveryTime: data['preferredTime'] as String?,
      deliveryLocation: _locationFromData(data['deliveryLocation']),
      deliverySlotId: deliverySlotId as String?,
      qrReference: data['qrReference'] is String
          ? data['qrReference'] as String
          : null,
      paidAt: data['paidAt'] is Timestamp
          ? (data['paidAt'] as Timestamp).toDate()
          : null,
      refundStatus: refundStatus,
      refundAmount: refundAmount is int ? refundAmount : null,
    );
  }

  static OrderPaymentClaim _paymentClaimFromData(
    String id,
    Map<String, dynamic> data,
  ) {
    final customerId = data['customerId'];
    final amount = data['amount'];
    final transferReference = data['transferReference'];
    final status = data['status'];
    final createdAt = data['createdAt'];
    final reviewedAt = data['reviewedAt'];
    final reviewedBy = data['reviewedBy'];
    final reviewNote = data['reviewNote'];
    if (customerId is! String ||
        amount is! int ||
        amount <= 0 ||
        transferReference is! String ||
        status is! String ||
        !['Pending', 'Confirmed', 'Rejected'].contains(status) ||
        (createdAt != null && createdAt is! Timestamp) ||
        (reviewedAt != null && reviewedAt is! Timestamp) ||
        (reviewedBy != null && reviewedBy is! String) ||
        (reviewNote != null && reviewNote is! String)) {
      throw const FormatException('This payment record has invalid data.');
    }
    return OrderPaymentClaim(
      id: id,
      customerId: customerId,
      amount: amount,
      transferReference: transferReference,
      status: status,
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
      reviewedAt: reviewedAt is Timestamp ? reviewedAt.toDate() : null,
      reviewedBy: reviewedBy as String?,
      reviewNote: reviewNote as String?,
    );
  }

  static DeliveryLocation? _locationFromData(Object? value) {
    if (value == null) return null;
    if (value is! GeoPoint) {
      throw const FormatException(
        'This order has an invalid delivery location.',
      );
    }
    final location = DeliveryLocation(
      latitude: value.latitude,
      longitude: value.longitude,
    );
    if (!location.isValid) {
      throw const FormatException(
        'This order has an invalid delivery location.',
      );
    }
    return location;
  }

  Future<OrderValidationFailure?> _deliverySlotConflict(String? slotId) async {
    if (slotId == null) return null;
    try {
      final snapshot = await _deliverySlots.doc(slotId).get();
      if (!snapshot.exists) {
        return const OrderValidationFailure(
          'That delivery slot is no longer available. Choose another slot.',
        );
      }
      final data = snapshot.data()!;
      final startsAt = data['startsAt'];
      if (data['isOpen'] != true ||
          data['bookedCount'] is! int ||
          data['capacity'] is! int ||
          (data['bookedCount'] as int) >= (data['capacity'] as int) ||
          startsAt is! Timestamp ||
          !startsAt.toDate().isAfter(DateTime.now())) {
        return const OrderValidationFailure(
          'That delivery slot is no longer available. Choose another slot.',
        );
      }
    } on FirebaseException {
      return null;
    }
    return null;
  }

  static DeliverySlot _deliverySlotFromData(
    String id,
    Map<String, dynamic> data,
  ) {
    final date = data['date'];
    final time = data['time'];
    final capacity = data['capacity'];
    final bookedCount = data['bookedCount'];
    final isOpen = data['isOpen'];
    if (date is! String ||
        time is! String ||
        capacity is! int ||
        bookedCount is! int ||
        isOpen is! bool ||
        data['startsAt'] is! Timestamp) {
      throw const FormatException('A delivery slot has invalid stored data.');
    }
    return DeliverySlot(
      id: id,
      date: date,
      time: time,
      capacity: capacity,
      bookedCount: bookedCount,
      isOpen: isOpen,
    );
  }

  static OrderStatus _statusFromValue(Object? value) => switch (value) {
    'Pending' => OrderStatus.pending,
    'Confirmed' => OrderStatus.confirmed,
    'Preparing' => OrderStatus.preparing,
    'Out for Delivery' => OrderStatus.outForDelivery,
    'Delivered' => OrderStatus.delivered,
    'Cancelled' => OrderStatus.cancelled,
    _ => throw const FormatException('This order has an unknown status.'),
  };

  static String _friendlyFirestoreMessage(String code) => switch (code) {
    'permission-denied' =>
      'AquaQueue could not save this order. Check that you are signed in, '
          'then try again.',
    'unavailable' || 'deadline-exceeded' =>
      'The order service is temporarily unavailable. Your cart is still here; '
          'check your connection and try again.',
    'failed-precondition' =>
      'The order service is not ready yet. Please try again later.',
    _ => 'The order could not be submitted. Your cart is still here; please try again.',
  };
}
