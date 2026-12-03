import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import 'package:aquaqueu/admin/admin_dashboard_stats.dart';
import 'package:aquaqueu/admin/admin_order.dart';
import 'package:aquaqueu/admin/admin_product_input.dart';
import 'package:aquaqueu/admin/refund_history_entry.dart';
import 'package:aquaqueu/admin/scanned_order_summary.dart';
import 'package:aquaqueu/models/order_qr_reference.dart';
import 'package:aquaqueu/models/app_user.dart';
import 'package:aquaqueu/models/delivery_slot.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/order_payment_claim.dart';

import 'admin_service.dart';
import 'firestore_order_service.dart';

class FirestoreAdminService implements AdminService {
  FirestoreAdminService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _firestore.collection('orders');
  CollectionReference<Map<String, dynamic>> get _products =>
      _firestore.collection('products');
  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _actions =>
      _firestore.collection('adminActions');
  CollectionReference<Map<String, dynamic>> get _qrReferences =>
      _firestore.collection('orderQrReferences');
  CollectionReference<Map<String, dynamic>> get _deliverySlots =>
      _firestore.collection('deliverySlots');
  CollectionReference<Map<String, dynamic>> get _transactions =>
      _firestore.collection('transactions');
  CollectionReference<Map<String, dynamic>> get _notifications =>
      _firestore.collection('notifications');
  CollectionReference<Map<String, dynamic>> get _deliveryReservations =>
      _firestore.collection('deliverySlotReservations');

