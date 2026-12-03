import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/delivery_slot.dart';
import 'package:aquaqueu/services/admin_service.dart';
import 'package:aquaqueu/admin/admin_provider.dart';

class AdminDeliverySlotsScreen extends StatefulWidget {
  const AdminDeliverySlotsScreen({super.key});

  @override
  State<AdminDeliverySlotsScreen> createState() =>
      _AdminDeliverySlotsScreenState();
}

class _AdminDeliverySlotsScreenState extends State<AdminDeliverySlotsScreen> {
  Stream<List<DeliverySlot>>? _slotsStream;
  AdminService? _service;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final service = context.read<AdminProvider>().adminService;
    if (!identical(service, _service)) {
      _service = service;
      _slotsStream = service.watchDeliverySlots();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminProvider>(
      builder: (context, admin, _) => StreamBuilder<List<DeliverySlot>>(
        stream: _slotsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError && !snapshot.hasData) {
            return _SlotErrorState(
              message: AdminServiceFailure.friendlyMessage(snapshot.error!),
              onRetry: () => setState(
                () => _slotsStream = admin.adminService.watchDeliverySlots(),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final slots = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async {
              setState(
                () => _slotsStream = admin.adminService.watchDeliverySlots(),
              );
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.medium),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: admin.isActionInProgress
                        ? null
                        : () => _createSlot(context, admin),
                    icon: const Icon(Icons.add),
                    label: const Text('Add delivery slot'),
                  ),
                ),
                const SizedBox(height: AppSpacing.small),
                const Text(
                  'Each delivery order uses one capacity place. A cancellation '
                  'before dispatch releases it; after dispatch, it remains used.',
                ),
                if (admin.actionError != null) ...[
                  const SizedBox(height: AppSpacing.small),
                  Text(
                    admin.actionError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.medium),
                if (slots.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Icon(Icons.event_busy_outlined, size: 40),
                        SizedBox(height: AppSpacing.small),
                        Text('No future delivery slots are configured.'),
                      ],
                    ),
                  )
                else
                  for (final slot in slots) ...[
                    Card(
                      child: ListTile(
                        leading: Icon(
                          slot.isOpen
                              ? Icons.schedule
                              : Icons.event_busy_outlined,
                        ),
                        title: Text('${slot.date} · ${slot.time}'),
                        subtitle: Text(
                          '${slot.bookedCount} of ${slot.capacity} places booked'
                          '${slot.isOpen ? '' : ' · Closed'}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Edit delivery slot',
                          onPressed: admin.isActionInProgress
                              ? null
                              : () => _editSlot(context, admin, slot),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.small),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _createSlot(BuildContext context, AdminProvider admin) async {
    final details = await showDialog<_NewSlotDetails>(
      context: context,
      builder: (_) => const _CreateDeliverySlotDialog(),
    );
    if (details == null || !context.mounted) return;
    final success = await admin.createDeliverySlot(
      startsAt: details.startsAt,
      capacity: details.capacity,
    );
    if (success && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Delivery slot created.')));
    }
  }

  Future<void> _editSlot(
    BuildContext context,
    AdminProvider admin,
    DeliverySlot slot,
  ) async {
    final details = await showDialog<_SlotSettings>(
      context: context,
      builder: (_) => _EditDeliverySlotDialog(slot: slot),
    );
    if (details == null || !context.mounted) return;
    await admin.updateDeliverySlot(
      slotId: slot.id,
      capacity: details.capacity,
      isOpen: details.isOpen,
    );
  }
}

class _SlotErrorState extends StatelessWidget {
  const _SlotErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.medium),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _CreateDeliverySlotDialog extends StatefulWidget {
  const _CreateDeliverySlotDialog();

  @override
  State<_CreateDeliverySlotDialog> createState() =>
      _CreateDeliverySlotDialogState();
}

class _CreateDeliverySlotDialogState extends State<_CreateDeliverySlotDialog> {
  late DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 10, minute: 0);
  final _capacityController = TextEditingController(text: '10');
  String? _error;

  @override
  void dispose() {
    _capacityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add delivery slot'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          onPressed: _selectDate,
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(DeliverySlot.dateKey(_date)),
        ),
        OutlinedButton.icon(
          onPressed: _selectTime,
          icon: const Icon(Icons.schedule_outlined),
          label: Text(_time.format(context)),
        ),
        TextField(
          controller: _capacityController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Order capacity'),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.small),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Create slot')),
    ],
  );

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _selectTime() async {
    final time = await showTimePicker(context: context, initialTime: _time);
    if (time != null && mounted) setState(() => _time = time);
  }

  void _save() {
    final capacity = int.tryParse(_capacityController.text.trim());
    final startsAt = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    );
    if (capacity == null || capacity < 1) {
      setState(() => _error = 'Enter a capacity of at least one order.');
      return;
    }
    if (!startsAt.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a delivery time in the future.');
      return;
    }
    Navigator.pop(
      context,
      _NewSlotDetails(startsAt: startsAt, capacity: capacity),
    );
  }
}

class _EditDeliverySlotDialog extends StatefulWidget {
  const _EditDeliverySlotDialog({required this.slot});

  final DeliverySlot slot;

  @override
  State<_EditDeliverySlotDialog> createState() =>
      _EditDeliverySlotDialogState();
}

class _EditDeliverySlotDialogState extends State<_EditDeliverySlotDialog> {
  late final _capacityController = TextEditingController(
    text: widget.slot.capacity.toString(),
  );
  late bool _isOpen = widget.slot.isOpen;
  String? _error;

  @override
  void dispose() {
    _capacityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit delivery slot'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${widget.slot.date} · ${widget.slot.time}'),
        Text(
          '${widget.slot.bookedCount} places are currently booked. '
          'Capacity cannot be reduced below this count.',
        ),
        TextField(
          controller: _capacityController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Order capacity'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Accept new bookings'),
          value: _isOpen,
          onChanged: (value) => setState(() => _isOpen = value),
        ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save changes')),
    ],
  );

  void _save() {
    final capacity = int.tryParse(_capacityController.text.trim());
    if (capacity == null ||
        capacity < widget.slot.bookedCount ||
        capacity < 1) {
      setState(
        () => _error =
            'Capacity must be at least ${widget.slot.bookedCount} booked orders.',
      );
      return;
    }
    Navigator.pop(context, _SlotSettings(capacity: capacity, isOpen: _isOpen));
  }
}

class _NewSlotDetails {
  const _NewSlotDetails({required this.startsAt, required this.capacity});

  final DateTime startsAt;
  final int capacity;
}

class _SlotSettings {
  const _SlotSettings({required this.capacity, required this.isOpen});

  final int capacity;
  final bool isOpen;
}
