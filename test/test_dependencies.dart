import 'dart:async';

import 'package:aquaqueu/app.dart';
import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/admin/admin_dashboard_stats.dart';
import 'package:aquaqueu/admin/admin_order.dart';
import 'package:aquaqueu/admin/scanned_order_summary.dart';
import 'package:aquaqueu/admin/admin_product_input.dart';
import 'package:aquaqueu/admin/refund_history_entry.dart';
import 'package:aquaqueu/models/app_user.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/order_payment_claim.dart';
import 'package:aquaqueu/models/delivery_location.dart';
import 'package:aquaqueu/models/delivery_slot.dart';
import 'package:aquaqueu/models/order_item.dart';
import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/services/auth_service.dart';
import 'package:aquaqueu/services/admin_service.dart';
import 'package:aquaqueu/services/mock/mock_products.dart';
import 'package:aquaqueu/services/order_service.dart';
import 'package:aquaqueu/services/product_service.dart';
import 'package:aquaqueu/services/user_service.dart';

AquaQueueApp createTestApp({
  String? loginFailureMessage,
  String? registrationProfileFailure,
  String? passwordResetFailureMessage,
  FakeOrderService? orderService,
  FakeAdminService? adminService,
  FakeProductService? productService,
  FakeUserService? fakeUserService,
  FakeAuthService? fakeAuthService,
  bool loginAsAdmin = false,
  String? profileRole,
}) {
  final userService = fakeUserService ?? FakeUserService();
  final authService = fakeAuthService ?? FakeAuthService(userService)
    ..loginFailureMessage = loginFailureMessage
    ..registrationProfileFailure = registrationProfileFailure
    ..passwordResetFailureMessage = passwordResetFailureMessage
    ..loginRole = profileRole ?? (loginAsAdmin ? 'admin' : 'customer');
  return AquaQueueApp(
    authService: authService,
    userService: userService,
    productService: productService ?? FakeProductService(),
    orderService: orderService ?? FakeOrderService(),
    adminService: adminService ?? FakeAdminService(),
  );
}

class FakeUserService implements UserService {
  final Map<String, AppUser> profiles = {};
  final Set<String> missingProfiles = {};
  final StreamController<AppUser> _profileChanges =
      StreamController<AppUser>.broadcast();
  String? profileCreationFailure;

