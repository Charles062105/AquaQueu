import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/widgets/app_empty_state.dart';
import 'package:aquaqueu/widgets/app_loading.dart';
import 'package:aquaqueu/admin/refund_history_entry.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/admin/admin_order.dart';
import 'package:aquaqueu/admin/admin_provider.dart';
import 'package:aquaqueu/widgets/order_location_map.dart';

class AdminOrdersScreen extends StatelessWidget {
  const AdminOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminProvider>(
      builder: (context, admin, _) {
        if (admin.isOrdersLoading && admin.orders.isEmpty) {
          return const AppLoadingIndicator.fullScreen(
            message: 'Loading customer orders...',
          );
        }
        if (admin.ordersError != null && admin.orders.isEmpty) {
          return AppErrorState(
            message: admin.ordersError!,
            onRetry: admin.retryOrders,
          );
        }
        final filtered = admin.filteredOrders;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.medium,
                AppSpacing.small,
                AppSpacing.medium,
                0,
              ),
              child: TextField(
                onChanged: admin.setSearchQuery,
                decoration: const InputDecoration(
                  labelText: 'Search orders',
                  hintText: 'Order number or customer name',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.medium,
                  vertical: AppSpacing.small,
                ),
                children: [
                  _statusChip(context, admin, 'All', null),
                  for (final status in OrderStatus.values)
                    _statusChip(context, admin, status.label, status),
                ],
              ),
            ),
            if (admin.ordersError != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.medium,
                ),
                child: Text(
                  admin.ordersError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: filtered.isEmpty
                  ? AppEmptyState(
                      title: admin.orders.isEmpty
                          ? 'No orders yet'
                          : 'No matching orders',
                      message: admin.orders.isEmpty
                          ? 'Customer orders will appear here.'
                          : 'Try another search or status filter.',
                      icon: Icons.receipt_long_outlined,
                    )
                  : RefreshIndicator(
                      onRefresh: admin.refreshDashboard,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(AppSpacing.medium),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.small),
                        itemBuilder: (context, index) {
                          final entry = filtered[index];
                          return _AdminOrderCard(
                            entry: entry,
                            onTap: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) => ChangeNotifierProvider.value(
                                value: admin,
                                child: _AdminOrderDetailsSheet(entry: entry),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _statusChip(
    BuildContext context,
    AdminProvider admin,
    String label,
    OrderStatus? status,
  ) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.small),
      child: ChoiceChip(
        label: Text(label),
        selected: admin.statusFilter == status,
        onSelected: (_) => admin.setStatusFilter(status),
      ),
    );
  }
}

class _AdminOrderCard extends StatelessWidget {
  const _AdminOrderCard({required this.entry, required this.onTap});

  final AdminOrder entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final order = entry.order;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.id,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  _OrderStatusBadge(label: order.status.label),
                ],
              ),
              const SizedBox(height: AppSpacing.small),
              Text(
                entry.customerName,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              Text(
                '${order.items.length} item(s) · '
                '${AppFormatters.date(order.date)}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.small),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${order.paymentStatus} · ${order.paymentMethod}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    AppFormatters.currency(order.total),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderStatusBadge extends StatelessWidget {
  const _OrderStatusBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
    );
  }
}

class _PaymentClaimRejectionDialog extends StatefulWidget {
  const _PaymentClaimRejectionDialog();

  @override
  State<_PaymentClaimRejectionDialog> createState() =>
      _PaymentClaimRejectionDialogState();
}

class _PaymentClaimRejectionDialogState
    extends State<_PaymentClaimRejectionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject payment claim?'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _noteController,
          autofocus: true,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Reason'),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Enter a reason for rejecting this payment.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(_noteController.text.trim());
            }
          },
          child: const Text('Reject payment'),
        ),
      ],
    );
  }
}

class _AdminOrderDetailsSheet extends StatelessWidget {
  const _AdminOrderDetailsSheet({required this.entry});

