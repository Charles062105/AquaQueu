import 'package:flutter_test/flutter_test.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/customer/cart_provider.dart';
import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/services/mock/mock_products.dart';

import 'test_dependencies.dart';

void main() {
  test('cart stores IDs and quantities and calculates from catalog prices', () {
    final cart = CartProvider();
    final purified = MockProducts.byId('purified-5-gallon');
    final mineral = MockProducts.byId('mineral-5-gallon');

    expect(cart.addProduct(purified, quantity: 2), isTrue);
    expect(cart.addProduct(mineral), isTrue);
    expect(cart.quantities, {'purified-5-gallon': 2, 'mineral-5-gallon': 1});

    final subtotal = cart.quantities.entries.fold<int>(0, (total, entry) {
      final product = MockProducts.byId(entry.key);
      return total + product.price * entry.value;
    });
    expect(subtotal, 160);

    expect(cart.setQuantity('purified-5-gallon', 3), isTrue);
    expect(cart.quantities['purified-5-gallon'], 3);
    expect(cart.setQuantity('purified-5-gallon', 0), isFalse);
    expect(cart.quantities['purified-5-gallon'], 3);
    cart.dispose();
  });

  test('cart combines duplicate additions and enforces quantity limits', () {
    final cart = CartProvider();
    final product = MockProducts.byId('purified-5-gallon');

    expect(cart.addProduct(product, quantity: 2), isTrue);
    expect(cart.addProduct(product), isTrue);
    expect(cart.quantities, {'purified-5-gallon': 3});
    expect(cart.itemCount, 3);
    expect(cart.setQuantity(product.id, 1), isTrue);
    expect(cart.itemCount, 1);
    expect(cart.setQuantity(product.id, 100), isFalse);
    expect(cart.addProduct(product, quantity: 99), isFalse);
    expect(cart.addProduct(product, quantity: 0), isFalse);
    expect(cart.quantities, {'purified-5-gallon': 1});
    cart.dispose();
  });

  test('cart limits distinct products and clears all quantities', () {
    final cart = CartProvider();
    final availableProducts = MockProducts.all
        .where((product) => product.available)
        .toList();
    for (final product in availableProducts) {
      expect(cart.addProduct(product), isTrue);
    }

    const additionalProduct = Product(
      id: 'fourth-product',
      name: 'Additional water',
      description: '',
      price: 10,
      category: ProductCategory.purified,
    );
    expect(
      cart.addProduct(additionalProduct),
      isFalse,
      reason: 'an order is limited to three distinct products',
    );
    expect(cart.quantities, hasLength(CartProvider.maximumDistinctProducts));

    cart.clear();
    expect(cart.quantities, isEmpty);
    expect(cart.itemCount, 0);
    cart.dispose();
  });

  test(
    'unavailable products cannot be added and pickup has no delivery fee',
    () async {
      final cart = CartProvider();
      final unavailable = MockProducts.byId('mineral-1-gallon-unavailable');

      expect(unavailable.available, isFalse);
      expect(cart.addProduct(unavailable), isFalse);
      expect(cart.quantities, isEmpty);
      expect(AppConstants.deliveryFee, 30);

      final service = FakeOrderService();
      final product = MockProducts.byId('purified-5-gallon');
      final order = await service.createOrder(
        orderId: service.generateOrderId(),
        customerId: 'test-customer',
        quantities: {product.id: 1},
        displayedPrices: {product.id: product.price},
        isDelivery: false,
        recipientName: null,
        contactNumber: null,
        deliveryAddress: null,
        deliverySlotId: null,
      );
      expect(order.deliveryFee, 0);
      cart.dispose();
    },
  );

  test('removing the final item empties the cart', () {
    final cart = CartProvider();
    final product = MockProducts.byId('purified-5-gallon');
    cart.addProduct(product);
    cart.removeProduct(product.id);

    expect(cart.isEmpty, isTrue);
    expect(cart.itemCount, 0);
    cart.dispose();
  });
}
