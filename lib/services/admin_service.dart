import 'package:aquaqueu/admin/admin_dashboard_stats.dart';
import 'package:aquaqueu/admin/admin_order.dart';
import 'package:aquaqueu/admin/admin_product_input.dart';
import 'package:aquaqueu/admin/refund_history_entry.dart';
import 'package:aquaqueu/admin/scanned_order_summary.dart';
import 'package:aquaqueu/models/delivery_slot.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/order_payment_claim.dart';

abstract interface class AdminService {
  Future<AdminDashboardStats> getDashboardStats();

  Stream<List<AdminOrder>> watchOrders();

  Stream<List<DeliverySlot>> watchDeliverySlots();

  Future<String> createDeliverySlot({
    required DateTime startsAt,
    required int capacity,
    required String adminId,
  });

  Future<void> updateDeliverySlot({
    required String slotId,
    required int capacity,
    required bool isOpen,
    required String adminId,
  });

  Stream<List<OrderStatusHistoryEntry>> watchOrderStatusHistory(String orderId);

  Stream<List<OrderPaymentClaim>> watchPaymentClaims(String orderId);

  Future<void> reviewPaymentClaim({
    required String orderId,
    required String claimId,
    required String adminId,
    required bool approve,
    String? reviewNote,
  });

  Stream<List<RefundHistoryEntry>> watchRefundHistory(String orderId);

  Future<ScannedOrderSummary?> lookupOrderQrReference(String reference);

  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus expectedStatus,
    required OrderStatus nextStatus,
    required String adminId,
    String? verifiedQrReference,
  });

  Future<void> confirmPayment({
    required String orderId,
    required String adminId,
  });

  Future<void> initiateRefund({
    required String orderId,
    required String adminId,
  });

  Future<void> confirmRefundReturned({
    required String orderId,
    required String adminId,
  });

  Future<String> createProduct({
    required String adminId,
    required AdminProductInput product,
  });

  Future<void> updateProduct({
    required String adminId,
    required String productId,
    required AdminProductInput product,
  });
}

class AdminServiceFailure implements Exception {
  const AdminServiceFailure(this.message);

  final String message;

  static String friendlyMessage(Object error) {
    if (error is AdminServiceFailure) return error.message;
    return 'The administrator service could not complete this request.';
  }

  @override
  String toString() => message;
}
