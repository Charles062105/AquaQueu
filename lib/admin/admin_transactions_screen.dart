import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/widgets/app_empty_state.dart';
import 'package:aquaqueu/widgets/app_loading.dart';
import 'package:aquaqueu/admin/admin_order.dart';
import 'package:aquaqueu/admin/admin_provider.dart';

class AdminTransactionsScreen extends StatefulWidget {
  const AdminTransactionsScreen({super.key});

  @override
  State<AdminTransactionsScreen> createState() =>
      _AdminTransactionsScreenState();
}

class _AdminTransactionsScreenState extends State<AdminTransactionsScreen> {
  String _search = '';
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminProvider>(
      builder: (context, admin, _) {
        if (admin.isOrdersLoading && admin.orders.isEmpty) {
          return const AppLoadingIndicator.fullScreen(
            message: 'Loading transactions...',
          );
        }

        final entries = admin.orders.where((entry) {
          final order = entry.order;
          final matchesSearch =
              _search.isEmpty ||
              order.id.toLowerCase().contains(_search.toLowerCase()) ||
              entry.customerName.toLowerCase().contains(_search.toLowerCase());
          final matchesFilter =
              _filter == 'All' || order.paymentStatus == _filter;
          return matchesSearch && matchesFilter;
        }).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: TextField(
                onChanged: (value) => setState(() => _search = value.trim()),
                decoration: const InputDecoration(
                  labelText: 'Search transactions',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.medium,
              ),
              child: Row(
                children: [
                  for (final filter in const ['All', 'Paid', 'Unpaid'])
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.small),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: entries.isEmpty
                  ? const AppEmptyState(
                      title: 'No transactions',
                      message: 'Payment records for customer orders will appear here.',
                      icon: Icons.receipt_long_outlined,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.medium),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.small),
                      itemBuilder: (context, index) =>
                          _TransactionCard(entry: entries[index]),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.entry});

  final AdminOrder entry;

  @override
  Widget build(BuildContext context) {
    final order = entry.order;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text('Transaction ${order.id}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customer: ${entry.customerName}'),
                Text('Payment method: ${order.paymentMethod}'),
                Text('Payment status: ${order.paymentStatus}'),
                Text('Amount due: ${AppFormatters.currency(order.total)}'),
                Text(
                  'Amount received: ${order.paymentStatus == 'Paid' ? AppFormatters.currency(order.total) : AppFormatters.currency(0)}',
                ),
                Text('Transaction date: ${AppFormatters.date(order.date)}'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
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
                  Chip(
                    label: Text(order.paymentStatus),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xSmall),
              Text(entry.customerName),
              Text(order.paymentMethod),
              Text(AppFormatters.date(order.date)),
              const SizedBox(height: AppSpacing.small),
              Text(
                AppFormatters.currency(order.total),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
