import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/services/admin_service.dart';
import 'package:aquaqueu/admin/scanned_order_summary.dart';
import 'package:aquaqueu/admin/admin_provider.dart';

class AdminQrHandoverScreen extends StatefulWidget {
  const AdminQrHandoverScreen({super.key});

  @override
  State<AdminQrHandoverScreen> createState() => _AdminQrHandoverScreenState();
}

class _AdminQrHandoverScreenState extends State<AdminQrHandoverScreen> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String? _error;
  ScannedOrderSummary? _summary;
  bool _isLookingUp = false;
  bool _isCompleting = false;
  bool _showCamera = false;
  late final MobileScannerController _scannerController =
      MobileScannerController();

  @override
  void dispose() {
    _controller.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR handover')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.medium),
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  if (_showCamera)
                    SizedBox(
                      height: 220,
                      child: MobileScanner(
                        controller: _scannerController,
                        onDetect: (capture) {
                          final value = capture.barcodes.isEmpty
                              ? null
                              : capture.barcodes.first.rawValue;
                          if (value == null || value.isEmpty) return;
                          setState(() {
                            _showCamera = false;
                            _controller.text = value;
                          });
                          _scannerController.stop();
                          _lookup();
                        },
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.qr_code_scanner),
                    title: Text(
                      _showCamera ? 'Close camera' : 'Scan with camera',
                    ),
                    trailing: Icon(
                      _showCamera ? Icons.close : Icons.chevron_right,
                    ),
                    onTap: () async {
                      setState(() => _showCamera = !_showCamera);
                      if (_showCamera) {
                        await _scannerController.start();
                      } else {
                        await _scannerController.stop();
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.medium),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Enter the order reference shown by the customer.',
                    ),
                    const SizedBox(height: AppSpacing.small),
                    Form(
                      key: _formKey,
                      child: TextFormField(
                        controller: _controller,
                        textInputAction: TextInputAction.search,
                        onFieldSubmitted: (_) => _lookup(),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Enter an order reference.'
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Order reference',
                          prefixIcon: Icon(Icons.qr_code_2),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.small),
                    FilledButton.icon(
                      onPressed: _isLookingUp ? null : _lookup,
                      icon: const Icon(Icons.search),
                      label: const Text('Verify reference'),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.medium),
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  child: Text(_error!),
                ),
              ),
            ],
            if (_summary != null) ...[
              const SizedBox(height: AppSpacing.medium),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _summary!.orderNumber,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text('Status: ${_summary!.status.label}'),
                      Text('Payment: ${_summary!.paymentStatus}'),
                      Text('Method: ${_summary!.paymentMethod}'),
                      Text(
                        'Amount: ${AppFormatters.currency(_summary!.totalAmount)}',
                      ),
                      Text(
                        'Fulfillment: ${_summary!.isDelivery ? 'Delivery' : 'Pickup'}',
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text('Items: ${_summary!.items.join(', ')}'),
                      if (_summary!.status == OrderStatus.preparing ||
                          _summary!.status == OrderStatus.outForDelivery) ...[
                        const SizedBox(height: AppSpacing.medium),
                        FilledButton.icon(
                          onPressed: _isCompleting
                              ? null
                              : () => _completeHandover(),
                          icon: const Icon(Icons.task_alt),
                          label: Text(
                            _isCompleting
                                ? 'Completing...'
                                : 'Complete handover',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _completeHandover() async {
    final summary = _summary;
    if (summary == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Complete handover?'),
        content: Text(
          'Mark ${summary.orderNumber} as delivered and verify reference '
          '${summary.qrReference}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isCompleting = true);
    final success = await context.read<AdminProvider>().updateOrderStatus(
      orderId: summary.orderNumber,
      expectedStatus: summary.status,
      nextStatus: OrderStatus.delivered,
      verifiedQrReference: summary.qrReference,
    );
    if (!mounted) return;
    setState(() {
      _isCompleting = false;
      if (success) {
        _summary = null;
        _controller.clear();
        _error = 'Handover completed successfully.';
      }
    });
  }

  Future<void> _lookup() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLookingUp = true;
      _error = null;
      _summary = null;
    });
    try {
      final result = await context
          .read<AdminProvider>()
          .adminService
          .lookupOrderQrReference(_controller.text.trim());
      if (!mounted) return;
      setState(() {
        _summary = result;
        if (result == null) {
          _error = 'No matching order was found.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = AdminServiceFailure.friendlyMessage(error));
    } finally {
      if (mounted) setState(() => _isLookingUp = false);
    }
  }
}