  final AdminOrder entry;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final currentEntry = admin.orders.cast<AdminOrder?>().firstWhere(
      (candidate) => candidate?.order.id == entry.order.id,
      orElse: () => null,
    );
    final orderEntry = currentEntry ?? entry;
    final order = orderEntry.order;

    return FractionallySizedBox(
      heightFactor: 0.92,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.medium),
        children: [
          Text(order.id, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.medium),
          _DetailLine(label: 'Customer', value: orderEntry.customerName),
          _DetailLine(label: 'Email', value: orderEntry.customerEmail),
          _DetailLine(label: 'Phone', value: orderEntry.customerPhone),
          const Divider(),
          Text('Items', style: Theme.of(context).textTheme.titleLarge),
          for (final item in order.items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.product.name),
              subtitle: Text('Quantity: ${item.quantity}'),
              trailing: Text(AppFormatters.currency(item.subtotal)),
            ),
          const Divider(),
          _DetailLine(
            label: 'Delivery type',
            value: order.isDelivery ? 'Home Delivery' : 'Pick Up',
          ),
          if (order.isDelivery && order.recipientName != null)
            _DetailLine(label: 'Recipient', value: order.recipientName!),
          if (order.isDelivery && order.contactNumber != null)
            _DetailLine(
              label: 'Recipient contact number',
              value: order.contactNumber!,
            ),
          if (order.deliveryAddress != null)
            _DetailLine(label: 'Address', value: order.deliveryAddress!),
          if (order.isDelivery && order.deliveryLocation != null) ...[
            const SizedBox(height: AppSpacing.small),
            Text('Pinned delivery location'),
            const SizedBox(height: AppSpacing.small),
            OrderLocationMap(
              location: order.deliveryLocation!,
              showOpenInMaps: true,
            ),
          ],
          if (order.preferredDate != null)
            _DetailLine(label: 'Preferred date', value: order.preferredDate!),
          if (order.preferredTime != null)
            _DetailLine(label: 'Preferred time', value: order.preferredTime!),
          _DetailLine(label: 'Order status', value: order.status.label),
          _DetailLine(label: 'Payment method', value: order.paymentMethod),
          _DetailLine(label: 'Payment status', value: order.paymentStatus),
          _DetailLine(
            label: 'Amount received',
            value: AppFormatters.currency(order.paidAmount),
          ),
          _DetailLine(
            label: 'Balance due',
            value: AppFormatters.currency(order.balanceDue),
          ),
          if (order.refundStatus != null)
            _DetailLine(
              label: 'Refund status',
              value: orderRefundStatusValue(order.refundStatus!),
            ),
          if (order.refundAmount != null)
            _DetailLine(
              label: 'Full refund amount',
              value: AppFormatters.currency(order.refundAmount!),
            ),
          _DetailLine(
            label: 'Subtotal',
            value: AppFormatters.currency(order.subtotal),
          ),
          _DetailLine(
            label: 'Delivery fee',
            value: AppFormatters.currency(order.deliveryFee),
          ),
          _DetailLine(
            label: 'Total',
            value: AppFormatters.currency(order.total),
          ),
          if (order.paidAt != null)
            _DetailLine(
              label: 'Payment confirmed',
              value: AppFormatters.dateTime(order.paidAt!),
            ),
          if (order.paymentMethod == 'InstaPay QR')
            _paymentClaims(context, admin, order),
          const Divider(),
          Text('Status history', style: Theme.of(context).textTheme.titleLarge),
          StreamBuilder<List<OrderStatusHistoryEntry>>(
            stream: admin.adminService.watchOrderStatusHistory(order.id),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
                  child: Text('Status history is temporarily unavailable.'),
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(AppSpacing.small),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.data!.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
                  child: Text('No status changes have been recorded.'),
                );
              }
              return Column(
                children: [
                  for (final entry in snapshot.data!)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        entry.previousStatus == null
                            ? entry.status.label
                            : '${entry.previousStatus!.label} → '
                                  '${entry.status.label}',
                      ),
                      subtitle: Text(
                        entry.actionDescription ??
                            'Changed by administrator ${entry.changedBy}',
                      ),
                      trailing: entry.changedAt == null
                          ? null
                          : Text(AppFormatters.dateTime(entry.changedAt!)),
                    ),
                ],
              );
            },
          ),
          const Divider(),
          Text('Refund history', style: Theme.of(context).textTheme.titleLarge),
          StreamBuilder<List<RefundHistoryEntry>>(
            stream: admin.adminService.watchRefundHistory(order.id),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
                  child: Text('Refund history is temporarily unavailable.'),
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(AppSpacing.small),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.data!.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
                  child: Text('No refund activity has been recorded.'),
                );
              }
              return Column(
                children: [
                  for (final entry in snapshot.data!)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(orderRefundStatusValue(entry.status)),
                      subtitle: Text(
                        'Recorded by administrator ${entry.adminId}',
                      ),
                      trailing: Text(
                        '${AppFormatters.currency(entry.amount)}\n'
                        '${AppFormatters.dateTime(entry.createdAt)}',
                        textAlign: TextAlign.end,
                      ),
                    ),
                ],
              );
            },
          ),
          if (order.status == OrderStatus.cancelled &&
              order.paymentStatus == 'Paid' &&
              order.refundStatus == null)
            OutlinedButton.icon(
              onPressed: admin.isActionInProgress
                  ? null
                  : () => _initiateRefund(context, admin, order),
              icon: const Icon(Icons.currency_exchange),
              label: Text(
                'Initiate full refund (${AppFormatters.currency(order.total)})',
              ),
            ),
          if (order.refundStatus == OrderRefundStatus.initiated)
            FilledButton.icon(
              onPressed: admin.isActionInProgress
                  ? null
                  : () => _confirmRefundReturned(context, admin, order),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Record cash returned'),
            ),
          if (admin.actionError != null) ...[
            const SizedBox(height: AppSpacing.small),
            Text(
              admin.actionError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          for (final nextStatus in _availableStatusActions(order))
            FilledButton.icon(
              onPressed: admin.isActionInProgress
                  ? null
                  : () => _changeStatus(context, admin, order, nextStatus),
              icon: Icon(_statusIcon(nextStatus)),
              label: Text(_statusActionLabel(nextStatus)),
            ),

          if ([
                'Cash on Pickup',
                'Cash on Delivery',
              ].contains(order.paymentMethod) &&
              order.paymentStatus == 'Unpaid' &&
              order.status != OrderStatus.cancelled)
            OutlinedButton.icon(
              onPressed: admin.isActionInProgress
                  ? null
                  : () => admin.confirmPayment(order.id),
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Confirm payment received'),
            ),
        ],
      ),
    );
  }

  Widget _paymentClaims(
    BuildContext context,
    AdminProvider admin,
    Order order,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Text(
          'QR payment submissions',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        StreamBuilder(
          stream: admin.adminService.watchPaymentClaims(order.id),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
                child: Text('Payment submissions could not be loaded.'),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(AppSpacing.small),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.data!.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.small),
                child: Text('No QR payment has been submitted.'),
              );
            }
            return Column(
              children: [
                for (final claim in snapshot.data!)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.small),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${AppFormatters.currency(claim.amount)} · ${claim.status}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.xSmall),
                          SelectableText(
                            'Transfer reference: ${claim.transferReference}',
                          ),
                          if (claim.reviewNote != null)
                            Text('Review note: ${claim.reviewNote}'),
                          if (claim.isPending) ...[
                            const SizedBox(height: AppSpacing.small),
                            if (order.status != OrderStatus.cancelled &&
                                claim.amount <= order.balanceDue)
                              FilledButton(
                                onPressed: admin.isActionInProgress
                                    ? null
                                    : () => _reviewPaymentClaim(
                                        context,
                                        admin,
                                        order,
                                        claim.id,
                                        approve: true,
                                      ),
                                child: const Text('Verify and apply payment'),
                              )
                            else
                              const Text(
                                'This order no longer has a payable balance; '
                                'reject the pending claim after reviewing it.',
                              ),
                            const SizedBox(height: AppSpacing.small),
                            Wrap(
                              spacing: AppSpacing.small,
                              children: [
                                OutlinedButton(
                                  onPressed: admin.isActionInProgress
                                      ? null
                                      : () => _reviewPaymentClaim(
                                          context,
                                          admin,
                                          order,
                                          claim.id,
                                          approve: false,
                                        ),
                                  child: const Text('Reject'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _reviewPaymentClaim(
    BuildContext context,
    AdminProvider admin,
    Order order,
    String claimId, {
    required bool approve,
  }) async {
    String? note;
    if (!approve) {
      note = await showDialog<String>(
        context: context,
        builder: (context) => const _PaymentClaimRejectionDialog(),
      );
      if (note == null || !context.mounted) return;
    }

    final success = await admin.reviewPaymentClaim(
      orderId: order.id,
      claimId: claimId,
      approve: approve,
      reviewNote: note,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? (approve
                    ? 'Payment verified and applied to the order.'
                    : 'Payment claim rejected.')
              : admin.actionError ?? 'The payment claim could not be reviewed.',
        ),
      ),
    );
  }

  Future<void> _initiateRefund(
    BuildContext context,
    AdminProvider admin,
    Order order,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Initiate full refund?'),
        content: Text(
          'This records a full refund of ${AppFormatters.currency(order.total)} '
          'for the paid, cancelled order. It does not record cash as returned.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Initiate refund'),
          ),
        ],
      ),
    );
    if (confirmed == true) await admin.initiateRefund(order.id);
  }

  Future<void> _confirmRefundReturned(
    BuildContext context,
    AdminProvider admin,
    Order order,
  ) async {
    final amount = order.refundAmount;
    if (amount == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record cash returned?'),
        content: Text(
          'Confirm that ${AppFormatters.currency(amount)} has actually been '
          'returned to the customer. This action is recorded in the refund '
          'history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Record returned'),
          ),
        ],
      ),
    );
    if (confirmed == true) await admin.confirmRefundReturned(order.id);
  }

  List<OrderStatus> _availableStatusActions(Order order) => allowedNextStatuses(
    order.status,
    order.isDelivery ? OrderDeliveryType.delivery : OrderDeliveryType.pickup,
  ).toList(growable: false);

  Future<void> _changeStatus(
    BuildContext context,
    AdminProvider admin,
    Order order,
    OrderStatus nextStatus,
  ) async {
    if (nextStatus == OrderStatus.cancelled ||
        nextStatus == OrderStatus.delivered) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            nextStatus == OrderStatus.cancelled
                ? 'Cancel this order?'
                : 'Mark this order as delivered?',
          ),
          content: Text(
            nextStatus == OrderStatus.cancelled
                ? 'This action is final and cannot be undone.'
                : 'Confirm that the customer has received this order.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                nextStatus == OrderStatus.cancelled
                    ? 'Cancel order'
                    : 'Mark delivered',
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    await admin.updateOrderStatus(
      orderId: order.id,
      expectedStatus: order.status,
      nextStatus: nextStatus,
    );
  }

  String _statusActionLabel(OrderStatus status) => switch (status) {
    OrderStatus.confirmed => 'Confirm order',
    OrderStatus.preparing => 'Mark as Preparing',
    OrderStatus.outForDelivery => 'Mark as Out for Delivery',
    OrderStatus.delivered => 'Mark as Delivered',
    OrderStatus.cancelled => 'Cancel order',
    OrderStatus.pending => 'Mark as Pending',
  };

  IconData _statusIcon(OrderStatus status) => switch (status) {
    OrderStatus.confirmed => Icons.check_circle_outline,
    OrderStatus.preparing => Icons.inventory_2_outlined,
    OrderStatus.outForDelivery => Icons.local_shipping_outlined,
    OrderStatus.delivered => Icons.done_all,
    OrderStatus.cancelled => Icons.cancel_outlined,
    OrderStatus.pending => Icons.pending_outlined,
  };
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xSmall),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 124,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
