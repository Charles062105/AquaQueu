import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/app.dart';
import 'package:aquaqueu/admin/admin_shell.dart';
import 'package:aquaqueu/admin/admin_dashboard_screen.dart';
import 'package:aquaqueu/admin/admin_order.dart';
import 'package:aquaqueu/admin/admin_dashboard_stats.dart';
import 'package:aquaqueu/customer/customer_shell.dart';
import 'package:aquaqueu/customer/order_details_screen.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/customer/product_catalog_screen.dart';
import 'package:aquaqueu/customer/product_provider.dart';
import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/services/mock/mock_products.dart';
import 'package:aquaqueu/services/admin_service.dart';
import 'package:aquaqueu/services/product_service.dart';
import 'package:aquaqueu/services/user_service.dart';
import 'package:aquaqueu/auth/auth_provider.dart';

import 'test_dependencies.dart';

Widget _catalogScreen(ProductService service) {
  return ChangeNotifierProvider(
    create: (_) => ProductProvider(service),
    child: MaterialApp(
      home: Scaffold(
        body: ProductCatalogScreen(
          cart: const {},
          onViewProduct: (_) {},
          onAddProduct: (_) {},
        ),
      ),
    ),
  );
}

Future<void> _openHome(
  WidgetTester tester, {
  FakeOrderService? orderService,
  FakeAdminService? adminService,
  FakeProductService? productService,
  FakeUserService? userService,
  bool loginAsAdmin = false,
}) async {
  await tester.pumpWidget(
    createTestApp(
      orderService: orderService,
      adminService: adminService,
      productService: productService,
      fakeUserService: userService,
      loginAsAdmin: loginAsAdmin,
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).at(0), 'alex@example.com');
  await tester.enterText(find.byType(TextFormField).at(1), 'password123');
  await tester.tap(find.text('Log In'));
  await tester.pumpAndSettle();
}

