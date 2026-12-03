import 'package:aquaqueu/models/order.dart';

class ScannedOrderSummary {
  const ScannedOrderSummary({
    required this.orderNumber,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.totalAmount,
    required this.paidAmount,
    required this.isDelivery,
    required this.items,
    required this.qrReference,
    this.refundStatus,
    this.refundAmount,
  });

  final String orderNumber;
  final OrderStatus status;
  final String paymentMethod;
  final String paymentStatus;
  final int totalAmount;
  final int paidAmount;
  final bool isDelivery;
  final List<String> items;
  final String qrReference;
  final OrderRefundStatus? refundStatus;
  final int? refundAmount;

  int get balanceDue => totalAmount - paidAmount;
}
