class OrderPaymentClaim {
  const OrderPaymentClaim({
    required this.id,
    required this.customerId,
    required this.amount,
    required this.transferReference,
    required this.status,
    required this.createdAt,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewNote,
  });

  final String id;
  final String customerId;
  final int amount;
  final String transferReference;
  final String status;
  final DateTime? createdAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? reviewNote;

  bool get isPending => status == 'Pending';
}
