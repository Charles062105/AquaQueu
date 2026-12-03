import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/widgets/app_loading.dart';
import 'package:aquaqueu/widgets/status_chip.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/order_qr_reference.dart';
import 'package:aquaqueu/services/order_service.dart';
import 'package:aquaqueu/widgets/order_location_map.dart';
import 'package:aquaqueu/customer/order_payment_panel.dart';
import 'package:aquaqueu/customer/order_status_timeline.dart';

class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({
    required this.order,
    required this.orderService,
    this.customerId,
    super.key,
  });

  final Order order;
  final OrderService orderService;
  final String? customerId;

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  late Stream<Order> _orderStream;
  late Stream<List<OrderStatusHistoryEntry>> _historyStream;

  @override
  void initState() {
    super.initState();
    _createStreams();
  }

  void _createStreams() {
    _orderStream = widget.orderService.watchOrder(widget.order.id);
    _historyStream = widget.orderService.watchStatusHistory(widget.order.id);
  }

  void _retry() {
    setState(_createStreams);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: SafeArea(
        child: StreamBuilder<Order>(
          stream: _orderStream,
          builder: (context, orderSnapshot) {
            if (orderSnapshot.hasError) {
              return AppErrorState(
                message:
                    'Your order could not be refreshed. Check your '
                    'connection and try again.',
                onRetry: _retry,
              );
            }
            final order = orderSnapshot.data ?? widget.order;
            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.mediumLarge,
                AppSpacing.small,
                AppSpacing.mediumLarge,
                AppSpacing.large,
              ),
              children: [
                Text(order.id, style: theme.textTheme.headlineSmall),
                Text(
                  'Order reference',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.xSmall),
                Text(
                  AppFormatters.date(order.date),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.medium),
                Text(
                  order.isDelivery ? 'Delivery Status' : 'Order Status',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xSmall),
                StatusChip(
                  label: order.status.customerLabel,
                  color: order.status == OrderStatus.cancelled
                      ? AppColors.error
                      : order.status == OrderStatus.delivered
                      ? AppColors.success
                      : AppColors.primaryBlue,
                ),
                const SizedBox(height: AppSpacing.xSmall),
                Text(order.status.customerDescription),
                const SizedBox(height: AppSpacing.medium),
                StreamBuilder<List<OrderStatusHistoryEntry>>(
                  stream: _historyStream,
                  initialData: const [],
                  builder: (context, historySnapshot) {
                    if (historySnapshot.hasError) {
                      return const Text(
                        'Status history is temporarily unavailable.',
                      );
                    }
                    return OrderStatusTimeline(
                      order: order,
                      history: historySnapshot.data ?? const [],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.medium),
                Text('Items', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.smallMedium),
                for (final item in order.items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.lightBlue,
                      child: Icon(
                        Icons.water_drop_outlined,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    title: Text(item.product.name),
                    subtitle: Text('Quantity: ${item.quantity}'),
                    trailing: Text(AppFormatters.currency(item.subtotal)),
                  ),
                const Divider(height: 28),
                _DetailRow(
                  label: 'Delivery type',
                  value: order.isDelivery
                      ? 'Home Delivery'
                      : 'Pick Up at Station',
                ),
                if (order.isDelivery) ...[
                  const SizedBox(height: AppSpacing.smallMedium),
                  Text(
                    'Delivery Information',
                    style: theme.textTheme.titleLarge,
                  ),
                  if (order.recipientName != null)
                    _DetailRow(label: 'Recipient', value: order.recipientName!),
                  if (order.contactNumber != null)
                    _DetailRow(
                      label: 'Contact Number',
                      value: order.contactNumber!,
                    ),
                  if (order.address != null)
                    _DetailRow(
                      label: 'Delivery address',
                      value: order.address!,
                    ),
                  if (order.deliveryLocation != null) ...[
                    const SizedBox(height: AppSpacing.small),
                    Text(
                      'Pinned delivery address',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.small),
                    OrderLocationMap(location: order.deliveryLocation!),
                  ],
                ],
                if (order.deliveryDate != null)
                  _DetailRow(
                    label: 'Preferred delivery date',
                    value: order.deliveryDate!,
                  ),
                if (order.deliveryTime != null)
                  _DetailRow(
                    label: 'Preferred delivery time',
                    value: order.deliveryTime!,
                  ),
                _DetailRow(label: 'Payment method', value: order.paymentMethod),
                _DetailRow(label: 'Payment status', value: order.paymentStatus),
                _DetailRow(
                  label: 'Amount received',
                  value: AppFormatters.currency(order.paidAmount),
                ),
                _DetailRow(
                  label: 'Balance due',
                  value: AppFormatters.currency(order.balanceDue),
                ),
                if (widget.customerId != null &&
                    order.paymentMethod == 'InstaPay QR' &&
                    order.status != OrderStatus.cancelled &&
                    order.balanceDue > 0) ...[
                  const SizedBox(height: AppSpacing.medium),
                  OrderPaymentPanel(
                    order: order,
                    customerId: widget.customerId!,
                    orderService: widget.orderService,
                  ),
                ],
                const Divider(height: 20),
                _DetailRow(
                  label: 'Subtotal',
                  value: AppFormatters.currency(order.subtotal),
                ),
                _DetailRow(
                  label: 'Delivery charge',
                  value: AppFormatters.currency(order.deliveryFee),
                ),
                _DetailRow(
                  label: 'Total amount',
                  value: AppFormatters.currency(order.total),
                  emphasized: true,
                ),
                const SizedBox(height: AppSpacing.medium),
                _OrderQrCard(
                  order: order,
                  visible:
                      orderSnapshot.hasData &&
                      orderSnapshot.connectionState == ConnectionState.active,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OrderQrCard extends StatelessWidget {
  const _OrderQrCard({required this.order, required this.visible});

  final Order order;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final reference = order.qrReference;
    if (reference == null || !OrderQrReference.isValidToken(reference)) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.medium),
          child: Text('QR code is not available for this order.'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          children: [
            Text(
              'Order QR code',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            QrImageView(
              key: ValueKey('order-qr-code-${order.id}'),
              data: OrderQrReference.payloadFor(reference),
              size: 220,
              backgroundColor: Colors.white,
              semanticsLabel: 'QR code for ${order.id}',
            ),
            const SizedBox(height: AppSpacing.small),
            Text('Order reference: ${order.id}'),
            const SizedBox(height: AppSpacing.xSmall),
            Text(
              'This code contains a private order reference only.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style = emphasized
        ? Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: AppColors.darkBlue)
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.small),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: AppSpacing.medium),
          Flexible(
            child: Text(value, textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}
