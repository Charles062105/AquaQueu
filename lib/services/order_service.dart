import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/delivery_location.dart';
import 'package:aquaqueu/models/delivery_slot.dart';
import 'package:aquaqueu/models/order_payment_claim.dart';

abstract interface class OrderService {
  String generateOrderId();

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
  });

  Stream<List<DeliverySlot>> watchAvailableDeliverySlots(String date);

  Stream<List<Order>> watchMyOrders(String customerId);

  Future<List<Order>> getMyOrders(String customerId);

  Stream<Order> watchOrder(String orderId);

  Stream<List<OrderStatusHistoryEntry>> watchStatusHistory(String orderId);

  Stream<List<OrderPaymentClaim>> watchPaymentClaims(String orderId);

  Future<void> submitPaymentClaim({
    required String orderId,
    required String customerId,
    required int amount,
    required String transferReference,
  });
}

class OrderServiceFailure implements Exception {
  const OrderServiceFailure(this.message);

  final String message;

  static String friendlyMessage(Object error) {
    if (error is OrderServiceFailure) return error.message;
    return 'Orders could not be loaded. Check your connection and try again.';
  }

  @override
  String toString() => message;
}

class OrderValidationFailure extends OrderServiceFailure {
  const OrderValidationFailure(super.message);
}
