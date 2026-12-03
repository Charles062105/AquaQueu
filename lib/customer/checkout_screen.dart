import 'dart:async';

import 'package:flutter/material.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/widgets/app_button.dart';
import 'package:aquaqueu/widgets/app_empty_state.dart';
import 'package:aquaqueu/widgets/app_text_field.dart';
import 'package:aquaqueu/widgets/quantity_selector.dart';
import 'package:aquaqueu/models/cart_item.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/delivery_location.dart';
import 'package:aquaqueu/models/delivery_slot.dart';
import 'package:aquaqueu/services/order_service.dart';

import 'location_picker_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    required this.items,
    required this.customerId,
    required this.customerAddress,
    required this.orderService,
    required this.onQuantityChanged,
    required this.onRemoveItem,
    required this.onBrowseProducts,
    required this.onOrderPlaced,
    required this.onViewOrders,
    required this.onProductsChanged,
    super.key,
  });

  final List<CartItem> items;
  final String customerId;
  final String customerAddress;
  final OrderService orderService;
  final void Function(String productId, int quantity) onQuantityChanged;
  final ValueChanged<String> onRemoveItem;
  final VoidCallback onBrowseProducts;
  final ValueChanged<Order> onOrderPlaced;
  final VoidCallback onViewOrders;
  final VoidCallback onProductsChanged;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  late List<CartItem> _items;
  late final TextEditingController _recipientNameController;
  late final TextEditingController _contactNumberController;
  late final TextEditingController _addressController;
  bool _isDelivery = true;
  bool _payWithQr = true;
  DateTime? _preferredDate;
  DeliverySlot? _selectedSlot;
  List<DeliverySlot> _availableSlots = const [];
  StreamSubscription<List<DeliverySlot>>? _slotSubscription;
  bool _isLoadingSlots = false;
  String? _slotError;
  DeliveryLocation? _deliveryLocation;
  bool _isSubmitting = false;
  String? _orderId;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.items);
    _recipientNameController = TextEditingController();
    _contactNumberController = TextEditingController();
    _addressController = TextEditingController(text: widget.customerAddress);
  }

  @override
  void didUpdateWidget(covariant CheckoutScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customerId != widget.customerId ||
        oldWidget.orderService != widget.orderService ||
        !_sameCartContents(oldWidget.items, widget.items)) {
      _orderId = null;
    }
    _items = List.of(widget.items);
  }

  bool _sameCartContents(List<CartItem> first, List<CartItem> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      final firstItem = first[index];
      final secondItem = second[index];
      if (firstItem.product.id != secondItem.product.id ||
          firstItem.product.name != secondItem.product.name ||
          firstItem.product.price != secondItem.product.price ||
          firstItem.product.available != secondItem.product.available ||
          firstItem.quantity != secondItem.quantity) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _recipientNameController.dispose();
    _contactNumberController.dispose();
    _addressController.dispose();
    unawaited(_slotSubscription?.cancel());
    super.dispose();
  }

  int get _subtotal => _items.fold(0, (total, item) => total + item.subtotal);

  int get _deliveryFee => _isDelivery ? AppConstants.deliveryFee : 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cart and Checkout')),
        body: AppEmptyState(
          title: 'Your cart is empty.',
          message: 'Browse the water catalog to add products to your cart.',
          icon: Icons.shopping_cart_outlined,
          actionLabel: 'Browse products',
          onAction: widget.onBrowseProducts,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Cart and Checkout')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.mediumLarge,
              AppSpacing.small,
              AppSpacing.mediumLarge,
              AppSpacing.large,
            ),
            children: [
              Text('Order summary', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.smallMedium),
              for (final item in _items) ...[
                _OrderItemTile(
                  item: item,
                  onQuantityChanged: (quantity) =>
                      _changeQuantity(item.product.id, quantity),
                  onRemove: () => _removeItem(item.product.id),
                ),
                const SizedBox(height: AppSpacing.smallMedium),
              ],
              const SizedBox(height: AppSpacing.smallMedium),
              Text(
                'How would you like to receive it?',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.smallMedium),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.storefront_outlined),
                    label: Text('Pick Up'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.delivery_dining_outlined),
                    label: Text('Delivery'),
                  ),
                ],
                selected: {_isDelivery},
                onSelectionChanged: _isSubmitting
                    ? null
                    : (selection) {
                        setState(() {
                          _isDelivery = selection.first;
                          _orderId = null;
                        });
                      },
              ),
              const SizedBox(height: AppSpacing.medium),
              if (_isDelivery) ...[
                Text('Delivery information', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.smallMedium),
                AppTextField(
                  key: const ValueKey('recipient-name'),
                  label: 'Recipient Name *',
                  controller: _recipientNameController,
                  prefixIcon: Icons.person_outline,
                  validator: AppValidators.requiredField,
                  keyboardType: TextInputType.name,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    _orderId = null;
                    if (_submitError != null) {
                      setState(() => _submitError = null);
                    }
                  },
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: AppSpacing.smallMedium),
                AppTextField(
                  key: const ValueKey('contact-number'),
                  label: 'Contact Number *',
                  controller: _contactNumberController,
                  prefixIcon: Icons.phone_outlined,
                  validator: AppValidators.philippineContactNumber,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    _orderId = null;
                    if (_submitError != null) {
                      setState(() => _submitError = null);
                    }
                  },
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: AppSpacing.smallMedium),
                AppTextField(
                  key: const ValueKey('delivery-address'),
                  label: 'Delivery Address *',
                  controller: _addressController,
                  prefixIcon: Icons.location_on_outlined,
                  validator: AppValidators.requiredField,
                  keyboardType: TextInputType.streetAddress,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    _orderId = null;
                    if (_submitError != null) {
                      setState(() => _submitError = null);
                    }
                  },
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: AppSpacing.small),
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _selectDeliveryLocation,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    _deliveryLocation == null
                        ? 'Pin delivery location (optional)'
                        : 'Delivery location pinned',
                  ),
                ),
                const SizedBox(height: AppSpacing.smallMedium),
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _selectDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    _preferredDate == null
                        ? 'Choose preferred date'
                        : '${_preferredDate!.month}/${_preferredDate!.day}/${_preferredDate!.year}',
                  ),
                ),
                if (_preferredDate == null)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.smallMedium,
                      top: AppSpacing.xSmall,
                    ),
                    child: Text(
                      'Choose a preferred delivery date.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.small),
                _buildDeliverySlotPicker(theme),
                const SizedBox(height: AppSpacing.medium),
              ],
              Text('Payment method', style: theme.textTheme.titleLarge),
              SegmentedButton<bool>(
                segments: [
                  const ButtonSegment(
                    value: true,
                    icon: Icon(Icons.qr_code_2),
                    label: Text('InstaPay QR'),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(
                      _isDelivery ? 'Cash on Delivery' : 'Cash on Pickup',
                    ),
                  ),
                ],
                selected: {_payWithQr},
                onSelectionChanged: _isSubmitting
                    ? null
                    : (selection) => setState(() {
                        _payWithQr = selection.first;
                        _orderId = null;
                      }),
              ),
              if (_payWithQr)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.small),
                  child: Text(
                    'Pay by scanning AquaQueue’s InstaPay QR after placing your order. '
                    'Choose half or the full remaining balance; payment is pending '
                    'until an administrator verifies the transfer.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: AppSpacing.small),
              _PriceRow(label: 'Subtotal', amount: _subtotal),
              const SizedBox(height: AppSpacing.small),
              _PriceRow(label: 'Delivery fee', amount: _deliveryFee),
              const Divider(height: 24),
              _PriceRow(
                label: 'Total',
                amount: _subtotal + _deliveryFee,
                isTotal: true,
              ),
              const SizedBox(height: AppSpacing.medium),
              AppButton(
                label: 'Place Order',
                isLoading: _isSubmitting,
                onPressed: _submitOrder,
              ),
              if (_submitError != null) ...[
                const SizedBox(height: AppSpacing.small),
                Text(
                  _submitError!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.small),
              Text(
                _payWithQr
                    ? 'Your order will remain unpaid until the transfer is verified.'
                    : 'Pay in cash when your order is delivered or collected.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _changeQuantity(String productId, int quantity) {
    if (_isSubmitting) return;
    setState(() {
      _orderId = null;
      _items = [
        for (final item in _items)
          if (item.product.id == productId)
            CartItem(product: item.product, quantity: quantity)
          else
            item,
      ];
    });
    widget.onQuantityChanged(productId, quantity);
  }

  void _removeItem(String productId) {
    if (_isSubmitting) return;
    setState(() {
      _orderId = null;
      _items.removeWhere((item) => item.product.id == productId);
    });
    widget.onRemoveItem(productId);
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _preferredDate ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
    );
    if (selected != null && mounted) {
      setState(() {
        _preferredDate = selected;
        _selectedSlot = null;
        _orderId = null;
      });
      _watchAvailableDeliverySlots(selected);
    }
  }

  Widget _buildDeliverySlotPicker(ThemeData theme) {
    if (_preferredDate == null) {
      return Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.smallMedium,
          top: AppSpacing.xSmall,
        ),
        child: Text(
          'Choose a delivery date to see available times.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.secondaryText,
          ),
        ),
      );
    }
    if (_isLoadingSlots) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.small),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_slotError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _slotError!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          TextButton(
            onPressed: _isSubmitting
                ? null
                : () => _watchAvailableDeliverySlots(_preferredDate!),
            child: const Text('Retry loading delivery times'),
          ),
        ],
      );
    }
    if (_availableSlots.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.smallMedium,
          top: AppSpacing.xSmall,
        ),
        child: Text(
          'No delivery slots are available for this date.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.secondaryText,
          ),
        ),
      );
    }
    return InputDecorator(
      decoration: const InputDecoration(labelText: 'Available delivery time'),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const ValueKey('delivery-slot-selector'),
          isExpanded: true,
          value: _selectedSlot?.id,
          hint: const Text('Select a delivery time'),
          items: [
            for (final slot in _availableSlots)
              DropdownMenuItem(value: slot.id, child: Text(slot.time)),
          ],
          onChanged: _isSubmitting
              ? null
              : (slotId) {
                  DeliverySlot? selected;
                  for (final slot in _availableSlots) {
                    if (slot.id == slotId) {
                      selected = slot;
                      break;
                    }
                  }
                  if (selected != null) {
                    setState(() {
                      _selectedSlot = selected;
                      _orderId = null;
                      _submitError = null;
                    });
                  }
                },
        ),
      ),
    );
  }

  void _watchAvailableDeliverySlots(DateTime date) {
    unawaited(_slotSubscription?.cancel());
    setState(() {
      _availableSlots = const [];
      _isLoadingSlots = true;
      _slotError = null;
      _selectedSlot = null;
    });
    _slotSubscription = widget.orderService
        .watchAvailableDeliverySlots(DeliverySlot.dateKey(date))
        .listen(
          (slots) {
            if (!mounted) return;
            setState(() {
              _availableSlots = slots;
              _isLoadingSlots = false;
              if (_selectedSlot != null &&
                  !slots.any((slot) => slot.id == _selectedSlot!.id)) {
                _selectedSlot = null;
                _orderId = null;
              }
            });
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _isLoadingSlots = false;
              _slotError = OrderServiceFailure.friendlyMessage(error);
            });
          },
        );
  }

  Future<void> _selectDeliveryLocation() async {
    final location = await Navigator.of(context).push<DeliveryLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: _deliveryLocation,
          initialAddress: _addressController.text,
        ),
      ),
    );
    if (location != null && mounted) {
      setState(() {
        _deliveryLocation = location;
        _orderId = null;
      });
    }
  }

  Future<void> _submitOrder() async {
    if (_isSubmitting) return;
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;
    if (_items.isEmpty) {
      setState(() => _submitError = 'Add at least one product to your cart.');
      return;
    }
    if (_isDelivery && (_preferredDate == null || _selectedSlot == null)) {
      setState(() => _submitError = 'Select an available delivery slot.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    late final Order order;
    try {
      order = await widget.orderService.createOrder(
        orderId: _orderId ??= widget.orderService.generateOrderId(),
        customerId: widget.customerId,
        quantities: {for (final item in _items) item.product.id: item.quantity},
        displayedPrices: {
          for (final item in _items) item.product.id: item.product.price,
        },
        isDelivery: _isDelivery,
        paymentMethod: _payWithQr
            ? 'InstaPay QR'
            : (_isDelivery ? 'Cash on Delivery' : 'Cash on Pickup'),
        recipientName: _isDelivery
            ? _recipientNameController.text.trim()
            : null,
        contactNumber: _isDelivery
            ? _contactNumberController.text.trim()
            : null,
        deliveryAddress: _isDelivery ? _addressController.text.trim() : null,
        deliverySlotId: _isDelivery ? _selectedSlot!.id : null,
        deliveryLocation: _isDelivery ? _deliveryLocation : null,
      );
    } on OrderServiceFailure catch (error) {
      if (mounted) {
        setState(() => _submitError = error.message);
        if (error is OrderValidationFailure &&
            (error.message.contains('price') ||
                error.message.contains('available'))) {
          widget.onProductsChanged();
        }
      }
      return;
    } catch (error) {
      if (mounted) {
        setState(
          () => _submitError =
              'The order could not be confirmed. Your cart is unchanged. '
              'Check My Orders before retrying.',
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }

    if (!mounted) return;
    _orderId = null;
    widget.onOrderPlaced(order);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.check_circle_outline, color: AppColors.success),
        title: const Text('Order placed'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Order ${order.id} was submitted. You can view it in My Orders.',
              ),
              if (order.isDelivery) ...[
                const SizedBox(height: AppSpacing.smallMedium),
                Text('Recipient: ${order.recipientName}'),
                Text('Contact Number: ${order.contactNumber}'),
                Text('Address: ${order.address}'),
                if (order.deliveryDate != null)
                  Text('Scheduled date: ${order.deliveryDate}'),
                if (order.deliveryTime != null)
                  Text('Scheduled time: ${order.deliveryTime}'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              widget.onViewOrders();
            },
            child: const Text('View orders'),
          ),
        ],
      ),
    );
  }
}

class _OrderItemTile extends StatelessWidget {
  const _OrderItemTile({
    required this.item,
    required this.onQuantityChanged,
    required this.onRemove,
  });

  final CartItem item;
  final ValueChanged<int> onQuantityChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.smallMedium),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
      ),
      child: Row(
        children: [
          const Icon(Icons.water_drop_outlined, color: AppColors.primaryBlue),
          const SizedBox(width: AppSpacing.smallMedium),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '₱${item.subtotal}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                QuantitySelector(
                  quantity: item.quantity,
                  maximum: 99,
                  onChanged: onQuantityChanged,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove item',
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.amount,
    this.isTotal = false,
  });

  final String label;
  final int amount;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final style = isTotal
        ? Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: AppColors.darkBlue)
        : Theme.of(context).textTheme.bodyLarge;

    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text('₱$amount', style: style),
      ],
    );
  }
}
