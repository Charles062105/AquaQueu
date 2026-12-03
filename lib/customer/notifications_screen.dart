import 'package:flutter/material.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/widgets/app_empty_state.dart';
import 'package:aquaqueu/models/order.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    required this.orders,
    required this.onViewOrder,
    super.key,
  });

  final List<Order> orders;
  final ValueChanged<Order> onViewOrder;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Set<String> _readIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final notifications = [
      for (final order in widget.orders) _OrderNotification(order: order),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: notifications.isEmpty
                ? null
                : () => setState(
                    () => _readIds
                      ..clear()
                      ..addAll(notifications.map((item) => item.order.id)),
                  ),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: notifications.isEmpty
          ? const AppEmptyState(
              title: 'No notifications',
              message:
                  'Order confirmations and status updates will appear here.',
              icon: Icons.notifications_none_rounded,
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.medium),
              itemCount: notifications.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppSpacing.small),
              itemBuilder: (context, index) {
                final notification = notifications[index];
                final isRead = _readIds.contains(notification.order.id);
                return Card(
                  color: isRead
                      ? null
                      : Theme.of(context).colorScheme.primaryContainer,
                  child: ListTile(
                    onTap: () {
                      setState(() => _readIds.add(notification.order.id));
                      widget.onViewOrder(notification.order);
                    },
                    leading: Icon(
                      isRead
                          ? Icons.notifications_none_rounded
                          : Icons.notifications_active_rounded,
                    ),
                    title: Text(notification.title),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(notification.message),
                        const SizedBox(height: 4),
                        Text(
                          AppFormatters.date(notification.order.date),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                );
              },
            ),
    );
  }
}

class _OrderNotification {
  const _OrderNotification({required this.order});

  final Order order;

  String get title => switch (order.status) {
    OrderStatus.cancelled => 'Order cancelled',
    OrderStatus.delivered => 'Order delivered',
    OrderStatus.pending => 'Order received',
    _ => 'Order update',
  };

  String get message =>
      '${order.id} is ${order.status.label.toLowerCase()}. '
      'Total: ${AppFormatters.currency(order.total)}';
}
