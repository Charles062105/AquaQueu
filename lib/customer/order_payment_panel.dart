import 'package:flutter/material.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/order_payment_claim.dart';
import 'package:aquaqueu/services/order_service.dart';

class OrderPaymentPanel extends StatefulWidget {
  const OrderPaymentPanel({
    required this.order,
    required this.customerId,
    required this.orderService,
    super.key,
  });

  final Order order;
  final String customerId;
  final OrderService orderService;

  @override
  State<OrderPaymentPanel> createState() => _OrderPaymentPanelState();
}

class _OrderPaymentPanelState extends State<OrderPaymentPanel> {
  bool _isSubmitting = false;
  String? _submitError;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    if (order.paymentMethod != 'InstaPay QR' ||
        order.status == OrderStatus.cancelled ||
        order.balanceDue == 0) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pay with InstaPay QR',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'Scan this AquaQueue QR with your banking or e-wallet app. '
              'This static QR does not include an amount; enter the amount '
              'shown below in your payment app.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            Center(
              child: Image.asset(
                'assets/payment/aquaqueue_instapay_qr.png',
                width: 240,
                height: 240,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Text(
                  'The payment QR could not be loaded. Contact AquaQueue before paying.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'Remaining balance: ${AppFormatters.currency(order.balanceDue)}',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (_submitError != null) ...[
              const SizedBox(height: AppSpacing.small),
              Text(
                _submitError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: AppSpacing.small),
            StreamBuilder<List<OrderPaymentClaim>>(
              stream: widget.orderService.watchPaymentClaims(order.id),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Payment records could not be loaded. Try again later.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
                final claims = snapshot.data ?? const <OrderPaymentClaim>[];
                final hasPendingClaim = claims.any((claim) => claim.isPending);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final claim in claims)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${AppFormatters.currency(claim.amount)} · ${claim.status}',
                        ),
                        subtitle: Text(
                          claim.status == 'Rejected' && claim.reviewNote != null
                              ? 'Reference: ${claim.transferReference}\n'
                                    'Review note: ${claim.reviewNote}'
                              : 'Transfer reference: ${claim.transferReference}',
                        ),
                        leading: Icon(
                          claim.status == 'Confirmed'
                              ? Icons.check_circle_outline
                              : claim.status == 'Rejected'
                              ? Icons.error_outline
                              : Icons.hourglass_top,
                        ),
                      ),
                    if (!snapshot.hasData)
                      const Center(child: CircularProgressIndicator())
                    else if (hasPendingClaim)
                      const Text(
                        'Your transfer is awaiting administrator verification.',
                      )
                    else if (!snapshot.hasError) ...[
                      const SizedBox(height: AppSpacing.small),
                      OutlinedButton.icon(
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitClaim((order.balanceDue + 1) ~/ 2),
                        icon: const Icon(Icons.pie_chart_outline),
                        label: Text(
                          'Pay half · ${AppFormatters.currency((order.balanceDue + 1) ~/ 2)}',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xSmall),
                      FilledButton.icon(
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitClaim(order.balanceDue),
                        icon: const Icon(Icons.payments_outlined),
                        label: Text(
                          'Pay full remaining balance · '
                          '${AppFormatters.currency(order.balanceDue)}',
                        ),
                      ),
                    ],
                    if (_isSubmitting) ...[
                      const SizedBox(height: AppSpacing.small),
                      const Center(child: CircularProgressIndicator()),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'After paying, submit the transfer reference. Your balance only '
              'changes after an administrator verifies the payment.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitClaim(int amount) async {
    final reference = await showDialog<String>(
      context: context,
      builder: (context) => _TransferReferenceDialog(amount: amount),
    );
    if (reference == null || !mounted) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      await widget.orderService.submitPaymentClaim(
        orderId: widget.order.id,
        customerId: widget.customerId,
        amount: amount,
        transferReference: reference,
      );
    } on OrderServiceFailure catch (error) {
      if (mounted) setState(() => _submitError = error.message);
    } catch (error) {
      if (mounted) {
        setState(
          () => _submitError = 'The payment could not be submitted. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}

class _TransferReferenceDialog extends StatefulWidget {
  const _TransferReferenceDialog({required this.amount});

  final int amount;

  @override
  State<_TransferReferenceDialog> createState() =>
      _TransferReferenceDialogState();
}

class _TransferReferenceDialogState extends State<_TransferReferenceDialog> {
  final _formKey = GlobalKey<FormState>();
  final _referenceController = TextEditingController();

  @override
  void dispose() {
    _referenceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter transfer reference'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Transfer exactly ${AppFormatters.currency(widget.amount)}.'),
            const SizedBox(height: AppSpacing.small),
            TextFormField(
              controller: _referenceController,
              autofocus: true,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Bank / e-wallet reference number',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter the transfer reference.'
                  : null,
            ),
          ],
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
              Navigator.of(context).pop(_referenceController.text.trim());
            }
          },
          child: const Text('Submit for review'),
        ),
      ],
    );
  }
}
