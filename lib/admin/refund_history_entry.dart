import 'package:aquaqueu/models/order.dart';

class RefundHistoryEntry {
  const RefundHistoryEntry({
    required this.status,
    required this.amount,
    required this.adminId,
    required this.createdAt,
  });

  final OrderRefundStatus status;
  final int amount;
  final String adminId;
  final DateTime createdAt;
}