  @override
  Future<AdminDashboardStats> getDashboardStats() async {
    try {
      final deliveredAndPaid = _orders
          .where('orderStatus', isEqualTo: 'Delivered')
          .where('paymentStatus', isEqualTo: 'Paid');
      final customers = _users.where('role', isEqualTo: 'customer');
      final availableProducts = _products.where('available', isEqualTo: true);
      final returnedRefunds = _orders.where(
        'refundStatus',
        isEqualTo: 'Returned',
      );
      final results = await Future.wait<AggregateQuerySnapshot>([
        _orders.aggregate(count()).get(),
        _orders
            .where('orderStatus', isEqualTo: 'Pending')
            .aggregate(count())
            .get(),
        _orders
            .where('orderStatus', isEqualTo: 'Confirmed')
            .aggregate(count())
            .get(),
        _orders
            .where('orderStatus', isEqualTo: 'Delivered')
            .aggregate(count())
            .get(),
        deliveredAndPaid.aggregate(sum('totalAmount')).get(),
        customers.aggregate(count()).get(),
        _products.aggregate(count()).get(),
        availableProducts.aggregate(count()).get(),
        returnedRefunds.aggregate(sum('refundAmount')).get(),
      ]);
      final totalProducts = results[6].count ?? 0;
      final availableProductCount = results[7].count ?? 0;
      return AdminDashboardStats(
        totalOrders: results[0].count ?? 0,
        pendingOrders: results[1].count ?? 0,
        confirmedOrders: results[2].count ?? 0,
        completedOrders: results[3].count ?? 0,
        totalRecordedSales: (results[4].getSum('totalAmount') ?? 0).round(),
        totalRefundedCash: (results[8].getSum('refundAmount') ?? 0).round(),
        registeredCustomers: results[5].count ?? 0,
        totalProducts: totalProducts,
        availableProducts: availableProductCount,
        unavailableProducts: totalProducts - availableProductCount,
      );
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Stream<List<AdminOrder>> watchOrders() {
    return _orders.orderBy('createdAt', descending: true).snapshots().asyncMap((
      snapshot,
    ) async {
      try {
        final documents = snapshot.docs;
        final customerIds = documents
            .map((document) => document.data()['customerId'])
            .whereType<String>()
            .toSet()
            .toList();
        final customerProfiles = await _loadCustomers(customerIds);

        return List<AdminOrder>.unmodifiable(
          documents.map((document) {
            final data = document.data();
            final customerId = data['customerId'];
            if (customerId is! String) {
              throw const FormatException(
                'An order is missing its customer identifier.',
              );
            }
            final customer = customerProfiles[customerId];
            return AdminOrder(
              order: FirestoreOrderService.orderFromData(document.id, data),
              customerId: customerId,
              customerName: customer?.fullName ?? 'Unknown customer',
              customerEmail: customer?.email ?? '',
              customerPhone: customer?.phoneNumber ?? '',
            );
          }),
        );
      } on FirebaseException catch (error) {
        throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
      }
    });
  }

  @override
  Stream<List<DeliverySlot>> watchDeliverySlots() {
    final today = DeliverySlot.dateKey(DateTime.now());
    return _deliverySlots
        .where('date', isGreaterThanOrEqualTo: today)
        .orderBy('date')
        .snapshots()
        .map((snapshot) {
          final slots =
              snapshot.docs
                  .map(
                    (document) =>
                        _deliverySlotFromData(document.id, document.data()),
                  )
                  .toList()
                ..sort((first, second) {
                  final dateOrder = first.date.compareTo(second.date);
                  return dateOrder != 0
                      ? dateOrder
                      : first.time.compareTo(second.time);
                });
          return List<DeliverySlot>.unmodifiable(slots);
        })
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Future<String> createDeliverySlot({
    required DateTime startsAt,
    required int capacity,
    required String adminId,
  }) async {
    if (!startsAt.isAfter(DateTime.now())) {
      throw const AdminServiceFailure(
        'Choose a delivery date and time in the future.',
      );
    }
    if (capacity < 1) {
      throw const AdminServiceFailure(
        'Enter a capacity of at least one order.',
      );
    }
    final date = DeliverySlot.dateKey(startsAt);
    final time = DeliverySlot.timeKeyFor(startsAt.hour, startsAt.minute);
    final slotId = DeliverySlot.documentId(date, time);
    final slot = _deliverySlots.doc(slotId);
    final action = _actions.doc();
    try {
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(slot);
        if (existing.exists) {
          throw const AdminServiceFailure(
            'A delivery slot already exists at that date and time.',
          );
        }
        transaction.set(slot, {
          'date': date,
          'time': time,
          'startsAt': Timestamp.fromDate(startsAt),
          'capacity': capacity,
          'bookedCount': 0,
          'isOpen': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastAdminActionId': action.id,
          'lastReservationId': null,
        });
        transaction.set(action, {
          ..._actionData(
            adminId: adminId,
            action: 'delivery_slot_created',
            targetId: slotId,
          ),
          'date': date,
          'time': time,
          'startsAt': Timestamp.fromDate(startsAt),
          'capacity': capacity,
          'isOpen': true,
        });
      });
      return slotId;
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Future<void> updateDeliverySlot({
    required String slotId,
    required int capacity,
    required bool isOpen,
    required String adminId,
  }) async {
    if (capacity < 1) {
      throw const AdminServiceFailure('Capacity must be at least one.');
    }
    final slot = _deliverySlots.doc(slotId);
    final action = _actions.doc();
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(slot);
        if (!snapshot.exists) {
          throw const AdminServiceFailure(
            'This delivery slot no longer exists.',
          );
        }
        final data = snapshot.data()!;
        final bookedCount = data['bookedCount'];
        final previousCapacity = data['capacity'];
        final previousIsOpen = data['isOpen'];
        if (bookedCount is! int ||
            previousCapacity is! int ||
            previousIsOpen is! bool) {
          throw const AdminServiceFailure(
            'This delivery slot has invalid capacity information.',
          );
        }
        if (capacity < bookedCount) {
          throw const AdminServiceFailure(
            'Capacity cannot be lower than the number of booked deliveries.',
          );
        }
        if (capacity == previousCapacity && isOpen == previousIsOpen) return;

        transaction.update(slot, {
          'capacity': capacity,
          'isOpen': isOpen,
          'updatedAt': FieldValue.serverTimestamp(),
          'lastAdminActionId': action.id,
        });
        transaction.set(action, {
          ..._actionData(
            adminId: adminId,
            action: 'delivery_slot_updated',
            targetId: slotId,
          ),
          'previousCapacity': previousCapacity,
          'capacity': capacity,
          'previousIsOpen': previousIsOpen,
          'isOpen': isOpen,
        });
      });
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Stream<List<OrderStatusHistoryEntry>> watchOrderStatusHistory(
    String orderId,
  ) {
    return _orders
        .doc(orderId)
        .collection('statusHistory')
        .orderBy('changedAt')
        .snapshots()
        .map((snapshot) {
          return List<OrderStatusHistoryEntry>.unmodifiable(
            snapshot.docs.map((document) {
              final data = document.data();
              final changedBy = data['changedBy'];
              if (changedBy is! String) {
                throw const FormatException(
                  'This order has invalid status history.',
                );
              }
              return OrderStatusHistoryEntry(
                status: _statusFromValue(data['status']),
                previousStatus: data['previousStatus'] == null
                    ? null
                    : _statusFromValue(data['previousStatus']),
                actionDescription: data['actionDescription'] is String
                    ? data['actionDescription'] as String
                    : null,
                changedBy: changedBy,
                changedAt: (data['changedAt'] as Timestamp?)?.toDate(),
              );
            }),
          );
        })
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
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
            throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Future<void> reviewPaymentClaim({
    required String orderId,
    required String claimId,
    required String adminId,
    required bool approve,
    String? reviewNote,
  }) async {
    final order = _orders.doc(orderId);
    final claim = order.collection('paymentClaims').doc(claimId);
    final action = _actions.doc('qr-payment-$orderId-$claimId');
    final note = reviewNote?.trim() ?? '';
    if (!approve && note.isEmpty) {
      throw const AdminServiceFailure(
        'Add a reason when rejecting a payment claim.',
      );
    }

    try {
      await _firestore.runTransaction((transaction) async {
        final orderSnapshot = await transaction.get(order);
        final claimSnapshot = await transaction.get(claim);
        final actionSnapshot = await transaction.get(action);
        if (!orderSnapshot.exists || !claimSnapshot.exists) {
          throw const AdminServiceFailure(
            'This payment claim or order no longer exists.',
          );
        }
        final data = orderSnapshot.data()!;
        final claimData = claimSnapshot.data()!;
        final expectedStatus = approve ? 'Confirmed' : 'Rejected';
        final expectedAction = approve
            ? 'qr_payment_confirmed'
            : 'qr_payment_rejected';
        if (claimData['status'] == expectedStatus &&
            actionSnapshot.exists &&
            actionSnapshot.data()?['action'] == expectedAction) {
          return;
        }

        final amount = claimData['amount'];
        final paidAmount = data['paidAmount'] ?? 0;
        final totalAmount = data['totalAmount'];
        if (data['paymentMethod'] != 'InstaPay QR' ||
            data['orderNumber'] != orderId ||
            claimData['status'] != 'Pending' ||
            claimData['customerId'] != data['customerId'] ||
            amount is! int ||
            amount <= 0) {
          throw const AdminServiceFailure(
            'This payment claim has invalid order or amount information.',
          );
        }
        if (approve &&
            (paidAmount is! int ||
                totalAmount is! int ||
                paidAmount < 0 ||
                paidAmount >= totalAmount ||
                amount > totalAmount - paidAmount ||
                data['orderStatus'] == 'Cancelled')) {
          throw const AdminServiceFailure(
            'This payment cannot be confirmed against the current order balance.',
          );
        }
        if (actionSnapshot.exists) {
          throw const AdminServiceFailure(
            'This payment review was already recorded. Refresh the order.',
          );
        }

        final now = FieldValue.serverTimestamp();
        transaction.update(claim, {
          'status': expectedStatus,
          'reviewedAt': now,
          'reviewedBy': adminId,
          if (!approve) 'reviewNote': note,
        });
        final actionData =
            _actionData(
                adminId: adminId,
                action: expectedAction,
                targetId: orderId,
              )
              ..['paymentClaimId'] = claimId
              ..['amount'] = amount
              ..['paymentClaimStatus'] = expectedStatus
              ..['previousPaymentStatus'] = data['paymentStatus'];
        if (approve) {
          final nextPaidAmount = (paidAmount as int) + amount;
          actionData['paymentStatus'] = nextPaidAmount == totalAmount
              ? 'Paid'
              : 'Partially Paid';
        } else {
          actionData['paymentStatus'] = data['paymentStatus'];
        }
        if (!approve) actionData['reviewNote'] = note;
        transaction.set(action, actionData);
        if (approve) {
          final nextPaidAmount = paidAmount + amount;
          final nextStatus = nextPaidAmount == totalAmount
              ? 'Paid'
              : 'Partially Paid';
          transaction.update(order, {
            'paidAmount': nextPaidAmount,
            'paymentStatus': nextStatus,
            'lastPaymentClaimId': claimId,
            if (nextStatus == 'Paid') 'paidAt': now,
          });
        }
      });
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Stream<List<RefundHistoryEntry>> watchRefundHistory(String orderId) {
    return _orders
        .doc(orderId)
        .collection('refundHistory')
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snapshot) => List<RefundHistoryEntry>.unmodifiable(
            snapshot.docs.map((document) {
              final data = document.data();
              final status = orderRefundStatusFromValue(data['status']);
              final amount = data['amount'];
              final adminId = data['adminId'];
              final createdAt = data['createdAt'];
              if (status == null ||
                  amount is! int ||
                  amount <= 0 ||
                  adminId is! String ||
                  createdAt is! Timestamp) {
                throw const FormatException(
                  'This order has invalid refund history.',
                );
              }
              return RefundHistoryEntry(
                status: status,
                amount: amount,
                adminId: adminId,
                createdAt: createdAt.toDate(),
              );
            }),
          ),
        )
        .handleError((Object error) {
          if (error is FirebaseException) {
            throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
          }
          throw error;
        });
  }

  @override
  Future<ScannedOrderSummary?> lookupOrderQrReference(String reference) async {
    if (!OrderQrReference.isValidToken(reference)) return null;
    try {
      final referenceSnapshot = await _qrReferences.doc(reference).get();
      if (!referenceSnapshot.exists) return null;
      final referenceData = referenceSnapshot.data()!;
      final orderId = referenceData['orderId'];
      final customerId = referenceData['customerId'];
      if (orderId is! String || customerId is! String) {
        throw const AdminServiceFailure(
          'This QR reference has invalid stored data.',
        );
      }

      final orderSnapshot = await _orders.doc(orderId).get();
      if (!orderSnapshot.exists) return null;
      final data = orderSnapshot.data()!;
      final orderNumber = data['orderNumber'];
      final orderCustomerId = data['customerId'];
      final qrReference = data['qrReference'];
      final status = data['orderStatus'];
      final paymentMethod = data['paymentMethod'];
      final paymentStatus = data['paymentStatus'];
      final totalAmount = data['totalAmount'];
      final storedPaidAmount = data['paidAmount'];
      final deliveryType = data['deliveryType'];
      final rawItems = data['items'];
      final parsedStatus = _statusFromValue(status);
      final refundStatus = orderRefundStatusFromValue(data['refundStatus']);
      final refundAmount = data['refundAmount'];
      if (orderNumber is! String ||
          orderNumber != orderId ||
          orderCustomerId != customerId ||
          qrReference != reference ||
          (deliveryType != 'pickup' && deliveryType != 'delivery')) {
        return null;
      }
      if ((refundStatus == null && refundAmount != null) ||
          (refundStatus != null &&
              (refundAmount is! int || refundAmount <= 0))) {
        throw const AdminServiceFailure('This order has invalid refund data.');
      }
      if (paymentMethod is! String ||
          paymentStatus is! String ||
          (paymentStatus != 'Unpaid' &&
              paymentStatus != 'Partially Paid' &&
              paymentStatus != 'Paid') ||
          totalAmount is! int ||
          totalAmount <= 0 ||
          (storedPaidAmount != null && storedPaidAmount is! int) ||
          rawItems is! List) {
        throw const AdminServiceFailure('This order has invalid stored data.');
      }
      final paidAmount = storedPaidAmount is int
          ? storedPaidAmount
          : (paymentStatus == 'Paid' ? totalAmount : 0);
      if (paidAmount < 0 ||
          paidAmount > totalAmount ||
          (paymentStatus == 'Unpaid' && paidAmount != 0) ||
          (paymentStatus == 'Partially Paid' &&
              (paidAmount == 0 || paidAmount >= totalAmount)) ||
          (paymentStatus == 'Paid' && paidAmount != totalAmount)) {
        throw const AdminServiceFailure('This order has invalid payment data.');
      }

      final items = <String>[];
      for (final item in rawItems) {
        if (item is! Map<String, dynamic> ||
            item['productName'] is! String ||
            item['quantity'] is! int ||
            (item['quantity'] as int) <= 0) {
          throw const AdminServiceFailure(
            'This order contains invalid item data.',
          );
        }
        items.add('${item['productName']} × ${item['quantity']}');
      }

      return ScannedOrderSummary(
        orderNumber: orderNumber,
        status: parsedStatus,
        paymentMethod: paymentMethod,
        paymentStatus: paymentStatus,
        totalAmount: totalAmount.toInt(),
        paidAmount: paidAmount,
        isDelivery: deliveryType == 'delivery',
        items: List.unmodifiable(items),
        qrReference: reference,
        refundStatus: refundStatus,
        refundAmount: refundAmount is int ? refundAmount : null,
      );
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  Future<Map<String, AppUser>> _loadCustomers(List<String> customerIds) async {
    final users = <String, AppUser>{};
    for (var start = 0; start < customerIds.length; start += 30) {
      final end = (start + 30).clamp(0, customerIds.length);
      final snapshot = await _users
          .where(FieldPath.documentId, whereIn: customerIds.sublist(start, end))
          .get();
      for (final document in snapshot.docs) {
        final data = document.data();
        users[document.id] = AppUser(
          uid: document.id,
          fullName: _stringOrEmpty(data['fullName']),
          email: _stringOrEmpty(data['email']),
          phoneNumber: _stringOrEmpty(data['phoneNumber']),
          address: _stringOrEmpty(data['address']),
          role: data['role'] == 'admin' ? 'admin' : 'customer',
        );
      }
    }
    return users;
  }

  @override
  Future<void> confirmPayment({
    required String orderId,
    required String adminId,
  }) async {
    final order = _orders.doc(orderId);
    final action = _actions.doc('payment-$orderId');
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(order);
        if (!snapshot.exists) {
          throw const AdminServiceFailure('This order no longer exists.');
        }
        final data = snapshot.data()!;
        final actionSnapshot = await transaction.get(action);
        final paymentStatus = data['paymentStatus'];
        final totalAmount = data['totalAmount'];
        final orderStatus = _statusFromValue(data['orderStatus']);
        if (paymentStatus == 'Paid' &&
            actionSnapshot.exists &&
            _isMatchingPaymentAction(
              actionSnapshot.data()!,
              orderId: orderId,
              amount: totalAmount,
            )) {
          return;
        }
        if (paymentStatus != 'Unpaid') {
          throw const AdminServiceFailure(
            'Only unpaid orders can be marked as paid.',
          );
        }
        if (orderStatus == OrderStatus.cancelled) {
          throw const AdminServiceFailure(
            'Payment cannot be confirmed for a cancelled order.',
          );
        }
        if (data['orderNumber'] != orderId ||
            data['customerId'] is! String ||
            (data['paymentMethod'] != 'Cash on Pickup' &&
                data['paymentMethod'] != 'Cash on Delivery' &&
                data['paymentMethod'] != 'InstaPay QR') ||
            totalAmount is! int ||
            totalAmount <= 0) {
          throw const AdminServiceFailure(
            'This order is not valid for cash payment confirmation.',
          );
        }
        transaction.update(order, {
          'paymentStatus': 'Paid',
          'paidAmount': totalAmount,
          'paidAt': FieldValue.serverTimestamp(),
        });
        transaction.set(
          action,
          _actionData(
              adminId: adminId,
              action: 'payment_confirmed',
              targetId: orderId,
            )
            ..['previousPaymentStatus'] = 'Unpaid'
            ..['paymentStatus'] = 'Paid'
            ..['amount'] = totalAmount,
        );
        transaction.set(_transactions.doc('payment-$orderId'), {
          'orderId': orderId,
          'customerId': data['customerId'],
          'paymentMethod': data['paymentMethod'],
          'paymentStatus': 'Paid',
          'amountDue': totalAmount,
          'amountReceived': totalAmount,
          'recordedBy': adminId,
          'recordedAt': FieldValue.serverTimestamp(),
          'type': 'payment_confirmed',
        });
      });
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Future<void> initiateRefund({
    required String orderId,
    required String adminId,
  }) async {
    final order = _orders.doc(orderId);
    final history = order.collection('refundHistory').doc('initiated');
    final action = _actions.doc('refund-$orderId-initiated');
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(order);
        final historySnapshot = await transaction.get(history);
        final actionSnapshot = await transaction.get(action);
        if (!snapshot.exists) {
          throw const AdminServiceFailure('This order no longer exists.');
        }
        final data = snapshot.data()!;
        final refundStatus = orderRefundStatusFromValue(data['refundStatus']);
        final totalAmount = data['totalAmount'];
        if (refundStatus != null &&
            historySnapshot.exists &&
            actionSnapshot.exists &&
            _isMatchingRefundAction(
              actionSnapshot.data()!,
              orderId: orderId,
              status: OrderRefundStatus.initiated,
              amount: totalAmount,
            ) &&
            _isMatchingRefundHistory(
              historySnapshot.data()!,
              status: OrderRefundStatus.initiated,
              amount: totalAmount,
              adminId: actionSnapshot.data()!['adminId'],
            )) {
          return;
        }
        if (refundStatus != null ||
            historySnapshot.exists ||
            actionSnapshot.exists) {
          throw const AdminServiceFailure(
            'A refund has already been initiated for this order.',
          );
        }
        if (data['orderStatus'] != 'Cancelled' ||
            data['paymentStatus'] != 'Paid' ||
            (data['paymentMethod'] != 'Cash on Pickup' &&
                data['paymentMethod'] != 'Cash on Delivery' &&
                data['paymentMethod'] != 'InstaPay QR') ||
            data['orderNumber'] != orderId ||
            data.containsKey('refundAmount') ||
            totalAmount is! int ||
            totalAmount <= 0) {
          throw const AdminServiceFailure(
            'Only fully paid, cancelled orders can be refunded.',
          );
        }

        transaction.update(order, {
          'refundStatus': orderRefundStatusValue(OrderRefundStatus.initiated),
          'refundAmount': totalAmount,
        });
        transaction.set(history, {
          'status': orderRefundStatusValue(OrderRefundStatus.initiated),
          'amount': totalAmount,
          'adminId': adminId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.set(
          action,
          _refundActionData(
            adminId: adminId,
            orderId: orderId,
            status: OrderRefundStatus.initiated,
            amount: totalAmount,
          ),
        );
      });
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Future<void> confirmRefundReturned({
    required String orderId,
    required String adminId,
  }) async {
    final order = _orders.doc(orderId);
    final initiatedHistory = order.collection('refundHistory').doc('initiated');
    final returnedHistory = order.collection('refundHistory').doc('returned');
    final initiatedAction = _actions.doc('refund-$orderId-initiated');
    final returnedAction = _actions.doc('refund-$orderId-returned');
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(order);
        final initiatedHistorySnapshot = await transaction.get(
          initiatedHistory,
        );
        final returnedHistorySnapshot = await transaction.get(returnedHistory);
        final initiatedActionSnapshot = await transaction.get(initiatedAction);
        final returnedActionSnapshot = await transaction.get(returnedAction);
        if (!snapshot.exists) {
          throw const AdminServiceFailure('This order no longer exists.');
        }
        final data = snapshot.data()!;
        final refundStatus = orderRefundStatusFromValue(data['refundStatus']);
        final amount = data['refundAmount'];
        if (refundStatus == OrderRefundStatus.returned &&
            initiatedHistorySnapshot.exists &&
            returnedHistorySnapshot.exists &&
            initiatedActionSnapshot.exists &&
            returnedActionSnapshot.exists &&
            _isMatchingRefundAction(
              initiatedActionSnapshot.data()!,
              orderId: orderId,
              status: OrderRefundStatus.initiated,
              amount: amount,
            ) &&
            _isMatchingRefundAction(
              returnedActionSnapshot.data()!,
              orderId: orderId,
              status: OrderRefundStatus.returned,
              amount: amount,
            ) &&
            _isMatchingRefundHistory(
              initiatedHistorySnapshot.data()!,
              status: OrderRefundStatus.initiated,
              amount: amount,
              adminId: initiatedActionSnapshot.data()!['adminId'],
            ) &&
            _isMatchingRefundHistory(
              returnedHistorySnapshot.data()!,
              status: OrderRefundStatus.returned,
              amount: amount,
              adminId: returnedActionSnapshot.data()!['adminId'],
            )) {
          return;
        }
        if (refundStatus != OrderRefundStatus.initiated ||
            !initiatedHistorySnapshot.exists ||
            !initiatedActionSnapshot.exists ||
            returnedHistorySnapshot.exists ||
            returnedActionSnapshot.exists ||
            data['orderStatus'] != 'Cancelled' ||
            data['paymentStatus'] != 'Paid' ||
            amount is! int ||
            amount <= 0 ||
            amount != data['totalAmount'] ||
            !_isMatchingRefundAction(
              initiatedActionSnapshot.data()!,
              orderId: orderId,
              status: OrderRefundStatus.initiated,
              amount: amount,
            ) ||
            !_isMatchingRefundHistory(
              initiatedHistorySnapshot.data()!,
              status: OrderRefundStatus.initiated,
              amount: amount,
              adminId: initiatedActionSnapshot.data()!['adminId'],
            )) {
          throw const AdminServiceFailure(
            'Only an initiated full refund can be recorded as returned.',
          );
        }

        transaction.update(order, {
          'refundStatus': orderRefundStatusValue(OrderRefundStatus.returned),
        });
        transaction.set(returnedHistory, {
          'status': orderRefundStatusValue(OrderRefundStatus.returned),
          'amount': amount,
          'adminId': adminId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.set(
          returnedAction,
          _refundActionData(
            adminId: adminId,
            orderId: orderId,
            status: OrderRefundStatus.returned,
            amount: amount,
          ),
        );
      });
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus expectedStatus,
    required OrderStatus nextStatus,
    required String adminId,
    String? verifiedQrReference,
  }) async {
    final order = _orders.doc(orderId);
    final history = order
        .collection('statusHistory')
        .doc(orderStatusKey(nextStatus));
    final action = _actions.doc(
      'status-$orderId-${orderStatusKey(nextStatus)}',
    );
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(order);
        if (!snapshot.exists) {
          throw const AdminServiceFailure('This order no longer exists.');
        }
        final data = snapshot.data()!;
        final currentStatus = _statusFromValue(data['orderStatus']);
        final historySnapshot = await transaction.get(history);
        final actionSnapshot = await transaction.get(action);
        if (currentStatus == nextStatus &&
            historySnapshot.exists &&
            actionSnapshot.exists &&
            _isMatchingStatusAction(
              actionSnapshot.data()!,
              historySnapshot.data()!,
              orderId: orderId,
              previousStatus: expectedStatus,
              nextStatus: nextStatus,
              verifiedQrReference: verifiedQrReference,
            )) {
          return;
        }
        if (currentStatus != expectedStatus) {
          throw const AdminServiceFailure(
            'This order status changed while you were viewing it. '
            'The order list is refreshing; reopen the order and try again.',
          );
        }
        final deliveryType = data['deliveryType'];
        if (deliveryType != 'pickup' && deliveryType != 'delivery') {
          throw const AdminServiceFailure(
            'This order has an invalid delivery type and cannot be updated.',
          );
        }
        final type = deliveryType == 'delivery'
            ? OrderDeliveryType.delivery
            : OrderDeliveryType.pickup;
        if (!canTransition(currentStatus, nextStatus, type)) {
          throw const AdminServiceFailure(
            'That status change is not allowed for this order.',
          );
        }

        final qrReference = data['qrReference'];
        if (nextStatus == OrderStatus.delivered) {
          if (qrReference is String && qrReference != verifiedQrReference) {
            throw const AdminServiceFailure(
              'Scan this order QR code before confirming handover.',
            );
          }
          if (qrReference == null && verifiedQrReference != null) {
            throw const AdminServiceFailure(
              'This legacy order does not have a verifiable QR reference.',
            );
          }
        }
        if (nextStatus != OrderStatus.delivered &&
            verifiedQrReference != null) {
          throw const AdminServiceFailure(
            'QR verification is only accepted for order completion.',
          );
        }
        if (historySnapshot.exists || actionSnapshot.exists) {
          throw const AdminServiceFailure(
            'This status update was already recorded. Refresh the order.',
          );
        }

        DocumentReference<Map<String, dynamic>>? reservation;
        DocumentReference<Map<String, dynamic>>? reservationEvent;
        DocumentReference<Map<String, dynamic>>? slot;
        Map<String, dynamic>? reservationData;
        final slotId = data['deliverySlotId'];
        if (slotId != null && slotId is! String) {
          throw const AdminServiceFailure(
            'This order has invalid delivery reservation data.',
          );
        }
        final event = switch ((currentStatus, nextStatus)) {
          (OrderStatus.preparing, OrderStatus.outForDelivery) => 'consumed',
          (OrderStatus.outForDelivery, OrderStatus.cancelled) =>
            'cancelled_after_dispatch',
          (_, OrderStatus.cancelled) => 'released',
          _ => null,
        };
        if (slotId is String && event != null) {
          reservation = _deliveryReservations.doc(orderId);
          final reservationSnapshot = await transaction.get(reservation);
          if (!reservationSnapshot.exists) {
            throw const AdminServiceFailure(
              'This delivery has no active capacity reservation.',
            );
          }
          reservationData = reservationSnapshot.data()!;
          if (reservationData['slotId'] != slotId ||
              reservationData['orderId'] != orderId) {
            throw const AdminServiceFailure(
              'This delivery reservation does not match the order.',
            );
          }
          final expectedReservationStatus =
              event == 'consumed' || event == 'released'
              ? 'Reserved'
              : 'Consumed';
          if (reservationData['status'] != expectedReservationStatus) {
            throw const AdminServiceFailure(
              'This delivery reservation has already changed.',
            );
          }
          if (event == 'released') {
            slot = _deliverySlots.doc(slotId);
            final slotSnapshot = await transaction.get(slot);
            final bookedCount = slotSnapshot.data()?['bookedCount'];
            if (!slotSnapshot.exists ||
                bookedCount is! int ||
                bookedCount < 1) {
              throw const AdminServiceFailure(
                'This delivery slot has inconsistent capacity data.',
              );
            }
          }
          reservationEvent = reservation.collection('history').doc(event);
          final eventSnapshot = await transaction.get(reservationEvent);
          if (eventSnapshot.exists) {
            throw const AdminServiceFailure(
              'This delivery schedule event was already recorded.',
            );
          }
        }

        final update = <String, Object>{
          'orderStatus': orderStatusValue(nextStatus),
          'statusUpdatedAt': FieldValue.serverTimestamp(),
        };
        if (nextStatus == OrderStatus.confirmed) {
          update['confirmedAt'] = FieldValue.serverTimestamp();
        }
        transaction.update(order, update);
        transaction.set(history, {
          'status': orderStatusValue(nextStatus),
          'previousStatus': orderStatusValue(currentStatus),
          'actionDescription':
              'Order status changed from ${orderStatusValue(currentStatus)} '
              'to ${orderStatusValue(nextStatus)}',
          'changedAt': FieldValue.serverTimestamp(),
          'changedBy': adminId,
        });
        final actionData =
            _actionData(
                adminId: adminId,
                action: 'order_status_changed',
                targetId: orderId,
              )
              ..['previousStatus'] = orderStatusValue(currentStatus)
              ..['status'] = orderStatusValue(nextStatus);
        if (verifiedQrReference != null) {
          actionData['verifiedQrReference'] = verifiedQrReference;
        }
        transaction.set(action, actionData);
        transaction.set(
          _notifications.doc(
            'order-$orderId-status-${orderStatusKey(nextStatus)}',
          ),
          {
            'userId': data['customerId'],
            'orderId': orderId,
            'title': 'Order status updated',
            'message':
                'Your AquaQueue order $orderId is now ${orderStatusValue(nextStatus).toLowerCase()}.',
            'type': 'order_status',
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
          },
        );
        if (reservation != null && reservationEvent != null && event != null) {
          final slotId = reservationData!['slotId'] as String;
          if (event == 'consumed') {
            transaction.update(reservation, {
              'status': 'Consumed',
              'consumedAt': FieldValue.serverTimestamp(),
            });
          } else if (event == 'released') {
            transaction.update(reservation, {
              'status': 'Released',
              'releasedAt': FieldValue.serverTimestamp(),
            });
            transaction.update(slot!, {
              'bookedCount': FieldValue.increment(-1),
            });
          }
          transaction.set(reservationEvent, {
            'event': event,
            'orderId': orderId,
            'slotId': slotId,
            'actorId': adminId,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } on AdminServiceFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Future<String> createProduct({
    required String adminId,
    required AdminProductInput product,
  }) async {
    _validateProduct(product);
    final reference = _products.doc();
    final actionReference = _actions.doc();
    final batch = _firestore.batch();
    batch.set(reference, {
      ..._productData(product),
      'lastAdminActionId': actionReference.id,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _addAction(
      batch,
      reference: actionReference,
      adminId: adminId,
      action: 'product_created',
      targetId: reference.id,
    );
    try {
      await batch.commit();
      return reference.id;
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  @override
  Future<void> updateProduct({
    required String adminId,
    required String productId,
    required AdminProductInput product,
  }) async {
    _validateProduct(product);
    final reference = _products.doc(productId);
    final actionReference = _actions.doc();
    final batch = _firestore.batch();
    batch.update(reference, {
      ..._productData(product),
      'lastAdminActionId': actionReference.id,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _addAction(
      batch,
      reference: actionReference,
      adminId: adminId,
      action: 'product_edited',
      targetId: productId,
    );
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw AdminServiceFailure(_friendlyFirestoreMessage(error.code));
    }
  }

  static void _validateProduct(AdminProductInput product) {
    final errors = AdminProductInput.validate(
      name: product.name,
      price: product.price.toString(),
      imageUrl: product.imageUrl,
    );
    if (errors.isNotEmpty) {
      throw AdminServiceFailure(errors.values.first);
    }
    if (product.description.trim().length > 2000) {
      throw const AdminServiceFailure(
        'Product descriptions must be 2000 characters or fewer.',
      );
    }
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

  static Map<String, dynamic> _productData(AdminProductInput product) => {
    'name': product.name.trim(),
    'description': product.description.trim(),
    'price': product.price,
    'category': product.category.name,
    'available': product.available,
    'imageUrl': product.imageUrl?.trim().isEmpty == true
        ? null
        : product.imageUrl?.trim(),
  };

  void _addAction(
    WriteBatch batch, {
    required DocumentReference<Map<String, dynamic>> reference,
    required String adminId,
    required String action,
    required String targetId,
  }) {
    batch.set(
      reference,
      _actionData(adminId: adminId, action: action, targetId: targetId),
    );
  }

  static Map<String, dynamic> _actionData({
    required String adminId,
    required String action,
    required String targetId,
  }) => {
    'adminId': adminId,
    'action': action,
    'targetId': targetId,
    'createdAt': FieldValue.serverTimestamp(),
  };

  static bool _isMatchingPaymentAction(
    Map<String, dynamic> action, {
    required String orderId,
    required Object? amount,
  }) =>
      action['action'] == 'payment_confirmed' &&
      action['targetId'] == orderId &&
      action['previousPaymentStatus'] == 'Unpaid' &&
      action['paymentStatus'] == 'Paid' &&
      action['amount'] == amount;

  static bool _isMatchingRefundAction(
    Map<String, dynamic> action, {
    required String orderId,
    required OrderRefundStatus status,
    required Object? amount,
  }) {
    final adminId = action['adminId'];
    return action['action'] ==
            switch (status) {
              OrderRefundStatus.initiated => 'refund_initiated',
              OrderRefundStatus.returned => 'refund_returned',
            } &&
        action['targetId'] == orderId &&
        action['refundStatus'] == orderRefundStatusValue(status) &&
        action['amount'] == amount &&
        adminId is String &&
        adminId.isNotEmpty &&
        action['createdAt'] is Timestamp &&
        (status == OrderRefundStatus.initiated ||
            action['previousRefundStatus'] ==
                orderRefundStatusValue(OrderRefundStatus.initiated));
  }

  static bool _isMatchingRefundHistory(
    Map<String, dynamic> history, {
    required OrderRefundStatus status,
    required Object? amount,
    required Object? adminId,
  }) {
    final historyAdminId = history['adminId'];
    return history['status'] == orderRefundStatusValue(status) &&
        history['amount'] == amount &&
        historyAdminId == adminId &&
        historyAdminId is String &&
        historyAdminId.isNotEmpty &&
        history['createdAt'] is Timestamp;
  }

  static Map<String, dynamic> _refundActionData({
    required String adminId,
    required String orderId,
    required OrderRefundStatus status,
    required int amount,
  }) => {
    ..._actionData(
      adminId: adminId,
      action: switch (status) {
        OrderRefundStatus.initiated => 'refund_initiated',
        OrderRefundStatus.returned => 'refund_returned',
      },
      targetId: orderId,
    ),
    'refundStatus': orderRefundStatusValue(status),
    if (status == OrderRefundStatus.returned)
      'previousRefundStatus': orderRefundStatusValue(
        OrderRefundStatus.initiated,
      ),
    'amount': amount,
  };

  static bool _isMatchingStatusAction(
    Map<String, dynamic> action,
    Map<String, dynamic> history, {
    required String orderId,
    required OrderStatus previousStatus,
    required OrderStatus nextStatus,
    required String? verifiedQrReference,
  }) =>
      action['action'] == 'order_status_changed' &&
      action['targetId'] == orderId &&
      action['previousStatus'] == orderStatusValue(previousStatus) &&
      action['status'] == orderStatusValue(nextStatus) &&
      action['verifiedQrReference'] == verifiedQrReference &&
      history['previousStatus'] == orderStatusValue(previousStatus) &&
      history['status'] == orderStatusValue(nextStatus);

  static String _stringOrEmpty(Object? value) => value is String ? value : '';

  static OrderStatus _statusFromValue(Object? value) => switch (value) {
    'Pending' => OrderStatus.pending,
    'Confirmed' => OrderStatus.confirmed,
    'Preparing' => OrderStatus.preparing,
    'Out for Delivery' => OrderStatus.outForDelivery,
    'Delivered' => OrderStatus.delivered,
    'Cancelled' => OrderStatus.cancelled,
    _ => throw const AdminServiceFailure(
      'This order has an invalid status and cannot be updated.',
    ),
  };

  static String _friendlyFirestoreMessage(String code) => switch (code) {
    'permission-denied' =>
      'This action is restricted to administrator accounts.',
    'unavailable' || 'deadline-exceeded' => 'The administrator service is temporarily unavailable. Try again shortly.',
    'not-found' => 'The selected record no longer exists.',
    _ => 'The administrator request could not be completed. Please try again.',
  };
}
