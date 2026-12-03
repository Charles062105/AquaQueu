import 'order_item.dart';
import 'delivery_location.dart';

enum OrderStatus {
  pending,
  confirmed,
  preparing,
  outForDelivery,
  delivered,
  cancelled,
}

enum OrderDeliveryType { pickup, delivery }

enum OrderRefundStatus { initiated, returned }

String orderRefundStatusValue(OrderRefundStatus status) => switch (status) {
  OrderRefundStatus.initiated => 'Initiated',
  OrderRefundStatus.returned => 'Returned',
};

OrderRefundStatus? orderRefundStatusFromValue(Object? value) => switch (value) {
  null => null,
  'Initiated' => OrderRefundStatus.initiated,
  'Returned' => OrderRefundStatus.returned,
  _ => throw const FormatException('This order has an unknown refund status.'),
};

String orderStatusValue(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'Pending',
  OrderStatus.confirmed => 'Confirmed',
  OrderStatus.preparing => 'Preparing',
  OrderStatus.outForDelivery => 'Out for Delivery',
  OrderStatus.delivered => 'Delivered',
  OrderStatus.cancelled => 'Cancelled',
};

String orderStatusKey(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'pending',
  OrderStatus.confirmed => 'confirmed',
  OrderStatus.preparing => 'preparing',
  OrderStatus.outForDelivery => 'out_for_delivery',
  OrderStatus.delivered => 'delivered',
  OrderStatus.cancelled => 'cancelled',
};

List<OrderStatus> allowedNextStatuses(
  OrderStatus from,
  OrderDeliveryType deliveryType,
) => switch (from) {
  OrderStatus.pending => [OrderStatus.confirmed, OrderStatus.cancelled],
  OrderStatus.confirmed => [OrderStatus.preparing, OrderStatus.cancelled],
  OrderStatus.preparing => [
    if (deliveryType == OrderDeliveryType.delivery)
      OrderStatus.outForDelivery
    else
      OrderStatus.delivered,
    OrderStatus.cancelled,
  ],
  OrderStatus.outForDelivery =>
    deliveryType == OrderDeliveryType.delivery
        ? [OrderStatus.delivered, OrderStatus.cancelled]
        : const [],
  OrderStatus.delivered || OrderStatus.cancelled => const [],
};

bool canTransition(
  OrderStatus from,
  OrderStatus to,
  OrderDeliveryType deliveryType,
) => allowedNextStatuses(from, deliveryType).contains(to);

extension OrderStatusLabel on OrderStatus {
  String get label => switch (this) {
    OrderStatus.pending => 'Pending',
    OrderStatus.confirmed => 'Confirmed',
    OrderStatus.preparing => 'Preparing',
    OrderStatus.outForDelivery => 'Out for Delivery',
    OrderStatus.delivered => 'Delivered',
    OrderStatus.cancelled => 'Cancelled',
  };

  String get customerLabel => switch (this) {
    OrderStatus.pending => 'Pending',
    OrderStatus.confirmed => 'Confirmed',
    OrderStatus.preparing => 'Preparing',
    OrderStatus.outForDelivery => 'On Delivery',
    OrderStatus.delivered => 'Delivered',
    OrderStatus.cancelled => 'Cancelled',
  };

  String get customerDescription => switch (this) {
    OrderStatus.pending => 'Your order is waiting for confirmation.',
    OrderStatus.confirmed => 'Your order has been confirmed.',
    OrderStatus.preparing => 'Your order is being prepared.',
    OrderStatus.outForDelivery => 'Your order is currently on delivery.',
    OrderStatus.delivered => 'Your order has been delivered.',
    OrderStatus.cancelled => 'Your order has been cancelled.',
  };
}

class OrderStatusHistoryEntry {
  const OrderStatusHistoryEntry({
    required this.status,
    required this.changedBy,
    required this.changedAt,
    this.previousStatus,
    this.actionDescription,
  });

  final OrderStatus status;
  final String changedBy;
  final DateTime? changedAt;
  final OrderStatus? previousStatus;
  final String? actionDescription;
}

class Order {
  const Order({
    required this.id,
    required this.date,
    required this.items,
    required this.status,
    required this.isDelivery,
    required this.paymentMethod,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
    this.address,
    this.recipientName,
    this.contactNumber,
    this.deliveryDate,
    this.deliveryTime,
    this.paymentStatus = 'Payment due',
    this.deliveryLocation,
    this.deliverySlotId,
    this.qrReference,
    this.paidAt,
    this.paidAmount = 0,
    this.refundStatus,
    this.refundAmount,
  });

  final String id;
  final DateTime date;
  final List<OrderItem> items;
  final OrderStatus status;
  final bool isDelivery;
  final String paymentMethod;
  final String paymentStatus;
  final int subtotal;
  final int deliveryFee;
  final int total;
  final String? address;
  final String? recipientName;
  final String? contactNumber;
  final String? deliveryDate;
  final String? deliveryTime;
  final DeliveryLocation? deliveryLocation;
  final String? deliverySlotId;
  final String? qrReference;
  final DateTime? paidAt;
  final int paidAmount;
  final OrderRefundStatus? refundStatus;
  final int? refundAmount;

  int get balanceDue {
    final balance = total - paidAmount;
    return balance < 0 ? 0 : balance;
  }

  String? get deliveryAddress => address;
  String? get preferredDate => deliveryDate;
  String? get preferredTime => deliveryTime;

  String get productSummary {
    if (items.isEmpty) return 'No items';
    final first = items.first.product.name;
    final additionalCount = items.length - 1;
    return additionalCount > 0 ? '$first + $additionalCount more' : first;
  }
}