Future<void> _enterCheckoutField(
  WidgetTester tester,
  String fieldKey,
  String value,
) async {
  final field = find.byKey(ValueKey(fieldKey));
  await _scrollToCheckoutField(tester, fieldKey);
  await tester.enterText(
    find.descendant(of: field, matching: find.byType(TextFormField)),
    value,
  );
  tester.binding.focusManager.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _scrollToCheckoutField(
  WidgetTester tester,
  String fieldKey, {
  bool scrollUp = false,
}) async {
  final field = find.byKey(ValueKey(fieldKey));
  final list = find.byType(ListView).last;
  for (var attempt = 0; attempt < 8; attempt++) {
    if (field.evaluate().isNotEmpty) {
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      return;
    }
    await tester.drag(list, Offset(0, scrollUp ? 300 : -300));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
}

Future<void> _openCheckout(
  WidgetTester tester, {
  FakeOrderService? orderService,
  String productName = '5-Gallon Purified Water',
}) async {
  await _openHome(tester, orderService: orderService);
  await tester.tap(find.text('Products').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(productName).first);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('Continue to Checkout'),
    250,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(find.text('Continue to Checkout'));
  await tester.pumpAndSettle();
}

Future<void> _scrollCurrentPageDown(WidgetTester tester) async {
  final orderButton = find.text('Place Order');
  for (var attempt = 0; attempt < 4; attempt++) {
    if (orderButton.evaluate().isNotEmpty) {
      await tester.ensureVisible(orderButton);
      await tester.pumpAndSettle();
      return;
    }
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('admin role routes to the administrator dashboard', (
    WidgetTester tester,
  ) async {
    await _openHome(tester, loginAsAdmin: true);

    expect(find.byType(AdminShell), findsOneWidget);
    expect(find.byType(AdminDashboardScreen), findsOneWidget);
    expect(find.byType(CustomerShell), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delivery checkout rejects an invalid Philippine number', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService();
    await _openCheckout(tester, orderService: service);
    await _enterCheckoutField(tester, 'recipient-name', 'Test Recipient');
    await _enterCheckoutField(tester, 'contact-number', '12345');
    await _enterCheckoutField(tester, 'delivery-address', '24 Delivery Street');
    await _scrollCurrentPageDown(tester);
    await tester.ensureVisible(find.text('Place Order'));
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();
    await _scrollToCheckoutField(tester, 'contact-number', scrollUp: true);

    expect(
      find.text('Enter a valid Philippine contact number.'),
      findsOneWidget,
    );
    expect(service.createOrderCalls, 0);
    expect(find.text('Cart (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin access is removed when the profile role is revoked', (
    WidgetTester tester,
  ) async {
    final userService = FakeUserService();
    await _openHome(tester, userService: userService, loginAsAdmin: true);
    expect(find.byType(AdminShell), findsOneWidget);

    userService.updateRole('test-user', 'customer');
    await tester.pumpAndSettle();

    expect(find.byType(AdminShell), findsNothing);
    expect(find.byType(CustomerShell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('administrators can create and edit delivery slots', (
    WidgetTester tester,
  ) async {
    final service = FakeAdminService();
    await _openHome(tester, adminService: service, loginAsAdmin: true);
    await tester.tap(find.text('Delivery slots').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add delivery slot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create slot'));
    await tester.pumpAndSettle();

    expect(service.deliverySlots, hasLength(1));
    expect(find.text('0 of 10 places booked'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit delivery slot'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('Accept new bookings'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(service.deliverySlots.single.capacity, 12);
    expect(service.deliverySlots.single.isOpen, isFalse);
    expect(find.text('0 of 12 places booked · Closed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'admin dashboard shows customer and product counts without orders',
    (WidgetTester tester) async {
      final service = FakeAdminService()
        ..dashboardStats = const AdminDashboardStats(
          registeredCustomers: 12,
          totalProducts: 9,
          availableProducts: 6,
          unavailableProducts: 3,
          totalOrders: 0,
          pendingOrders: 0,
          confirmedOrders: 0,
          completedOrders: 0,
          totalRecordedSales: 0,
        );
      await _openHome(tester, loginAsAdmin: true, adminService: service);

      expect(find.text('Registered customers'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Total products'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('Available products'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(find.text('Unavailable products'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No orders to summarize yet'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No orders to summarize yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('admin product search and availability filter work', (
    WidgetTester tester,
  ) async {
    await _openHome(tester, loginAsAdmin: true);
    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('admin-product-search')),
      '5-Gallon',
    );
    expect(find.text('5-Gallon Purified Water'), findsOneWidget);
    expect(find.text('5-Gallon Mineral Water'), findsOneWidget);
    expect(find.text('1-Gallon Purified Water'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('admin-product-search')),
      '',
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('1-Gallon Mineral Water'), findsOneWidget);
    expect(find.text('5-Gallon Purified Water'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'admin can add and edit products and confirm availability changes',
    (WidgetTester tester) async {
      final service = FakeAdminService();
      await _openHome(tester, loginAsAdmin: true, adminService: service);
      await tester.tap(find.text('Products').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add product'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save product'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a product name.'), findsOneWidget);
      expect(find.text('Enter a price greater than zero.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('admin-product-name')),
        'Test water',
      );
      await tester.enterText(
        find.byKey(const ValueKey('admin-product-price')),
        '45',
      );
      await tester.tap(find.text('Save product'));
      await tester.pumpAndSettle();
      expect(service.recordedActions, contains('product_created:test-user'));

      final productCard = find.ancestor(
        of: find.text('5-Gallon Purified Water'),
        matching: find.byType(Card),
      );
      await tester.tap(
        find.descendant(of: productCard, matching: find.text('Edit')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('admin-product-price')),
        '70',
      );
      await tester.tap(find.text('Save product'));
      await tester.pumpAndSettle();
      expect(
        service.recordedActions,
        contains('product_edited:test-user:purified-5-gallon'),
      );

      await tester.tap(
        find.descendant(of: productCard, matching: find.text('Disable')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Disable product?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Disable'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        service.recordedActions
            .where(
              (action) =>
                  action == 'product_edited:test-user:purified-5-gallon',
            )
            .length,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('customer direct navigation to admin is safely gated', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    Navigator.of(tester.element(find.byType(CustomerShell)))
        .pushNamed(AppRoutes.admin);
    await tester.pumpAndSettle();

    expect(find.byType(CustomerShell), findsOneWidget);
    expect(find.byType(AdminShell), findsNothing);
    expect(find.byType(AdminDashboardScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unrecognized roles do not receive administrator access', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestApp(profileRole: 'owner'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'alex@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerShell), findsNothing);
    expect(find.byType(AdminShell), findsNothing);
    expect(
      find.text('Your account profile has an invalid role. Contact support.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin order details show customer and stored order data', (
    WidgetTester tester,
  ) async {
    final service = FakeAdminService();
    service.orders.add(
      AdminOrder(
        order: Order(
          id: 'AQ-ADMIN-0001',
          date: DateTime(2026, 11, 6),
          items: const [],
          status: OrderStatus.pending,
          isDelivery: true,
          paymentMethod: 'Cash on Delivery',
          paymentStatus: 'Unpaid',
          subtotal: 100,
          deliveryFee: 30,
          total: 130,
          address: '12 Sample Street',
          recipientName: 'Jamie Recipient',
          contactNumber: '09171234567',
          deliveryDate: '2026-11-07',
          deliveryTime: '10:00 AM',
        ),
        customerId: 'customer-1',
        customerName: 'Jamie Customer',
        customerEmail: 'jamie@example.com',
        customerPhone: '555-0101',
      ),
    );
    await _openHome(tester, loginAsAdmin: true, adminService: service);
    await tester.tap(find.text('Orders').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AQ-ADMIN-0001'));
    await tester.pumpAndSettle();

    expect(find.text('Jamie Customer'), findsNWidgets(2));
    expect(find.text('jamie@example.com'), findsOneWidget);
    expect(find.text('555-0101'), findsOneWidget);
    expect(find.text('Jamie Recipient'), findsOneWidget);
    expect(find.text('09171234567'), findsOneWidget);
    expect(find.text('12 Sample Street'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Confirm order'), findsOneWidget);
    expect(find.text('Cancel order'), findsOneWidget);
    expect(find.text('Mark as Preparing'), findsNothing);
    expect(find.text('Confirm payment received'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin sees a clear status conflict when order changed', (
    WidgetTester tester,
  ) async {
    final service = FakeAdminService()
      ..statusUpdateFailure = const AdminServiceFailure(
        'This order status changed while you were viewing it.',
      );
    service.orders.add(
      AdminOrder(
        order: Order(
          id: 'AQ-ADMIN-CONFLICT',
          date: DateTime(2026, 11, 6),
          items: const [],
          status: OrderStatus.pending,
          isDelivery: false,
          paymentMethod: 'Cash on Pickup',
          subtotal: 100,
          deliveryFee: 0,
          total: 100,
        ),
        customerId: 'customer-1',
        customerName: 'Jamie Customer',
        customerEmail: 'jamie@example.com',
        customerPhone: '555-0101',
      ),
    );
    await _openHome(tester, loginAsAdmin: true, adminService: service);
    await tester.tap(find.text('Orders').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AQ-ADMIN-CONFLICT'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm order'));
    await tester.pumpAndSettle();

    expect(
      find.text('This order status changed while you were viewing it.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer order details refresh status and pickup timeline', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService();
    final order = Order(
      id: 'AQ-LIVE-PICKUP',
      date: DateTime(2026, 11, 6, 9),
      items: const [],
      status: OrderStatus.preparing,
      isDelivery: false,
      paymentMethod: 'Cash on Pickup',
      paymentStatus: 'Unpaid',
      subtotal: 100,
      deliveryFee: 0,
      total: 100,
    );
    service.setOrderForTest(order);
    final history = [
      OrderStatusHistoryEntry(
        status: OrderStatus.confirmed,
        changedBy: 'admin-1',
        changedAt: DateTime(2026, 11, 6, 9, 15),
      ),
      OrderStatusHistoryEntry(
        status: OrderStatus.preparing,
        changedBy: 'admin-1',
        changedAt: DateTime(2026, 11, 6, 9, 30),
      ),
    ];
    service.setStatusHistoryForTest(order.id, history);

    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailsScreen(order: order, orderService: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your order is being prepared.'), findsOneWidget);
    expect(find.text('Out for Delivery'), findsNothing);

    service.setOrderForTest(
      Order(
        id: order.id,
        date: order.date,
        items: order.items,
        status: OrderStatus.delivered,
        isDelivery: false,
        paymentMethod: order.paymentMethod,
        paymentStatus: order.paymentStatus,
        subtotal: order.subtotal,
        deliveryFee: 0,
        total: order.total,
      ),
    );
    service.setStatusHistoryForTest(order.id, [
      ...history,
      OrderStatusHistoryEntry(
        status: OrderStatus.delivered,
        changedBy: 'admin-1',
        changedAt: DateTime(2026, 11, 6, 10, 30),
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Your order has been delivered.'), findsOneWidget);
    expect(find.textContaining('10:30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer sees delivery status and recipient details', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService();
    final order = Order(
      id: 'AQ-DELIVERY-DETAILS',
      date: DateTime(2026, 11, 16, 9),
      items: const [],
      status: OrderStatus.outForDelivery,
      isDelivery: true,
      paymentMethod: 'Cash on Delivery',
      paymentStatus: 'Unpaid',
      subtotal: 100,
      deliveryFee: 30,
      total: 130,
      recipientName: 'Test Recipient',
      contactNumber: '09171234567',
      address: '24 Sample Street',
      deliveryDate: '2026-11-16',
      deliveryTime: '10:00',
    );
    service.setOrderForTest(order);
    service.setStatusHistoryForTest(order.id, const [
      OrderStatusHistoryEntry(
        status: OrderStatus.outForDelivery,
        changedBy: 'admin-1',
        changedAt: null,
        previousStatus: OrderStatus.preparing,
        actionDescription:
            'Order status changed from Preparing to Out for Delivery',
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailsScreen(order: order, orderService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('On Delivery'), findsWidgets);
    expect(find.text('Out for Delivery'), findsNothing);
    expect(find.text('Your order is currently on delivery.'), findsOneWidget);
    expect(find.text('AQ-DELIVERY-DETAILS'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Test Recipient'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Test Recipient'), findsOneWidget);
    expect(find.text('09171234567'), findsOneWidget);
    expect(find.text('24 Sample Street'), findsOneWidget);
    expect(find.text('2026-11-16'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login validates email and password before demo navigation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login displays an authentication service error', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      createTestApp(loginFailureMessage: 'The email or password is incorrect.'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'alex@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'incorrect');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    expect(find.text('The email or password is incorrect.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled Google sign-in keeps the login screen open', (
    WidgetTester tester,
  ) async {
    final userService = FakeUserService();
    final authService = FakeAuthService(userService)
      ..googleSignInCancelled = true;
    await tester.pumpWidget(
      createTestApp(fakeAuthService: authService, fakeUserService: userService),
    );
    await tester.pumpAndSettle();

    final googleButton = find.text('Continue with Google');
    await tester.ensureVisible(googleButton);
    await tester.tap(googleButton);
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(authService.currentUser, isNull);
    expect(find.textContaining('Google sign-in failed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('password reset sends a request for the entered email', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestApp());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'alex@example.com',
    );
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'If an account exists for this address, a reset email has been sent.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('password reset failures are shown to the user', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      createTestApp(passwordResetFailureMessage: 'Reset service unavailable.'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'alex@example.com',
    );
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset service unavailable.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome and login flow open the customer home', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);

    expect(find.text('Good day, Alex 👋'), findsOneWidget);
    expect(find.text('Clean Water,\nDelivered to You!'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration validates required and matching fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Complete Registration'));
    await tester.tap(find.text('Complete Registration'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsNWidgets(3));
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Create a password.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Alex Santos');
    await tester.enterText(find.byType(TextFormField).at(1), 'not-an-email');
    await tester.enterText(find.byType(TextFormField).at(2), '09171234567');
    await tester.enterText(
      find.byType(TextFormField).at(3),
      '24 Sample Street',
    );
    await tester.enterText(find.byType(TextFormField).at(4), 'password123');
    await tester.enterText(find.byType(TextFormField).at(5), 'different123');
    await tester.ensureVisible(find.text('Complete Registration'));
    await tester.tap(find.text('Complete Registration'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('valid registration opens Home with in-memory profile', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Jordan Lee');
    await tester.enterText(fields.at(1), 'jordan@example.com');
    await tester.enterText(fields.at(2), '09171234567');
    await tester.enterText(fields.at(3), '12 Sample Road');
    await tester.enterText(fields.at(4), 'password123');
    await tester.enterText(fields.at(5), 'password123');
    await tester.ensureVisible(find.text('Complete Registration'));
    await tester.tap(find.text('Complete Registration'));
    await tester.pumpAndSettle();

    expect(find.text('Good day, Jordan 👋'), findsOneWidget);
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    expect(find.text('Jordan Lee'), findsOneWidget);
    expect(find.text('jordan@example.com'), findsOneWidget);
    expect(find.text('12 Sample Road'), findsOneWidget);
  });

  testWidgets('partial registration can recover a missing profile', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      createTestApp(registrationProfileFailure: 'Profile service unavailable.'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Jordan Lee');
    await tester.enterText(fields.at(1), 'jordan@example.com');
    await tester.enterText(fields.at(2), '09171234567');
    await tester.enterText(fields.at(3), '12 Sample Road');
    await tester.enterText(fields.at(4), 'password123');
    await tester.enterText(fields.at(5), 'password123');
    await tester.ensureVisible(find.text('Complete Registration'));
    await tester.tap(find.text('Complete Registration'));
    await tester.pumpAndSettle();
    expect(find.text('Complete your customer profile'), findsOneWidget);

    await tester.tap(find.text('Complete your customer profile'));
    await tester.pumpAndSettle();
    final recoveryFields = find.byType(TextFormField);
    await tester.enterText(recoveryFields.at(0), 'Jordan Lee');
    await tester.enterText(recoveryFields.at(1), '09171234567');
    await tester.enterText(recoveryFields.at(2), '12 Sample Road');
    await tester.tap(find.text('Save customer profile'));
    await tester.pumpAndSettle();

    expect(find.text('Good day, Jordan 👋'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile updates cannot alter the trusted account role', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    final auth = tester
        .element(find.byType(CustomerShell))
        .read<AuthProvider>();
    final profile = auth.profile!;

    await expectLater(
      auth.updateProfile(profile.copyWith(role: 'admin')),
      throwsA(isA<UserServiceFailure>()),
    );
    expect(auth.profile!.role, 'customer');
  });

  testWidgets('logout clears the authenticated customer session', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Log Out'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Log Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log Out').last);
    await tester.pumpAndSettle();

    expect(find.text('Log In'), findsOneWidget);
    expect(find.byType(CustomerShell), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('product search and category chips filter local products', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();

    expect(find.text('5-Gallon Purified Water'), findsOneWidget);
    expect(find.text('5-Gallon Mineral Water'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('1-Gallon Mineral Water'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('1-Gallon Mineral Water'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'mineral');
    await tester.pumpAndSettle();
    expect(find.text('5-Gallon Mineral Water'), findsOneWidget);
    expect(find.text('5-Gallon Purified Water'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Purified'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('5-Gallon Purified Water'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('5-Gallon Purified Water'), findsOneWidget);
    expect(find.text('5-Gallon Mineral Water'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog reports load errors and can retry', (
    WidgetTester tester,
  ) async {
    final service = FakeProductService(error: StateError('Temporary error'));
    await tester.pumpWidget(_catalogScreen(service));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Products could not be loaded. Check your connection and try again.',
      ),
      findsOneWidget,
    );

    service.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('5-Gallon Purified Water'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog shows loading while sample data is prepared', (
    WidgetTester tester,
  ) async {
    final service = FakeProductService(
      delay: const Duration(milliseconds: 300),
    );
    await tester.pumpWidget(_catalogScreen(service));

    expect(find.text('Loading products...'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('5-Gallon Purified Water'), findsOneWidget);
  });

  testWidgets('catalog shows an empty state when no sample products load', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _catalogScreen(FakeProductService(products: const [])),
    );
    await tester.pumpAndSettle();

    expect(find.text('No products available'), findsOneWidget);
    expect(
      find.textContaining('Ask an administrator to add products'),
      findsOneWidget,
    );
    expect(
      find.textContaining('seed the Firebase emulator for demo data'),
      findsOneWidget,
    );
  });

  testWidgets('product details quantity updates subtotal and checkout cart', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-Gallon Purified Water').first);
    await tester.pumpAndSettle();

    expect(find.text('₱50'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Increase quantity'));
    await tester.pumpAndSettle();
    expect(find.text('₱100'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Continue to Checkout'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Continue to Checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Order summary'), findsOneWidget);
    expect(find.text('₱100'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase quantity').last);
    await tester.pumpAndSettle();
    expect(find.text('₱150'), findsOneWidget);
    await _scrollCurrentPageDown(tester);
    expect(find.text('Delivery fee'), findsOneWidget);
    expect(find.text('₱30'), findsOneWidget);
    expect(find.text('₱180'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pickup checkout creates an order with zero delivery fee', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService();
    await _openHome(tester, orderService: service);
    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-Gallon Mineral Water').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Continue to Checkout'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Continue to Checkout'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pick Up'));
    await tester.pumpAndSettle();
    expect(find.text('Recipient Name *'), findsNothing);
    expect(find.text('Contact Number *'), findsNothing);
    expect(find.text('Delivery Address *'), findsNothing);
    await _scrollCurrentPageDown(tester);
    expect(find.text('₱0'), findsOneWidget);

    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();
    expect(find.text('Order placed'), findsOneWidget);
    expect(find.textContaining('was submitted'), findsOneWidget);
    expect(service.orders.single.deliveryFee, 0);
    expect(service.orders.single.deliveryLocation, isNull);
    expect(service.orders.single.recipientName, isNull);
    expect(service.orders.single.contactNumber, isNull);
    expect(service.orders.single.paymentMethod, 'InstaPay QR');
    await tester.tap(find.text('View orders'));
    await tester.pumpAndSettle();
    expect(find.text('AQ-TEST-0001'), findsOneWidget);
    expect(find.text('Pending'), findsWidgets);
    expect(find.text('Your cart is empty.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delivery checkout requires an available delivery slot', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1-Gallon Purified Water').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Continue to Checkout'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Continue to Checkout'));
    await tester.pumpAndSettle();

    await _enterCheckoutField(tester, 'recipient-name', 'Test Recipient');
    await _enterCheckoutField(tester, 'contact-number', '09171234567');
    await _enterCheckoutField(tester, 'delivery-address', '24 Delivery Street');
    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Select an available delivery slot.'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Select an available delivery slot.'), findsOneWidget);
    expect(find.text('₱30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delivery checkout requires all delivery information', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService();
    await _openCheckout(tester, orderService: service);
    await _enterCheckoutField(tester, 'delivery-address', '');
    await _scrollCurrentPageDown(tester);
    await tester.ensureVisible(find.text('Place Order'));
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();

    await _scrollToCheckoutField(tester, 'recipient-name', scrollUp: true);
    expect(find.text('This field is required.'), findsWidgets);
    await _scrollToCheckoutField(tester, 'contact-number', scrollUp: true);
    expect(find.text('This field is required.'), findsWidgets);
    await _scrollToCheckoutField(tester, 'delivery-address', scrollUp: true);
    expect(find.text('This field is required.'), findsWidgets);
    expect(service.createOrderCalls, 0);
    expect(find.text('Cart (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delivery checkout submits the required fulfillment details', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService();
    await _openCheckout(tester, orderService: service);
    await _enterCheckoutField(tester, 'recipient-name', 'Test Recipient');
    await _enterCheckoutField(tester, 'contact-number', '09171234567');
    await _enterCheckoutField(tester, 'delivery-address', '24 Delivery Street');

    await tester.drag(find.byType(ListView).last, const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose preferred date'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).last, const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delivery-slot-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10:00').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Cash on Delivery'));
    await tester.tap(find.text('Cash on Delivery'));
    await tester.pumpAndSettle();
    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();

    expect(find.text('Order placed'), findsOneWidget);
    expect(service.orders, hasLength(1));
    final order = service.orders.single;
    expect(order.isDelivery, isTrue);
    expect(order.address, '24 Delivery Street');
    expect(order.recipientName, 'Test Recipient');
    expect(order.contactNumber, '09171234567');
    expect(order.deliveryDate, isNotNull);
    expect(order.deliveryTime, '10:00');
    expect(order.deliveryFee, 30);
    expect(order.paymentMethod, 'Cash on Delivery');
    expect(order.total, order.subtotal + 30);
    expect(find.text('Your cart is empty.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate Place Order taps submit only once', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService(delay: const Duration(milliseconds: 300));
    await _openCheckout(tester, orderService: service);
    await tester.tap(find.text('Pick Up'));
    await tester.pumpAndSettle();
    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tap(find.text('Place Order'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(service.createOrderCalls, 1);
    expect(service.orders, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed order write reports an error and preserves the cart', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService()
      ..failureMessage = 'The order service is unavailable.';
    await _openCheckout(tester, orderService: service);
    await tester.tap(find.text('Pick Up'));
    await tester.pumpAndSettle();
    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();

    expect(find.text('The order service is unavailable.'), findsOneWidget);
    expect(find.text('Cart (1)'), findsOneWidget);
    expect(service.orders, isEmpty);
    expect(service.createOrderCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'uncertain order response retries with the same idempotency key',
    (WidgetTester tester) async {
      final service = FakeOrderService()
        ..postCommitFailure = StateError('simulated lost response');
      await _openCheckout(tester, orderService: service);
      await tester.tap(find.text('Pick Up'));
      await tester.pumpAndSettle();
      await _scrollCurrentPageDown(tester);
      await tester.tap(find.text('Place Order'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The order could not be confirmed. Your cart is unchanged. '
          'Check My Orders before retrying.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cart (1)'), findsOneWidget);
      expect(service.orders, hasLength(1));
      expect(service.createOrderCalls, 1);

      await tester.tap(find.text('Place Order'));
      await tester.pumpAndSettle();

      expect(find.text('Order placed'), findsOneWidget);
      expect(service.createOrderCalls, 2);
      expect(service.orders, hasLength(1));
      expect(service.submittedOrderIds, hasLength(2));
      expect(service.submittedOrderIds[1], service.submittedOrderIds[0]);
      expect(find.text('Your cart is empty.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unavailable catalog product fails clearly and preserves cart', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService(
      products: [
        for (final product in MockProducts.all)
          if (product.id == 'purified-5-gallon')
            Product(
              id: product.id,
              name: product.name,
              description: product.description,
              price: product.price,
              category: product.category,
              available: false,
            )
          else
            product,
      ],
    );
    await _openCheckout(tester, orderService: service);
    await tester.tap(find.text('Pick Up'));
    await tester.pumpAndSettle();
    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();

    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(find.text('Cart (1)'), findsOneWidget);
    expect(service.orders, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changed product price fails clearly and preserves cart', (
    WidgetTester tester,
  ) async {
    final service = FakeOrderService(
      products: [
        for (final product in MockProducts.all)
          if (product.id == 'purified-5-gallon')
            Product(
              id: product.id,
              name: product.name,
              description: product.description,
              price: product.price + 5,
              category: product.category,
            )
          else
            product,
      ],
    );
    await _openCheckout(tester, orderService: service);
    await tester.tap(find.text('Pick Up'));
    await tester.pumpAndSettle();
    await _scrollCurrentPageDown(tester);
    await tester.tap(find.text('Place Order'));
    await tester.pumpAndSettle();

    expect(find.textContaining('price of'), findsOneWidget);
    expect(find.text('Cart (1)'), findsOneWidget);
    expect(service.orders, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cart items can be removed from checkout', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-Gallon Purified Water').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Continue to Checkout'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Continue to Checkout'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove item'));
    await tester.pumpAndSettle();
    expect(find.text('Your cart is empty.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Firestore orders appear in My Orders and show stored snapshots',
    (WidgetTester tester) async {
      await _openHome(tester);
      await tester.tap(find.text('Orders').last);
      await tester.pumpAndSettle();
      expect(find.text('No orders yet'), findsOneWidget);

      await tester.tap(find.text('Products').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('5-Gallon Purified Water').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Continue to Checkout'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Continue to Checkout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick Up'));
      await tester.pumpAndSettle();
      await _scrollCurrentPageDown(tester);
      await tester.tap(find.text('Place Order'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View orders'));
      await tester.pumpAndSettle();
      expect(find.text('AQ-TEST-0001'), findsOneWidget);
      expect(find.text('Pending'), findsWidgets);
      await tester.tap(find.text('View details').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('InstaPay QR'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Order details'), findsOneWidget);
      expect(find.text('5-Gallon Purified Water'), findsOneWidget);
      expect(find.text('InstaPay QR'), findsOneWidget);
      expect(find.text('Unpaid'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('profile navigation and local information editing work', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Alex Santos'), findsOneWidget);

    await tester.tap(find.text('Personal Information'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('profile-name-input')),
      'Alex Rivera',
    );
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('profile-name-input')),
          )
          .controller
          ?.text,
      'Alex Rivera',
    );
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('profile-save-button')),
    );
    await tester.tap(find.byKey(const ValueKey('profile-save-button')));
    await tester.pumpAndSettle();
    expect(find.text('Alex Rivera'), findsOneWidget);

    await tester.tap(find.text('Delivery Address'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('profile-address-input')),
      '  ',
    );
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('profile-address-input')),
      '48 Refill Street',
    );
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(find.text('48 Refill Street'), findsOneWidget);

    await tester.tap(find.text('My Orders').last);
    await tester.pumpAndSettle();
    expect(find.text('No orders yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home categories filter products and Cart has an empty state', (
    WidgetTester tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('5-Gallon'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('5-Gallon Purified Water'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('5-Gallon Purified Water'), findsOneWidget);
    expect(find.text('1-Gallon Purified Water'), findsNothing);

    await tester.tap(find.text('Cart').last);
    await tester.pumpAndSettle();
    expect(find.text('Your cart is empty.'), findsOneWidget);
    expect(find.text('Browse products'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome and customer home fit common Android viewport sizes', (
    WidgetTester tester,
  ) async {
    const sizes = [Size(360, 800), Size(390, 844), Size(412, 915)];
    await tester.binding.setSurfaceSize(sizes.first);
    await _openHome(tester);
    expect(tester.takeException(), isNull);
    for (final size in sizes.skip(1)) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('customer tabs fit a small phone with larger text', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    await _openHome(tester);

    await tester.tap(find.text('Products').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-Gallon Purified Water').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Continue to Checkout'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Continue to Checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Cart and Checkout'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (final tab in ['Products', 'Cart', 'Orders', 'Profile', 'Home']) {
      final destination = tab == 'Cart'
          ? find.textContaining('Cart').last
          : find.text(tab).last;
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Tab: $tab');
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('checkout fits target phone and tablet viewports', (
    WidgetTester tester,
  ) async {
    const sizes = [
      Size(360, 800),
      Size(390, 844),
      Size(412, 915),
      Size(768, 1024),
    ];
    await tester.binding.setSurfaceSize(sizes.first);
    await _openCheckout(tester);

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Viewport: $size');
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('administrator dashboard and management tabs fit target sizes', (
    WidgetTester tester,
  ) async {
    const sizes = [
      Size(360, 800),
      Size(390, 844),
      Size(412, 915),
      Size(768, 1024),
    ];
    await tester.binding.setSurfaceSize(sizes.first);
    await _openHome(tester, loginAsAdmin: true);

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Dashboard at $size');

      for (final tab in ['Orders', 'Products', 'Dashboard']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$tab at $size');
      }
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('shared theme keeps the AquaQueue background', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestApp());
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor,
      AppColors.background,
    );
  });
}
