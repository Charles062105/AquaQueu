import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:aquaqueu/customer/order_details_screen.dart';
import 'package:aquaqueu/customer/order_payment_panel.dart';
import 'package:aquaqueu/models/order_qr_reference.dart';
import 'package:aquaqueu/models/order.dart';

import 'test_dependencies.dart';

const _testToken = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

void _useTallTestViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('QR tokens are unique, URL-safe, and contain 256 bits', () {
    final tokens = List.generate(500, (_) => OrderQrReference.generateToken());
    expect(tokens.toSet(), hasLength(tokens.length));
    expect(tokens.every(OrderQrReference.isValidToken), isTrue);
    expect(tokens.every((token) => !token.contains('=')), isTrue);
  });

  test('QR payload parsing accepts only the versioned order format', () {
    final payload = OrderQrReference.payloadFor(_testToken);
    expect(OrderQrReference.parsePayload(payload), _testToken);
    expect(OrderQrReference.parsePayload(null), isNull);
    expect(OrderQrReference.parsePayload('not-an-aquaqueue-qr'), isNull);
    expect(
      OrderQrReference.parsePayload('${OrderQrReference.payloadPrefix}bad'),
      isNull,
    );
    expect(() => OrderQrReference.payloadFor('invalid'), throwsArgumentError);
  });

  testWidgets('customer order details show its QR and separate reference', (
    tester,
  ) async {
    final service = FakeOrderService();
    final order = Order(
      id: 'AQ-20261107-test-reference',
      date: DateTime(2026, 11, 7),
      items: const [],
      status: OrderStatus.pending,
      isDelivery: false,
      paymentMethod: 'Cash on Pickup',
      paymentStatus: 'Unpaid',
      subtotal: 100,
      deliveryFee: 0,
      total: 100,
      qrReference: _testToken,
    );
    service.setOrderForTest(order);

    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailsScreen(order: order, orderService: service),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(ValueKey('order-qr-code-${order.id}')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final qr = tester.widget<QrImageView>(
      find.byKey(ValueKey('order-qr-code-${order.id}')),
    );
    expect(qr.semanticsLabel, 'QR code for ${order.id}');
    expect(find.text('Order reference: ${order.id}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer can submit a half-payment transfer reference', (
    tester,
  ) async {
    _useTallTestViewport(tester);
    final service = FakeOrderService();
    final order = Order(
      id: 'AQ-QR-PAYMENT-TEST',
      date: DateTime(2026, 11, 7),
      items: const [],
      status: OrderStatus.pending,
      isDelivery: false,
      paymentMethod: 'InstaPay QR',
      paymentStatus: 'Unpaid',
      subtotal: 100,
      deliveryFee: 0,
      total: 100,
    );
    service.setOrderForTest(order);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderPaymentPanel(
            order: order,
            customerId: 'test-customer',
            orderService: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Pay half'), findsOneWidget);
    expect(find.textContaining('Pay full remaining balance'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/payment/aquaqueue_instapay_qr.png',
      ),
      findsOneWidget,
    );

    await tester.tap(find.textContaining('Pay half'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'TRANSFER-QR-TEST-001');
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();

    expect(find.textContaining('₱50'), findsWidgets);
    expect(
      find.text('Your transfer is awaiting administrator verification.'),
      findsOneWidget,
    );
    expect(find.textContaining('TRANSFER-QR-TEST-001'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy order without a QR displays a safe unavailable state', (
    tester,
  ) async {
    final service = FakeOrderService();
    final order = Order(
      id: 'AQ-LEGACY',
      date: DateTime(2026, 11, 7),
      items: const [],
      status: OrderStatus.pending,
      isDelivery: false,
      paymentMethod: 'Cash on Pickup',
      subtotal: 50,
      deliveryFee: 0,
      total: 50,
    );
    service.setOrderForTest(order);

    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailsScreen(order: order, orderService: service),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('QR code is not available for this order.'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('QR code is not available for this order.'),
      findsOneWidget,
    );
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('route-supplied QR is hidden until the order stream emits', (
    tester,
  ) async {
    final service = FakeOrderService();
    final unverifiedOrder = Order(
      id: 'AQ-UNVERIFIED',
      date: DateTime(2026, 11, 7),
      items: const [],
      status: OrderStatus.pending,
      isDelivery: false,
      paymentMethod: 'Cash on Pickup',
      subtotal: 50,
      deliveryFee: 0,
      total: 50,
      qrReference: _testToken,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailsScreen(order: unverifiedOrder, orderService: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AQ-UNVERIFIED'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Total amount'),
      250,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('QR code is not available for this order.'), findsNothing);
  });
}