  @override
  Future<void> createCustomerProfile({
    required String uid,
    required String email,
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final failure = profileCreationFailure;
    if (failure != null) throw UserServiceFailure(failure);
    if (profiles.containsKey(uid)) {
      throw const UserServiceFailure(
        'A profile already exists for this account. Reload your profile.',
      );
    }
    missingProfiles.remove(uid);
    profiles[uid] = AppUser(
      uid: uid,
      fullName: fullName,
      email: email,
      phoneNumber: phoneNumber,
      address: address,
      role: 'customer',
    );
  }

  @override
  Future<AppUser> getProfile(String uid) async {
    if (missingProfiles.contains(uid)) {
      throw const UserProfileMissingFailure(
        'Your customer profile could not be found.',
      );
    }
    return profiles.putIfAbsent(
      uid,
      () => AppUser(
        uid: uid,
        fullName: 'Alex Santos',
        email: 'alex@example.com',
        phoneNumber: '09171234567',
        address: '24 Sample Street',
        role: 'customer',
      ),
    );
  }

  @override
  Stream<AppUser> watchProfile(String uid) async* {
    yield await getProfile(uid);
    await for (final profile in _profileChanges.stream) {
      if (profile.uid == uid) yield profile;
    }
  }

  void updateRole(String uid, String role) {
    final profile = profiles[uid];
    if (profile == null) throw StateError('No fake profile exists for $uid.');
    final updated = profile.copyWith(role: role);
    profiles[uid] = updated;
    _profileChanges.add(updated);
  }

  @override
  Future<void> updateProfile({
    required String uid,
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final existing = await getProfile(uid);
    profiles[uid] = existing.copyWith(
      fullName: fullName,
      phoneNumber: phoneNumber,
      address: address,
    );
  }
}

class FakeAuthService implements AuthService {
  FakeAuthService(this.userService);

  final FakeUserService userService;
  final StreamController<AuthIdentity?> _changes =
      StreamController<AuthIdentity?>.broadcast();
  AuthIdentity? _currentUser;
  String? loginFailureMessage;
  String? registrationProfileFailure;
  String? passwordResetFailureMessage;
  String? lastPasswordResetEmail;
  String loginRole = 'customer';
  bool googleSignInCancelled = false;

  @override
  AuthIdentity? get currentUser => _currentUser;

  @override
  Stream<AuthIdentity?> get authStateChanges => _changes.stream;

  @override
  Future<void> login({required String email, required String password}) async {
    final failureMessage = loginFailureMessage;
    if (failureMessage != null) throw AuthFailure(failureMessage);
    _currentUser = AuthIdentity(uid: 'test-user', email: email);
    userService.profiles.putIfAbsent(
      _currentUser!.uid,
      () => AppUser(
        uid: _currentUser!.uid,
        fullName: 'Alex Santos',
        email: email,
        phoneNumber: '09171234567',
        address: '24 Sample Street',
        role: loginRole,
      ),
    );
    _changes.add(_currentUser);
  }

  @override
  Future<bool> signInWithGoogle() async {
    if (googleSignInCancelled) return false;
    final failureMessage = loginFailureMessage;
    if (failureMessage != null) throw AuthFailure(failureMessage);
    _currentUser = const AuthIdentity(
      uid: 'google-user',
      email: 'googleuser@example.com',
    );
    userService.profiles.putIfAbsent(
      _currentUser!.uid,
      () => AppUser(
        uid: _currentUser!.uid,
        fullName: 'Google User',
        email: 'googleuser@example.com',
        phoneNumber: '09171234567',
        address: '24 Google Street',
        role: loginRole,
      ),
    );
    _changes.add(_currentUser);
    return true;
  }

  @override
  Future<void> register({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String address,
    required String password,
  }) async {
    _currentUser = AuthIdentity(uid: 'test-user', email: email);
    userService.profileCreationFailure = registrationProfileFailure;
    if (registrationProfileFailure != null) {
      userService.missingProfiles.add(_currentUser!.uid);
    }
    _changes.add(_currentUser);
    try {
      await userService.createCustomerProfile(
        uid: _currentUser!.uid,
        fullName: fullName,
        email: email,
        phoneNumber: phoneNumber,
        address: address,
      );
    } on UserServiceFailure catch (error) {
      throw AuthFailure(
        'Your account was created, but its profile could not be saved. '
        'Sign in and complete your profile to continue. ${error.message}',
        accountCreated: true,
      );
    } finally {
      userService.profileCreationFailure = null;
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (passwordResetFailureMessage case final message?) {
      throw AuthFailure(message);
    }
    lastPasswordResetEmail = email.trim();
  }

  @override
  Future<void> logout() async {
    _currentUser = null;
    _changes.add(null);
  }
}

class FakeProductService implements ProductService {
  FakeProductService({
    this.products = MockProducts.all,
    this.delay = Duration.zero,
    this.error,
  });

  final List<Product> products;
  final Duration delay;
  Object? error;

  @override
  Future<List<Product>> getProducts() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (error != null) throw error!;
    return products;
  }
}

class FakeOrderService implements OrderService {
  FakeOrderService({
    this.products = MockProducts.all,
    this.delay = Duration.zero,
  });

  List<Product> products;
  final Duration delay;
  final Map<String, Order> _ordersById = {};
  final StreamController<List<Order>> _changes =
      StreamController<List<Order>>.broadcast();
  final Map<String, List<OrderStatusHistoryEntry>> _historyByOrderId = {};
  final Map<String, List<OrderPaymentClaim>> _paymentClaimsByOrderId = {};
  final StreamController<String> _paymentClaimChanges =
      StreamController<String>.broadcast();
  final Map<String, DeliverySlot> _slotsById = {};
  final StreamController<String> _historyChanges =
      StreamController<String>.broadcast();
  int createOrderCalls = 0;
  final List<String> submittedOrderIds = [];
  String? failureMessage;
  Object? unexpectedFailure;
  Object? postCommitFailure;

  List<Order> get orders => List.unmodifiable(
    _ordersById.values.toList()
      ..sort((first, second) => second.date.compareTo(first.date)),
  );

  @override
  String generateOrderId() =>
      'AQ-TEST-${(_ordersById.length + 1).toString().padLeft(4, '0')}';

  @override
  Future<Order> createOrder({
    required String orderId,
    required String customerId,
    required Map<String, int> quantities,
    required Map<String, int> displayedPrices,
    required bool isDelivery,
    String? paymentMethod,
    required String? recipientName,
    required String? contactNumber,
    required String? deliveryAddress,
    required String? deliverySlotId,
    DeliveryLocation? deliveryLocation,
  }) async {
    createOrderCalls++;
    submittedOrderIds.add(orderId);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final oldOrder = _ordersById[orderId];
    if (oldOrder != null) return oldOrder;
    if (unexpectedFailure != null) throw unexpectedFailure!;
    if (failureMessage != null) {
      throw OrderServiceFailure(failureMessage!);
    }
    if (quantities.isEmpty) {
      throw const OrderValidationFailure('Your cart is empty.');
    }
    if (quantities.length > 3 ||
        quantities.values.any((quantity) => quantity < 1 || quantity > 99)) {
      throw const OrderValidationFailure('Invalid product quantity.');
    }
    final deliverySlot = isDelivery ? _slotsById[deliverySlotId] : null;
    if (isDelivery &&
        (recipientName == null ||
            recipientName.trim().isEmpty ||
            contactNumber == null ||
            AppValidators.philippineContactNumber(contactNumber) != null ||
            deliveryAddress == null ||
            deliveryAddress.trim().isEmpty ||
            deliverySlot == null)) {
      throw const OrderValidationFailure(
        'Enter delivery information and select an available delivery slot.',
      );
    }
    if (!isDelivery &&
        (recipientName != null ||
            contactNumber != null ||
            deliveryLocation != null)) {
      throw const OrderValidationFailure(
        'Pickup orders cannot include delivery information.',
      );
    }

    final orderItems = <OrderItem>[];
    var subtotal = 0;
    for (final entry in quantities.entries) {
      final matches = products.where((product) => product.id == entry.key);
      if (matches.isEmpty || !matches.first.available) {
        throw const OrderValidationFailure(
          'A product in your cart is no longer available.',
        );
      }
      final product = matches.first;
      if (displayedPrices[entry.key] != product.price) {
        throw OrderValidationFailure(
          'The price of ${product.name} has changed. Review the updated cart.',
        );
      }
      orderItems.add(OrderItem(product: product, quantity: entry.value));
      subtotal += product.price * entry.value;
    }
    final fee = isDelivery ? AppConstants.deliveryFee : 0;
    final order = Order(
      id: orderId,
      date: DateTime.now(),
      items: orderItems,
      status: OrderStatus.pending,
      isDelivery: isDelivery,
      paymentMethod:
          paymentMethod ?? (isDelivery ? 'Cash on Delivery' : 'Cash on Pickup'),
      paymentStatus: 'Unpaid',
      subtotal: subtotal,
      deliveryFee: fee,
      total: subtotal + fee,
      address: isDelivery ? deliveryAddress?.trim() : null,
      recipientName: isDelivery ? recipientName?.trim() : null,
      contactNumber: isDelivery ? contactNumber?.trim() : null,
      deliveryDate: isDelivery ? deliverySlot!.date : null,
      deliveryTime: isDelivery ? deliverySlot!.time : null,
      deliveryLocation: isDelivery ? deliveryLocation : null,
      deliverySlotId: deliverySlotId,
    );
    _ordersById[orderId] = order;
    _changes.add(orders);
    final failure = postCommitFailure;
    if (failure != null) {
      postCommitFailure = null;
      throw failure;
    }
    return order;
  }

  @override
  Stream<List<DeliverySlot>> watchAvailableDeliverySlots(String date) async* {
    final slot = DeliverySlot(
      id: DeliverySlot.documentId(date, '10:00'),
      date: date,
      time: '10:00',
      capacity: 10,
      bookedCount: 0,
      isOpen: true,
    );
    _slotsById[slot.id] = slot;
    yield [slot];
  }

  @override
  Stream<List<Order>> watchMyOrders(String customerId) async* {
    yield orders;
    yield* _changes.stream;
  }

  @override
  Future<List<Order>> getMyOrders(String customerId) async => orders;

  @override
  Stream<Order> watchOrder(String orderId) async* {
    final existing = _ordersById[orderId];
    if (existing != null) yield existing;
    await for (final changedOrders in _changes.stream) {
      for (final order in changedOrders) {
        if (order.id == orderId) yield order;
      }
    }
  }

  @override
  Stream<List<OrderStatusHistoryEntry>> watchStatusHistory(
    String orderId,
  ) async* {
    yield List.unmodifiable(_historyByOrderId[orderId] ?? const []);
    await for (final changedOrderId in _historyChanges.stream) {
      if (changedOrderId == orderId) {
        yield List.unmodifiable(_historyByOrderId[orderId] ?? const []);
      }
    }
  }

  @override
  Stream<List<OrderPaymentClaim>> watchPaymentClaims(String orderId) async* {
    yield List.unmodifiable(_paymentClaimsByOrderId[orderId] ?? const []);
    await for (final changedOrderId in _paymentClaimChanges.stream) {
      if (changedOrderId == orderId) {
        yield List.unmodifiable(_paymentClaimsByOrderId[orderId] ?? const []);
      }
    }
  }

  @override
  Future<void> submitPaymentClaim({
    required String orderId,
    required String customerId,
    required int amount,
    required String transferReference,
  }) async {
    final order = _ordersById[orderId];
    if (order == null || amount <= 0 || amount > order.balanceDue) {
      throw const OrderValidationFailure('Invalid payment amount.');
    }
    final claims = _paymentClaimsByOrderId.putIfAbsent(orderId, () => []);
    claims.add(
      OrderPaymentClaim(
        id: 'claim-${claims.length + 1}',
        customerId: customerId,
        amount: amount,
        transferReference: transferReference,
        status: 'Pending',
        createdAt: DateTime.now(),
      ),
    );
    _paymentClaimChanges.add(orderId);
  }

  void setOrderForTest(Order order) {
    _ordersById[order.id] = order;
    _changes.add(orders);
  }

  void setStatusHistoryForTest(
    String orderId,
    List<OrderStatusHistoryEntry> history,
  ) {
    _historyByOrderId[orderId] = List.unmodifiable(history);
    _historyChanges.add(orderId);
  }
}

class FakeAdminService implements AdminService {
  final List<AdminOrder> orders = [];
  final List<String> recordedActions = [];
  final List<String?> verifiedQrReferences = [];
  final StreamController<List<AdminOrder>> _changes =
      StreamController<List<AdminOrder>>.broadcast();
  Object? failure;
  Object? statusUpdateFailure;
  AdminDashboardStats? dashboardStats;
  ScannedOrderSummary? qrLookupResult;
  Future<ScannedOrderSummary?> Function(String reference)? qrLookup;
  final List<String> qrLookupReferences = [];
  final List<DeliverySlot> deliverySlots = [];
  final StreamController<List<DeliverySlot>> _deliverySlotChanges =
      StreamController<List<DeliverySlot>>.broadcast();

  @override
  Future<AdminDashboardStats> getDashboardStats() async {
    if (failure != null) throw failure!;
    return dashboardStats ??
        AdminDashboardStats.fromOrders(orders.map((entry) => entry.order));
  }

  @override
  Stream<List<AdminOrder>> watchOrders() async* {
    yield List.unmodifiable(orders);
    yield* _changes.stream;
  }

  @override
  Stream<List<DeliverySlot>> watchDeliverySlots() async* {
    yield List.unmodifiable(deliverySlots);
    yield* _deliverySlotChanges.stream;
  }

  @override
  Future<String> createDeliverySlot({
    required DateTime startsAt,
    required int capacity,
    required String adminId,
  }) async {
    final date = DeliverySlot.dateKey(startsAt);
    final time = DeliverySlot.timeKeyFor(startsAt.hour, startsAt.minute);
    final id = DeliverySlot.documentId(date, time);
    if (deliverySlots.any((slot) => slot.id == id)) {
      throw const AdminServiceFailure(
        'A delivery slot already exists at that date and time.',
      );
    }
    deliverySlots.add(
      DeliverySlot(
        id: id,
        date: date,
        time: time,
        capacity: capacity,
        bookedCount: 0,
        isOpen: true,
      ),
    );
    recordedActions.add('delivery_slot_created:$adminId:$id');
    _deliverySlotChanges.add(List.unmodifiable(deliverySlots));
    return id;
  }

  @override
  Future<void> updateDeliverySlot({
    required String slotId,
    required int capacity,
    required bool isOpen,
    required String adminId,
  }) async {
    final index = deliverySlots.indexWhere((slot) => slot.id == slotId);
    if (index < 0) {
      throw const AdminServiceFailure('This delivery slot no longer exists.');
    }
    final current = deliverySlots[index];
    if (capacity < current.bookedCount || capacity < 1) {
      throw const AdminServiceFailure(
        'Capacity cannot be lower than the number of booked deliveries.',
      );
    }
    deliverySlots[index] = DeliverySlot(
      id: current.id,
      date: current.date,
      time: current.time,
      capacity: capacity,
      bookedCount: current.bookedCount,
      isOpen: isOpen,
    );
    recordedActions.add('delivery_slot_updated:$adminId:$slotId');
    _deliverySlotChanges.add(List.unmodifiable(deliverySlots));
  }

  @override
  Future<ScannedOrderSummary?> lookupOrderQrReference(String reference) async {
    qrLookupReferences.add(reference);
    return qrLookup?.call(reference) ?? qrLookupResult;
  }

  @override
  Stream<List<OrderStatusHistoryEntry>> watchOrderStatusHistory(
    String orderId,
  ) async* {
    yield const [];
  }

  @override
  Stream<List<OrderPaymentClaim>> watchPaymentClaims(String orderId) async* {
    yield const [];
  }

  @override
  Future<void> reviewPaymentClaim({
    required String orderId,
    required String claimId,
    required String adminId,
    required bool approve,
    String? reviewNote,
  }) async {
    recordedActions.add(
      'payment_claim_${approve ? 'confirmed' : 'rejected'}:$adminId:$orderId:$claimId',
    );
  }

  @override
  Stream<List<RefundHistoryEntry>> watchRefundHistory(String orderId) async* {
    yield const [];
  }

  @override
  Future<void> confirmPayment({
    required String orderId,
    required String adminId,
  }) async {
    recordedActions.add('payment_confirmed:$adminId:$orderId');
  }

  @override
  Future<void> initiateRefund({
    required String orderId,
    required String adminId,
  }) async {
    recordedActions.add('refund_initiated:$adminId:$orderId');
  }

  @override
  Future<void> confirmRefundReturned({
    required String orderId,
    required String adminId,
  }) async {
    recordedActions.add('refund_returned:$adminId:$orderId');
  }

  @override
  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus expectedStatus,
    required OrderStatus nextStatus,
    required String adminId,
    String? verifiedQrReference,
  }) async {
    if (statusUpdateFailure != null) throw statusUpdateFailure!;
    verifiedQrReferences.add(verifiedQrReference);
    final index = orders.indexWhere((entry) => entry.order.id == orderId);
    if (index < 0 || orders[index].order.status != expectedStatus) {
      throw const AdminServiceFailure(
        'This order status changed while you were viewing it.',
      );
    }
    final entry = orders[index];
    final current = entry.order;
    orders[index] = AdminOrder(
      order: Order(
        id: current.id,
        date: current.date,
        items: current.items,
        status: nextStatus,
        isDelivery: current.isDelivery,
        paymentMethod: current.paymentMethod,
        paymentStatus: current.paymentStatus,
        subtotal: current.subtotal,
        deliveryFee: current.deliveryFee,
        total: current.total,
        address: current.address,
        deliveryDate: current.deliveryDate,
        deliveryTime: current.deliveryTime,
        deliverySlotId: current.deliverySlotId,
        qrReference: current.qrReference,
        paidAt: current.paidAt,
        paidAmount: current.paidAmount,
      ),
      customerId: entry.customerId,
      customerName: entry.customerName,
      customerEmail: entry.customerEmail,
      customerPhone: entry.customerPhone,
    );
    recordedActions.add(
      'order_status_changed:$adminId:$orderId:${nextStatus.label}',
    );
    _changes.add(List.unmodifiable(orders));
  }

  @override
  Future<String> createProduct({
    required String adminId,
    required AdminProductInput product,
  }) async {
    recordedActions.add('product_created:$adminId');
    return 'new-product';
  }

  @override
  Future<void> updateProduct({
    required String adminId,
    required String productId,
    required AdminProductInput product,
  }) async {
    recordedActions.add('product_edited:$adminId:$productId');
  }
}
