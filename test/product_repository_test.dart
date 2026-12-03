import 'package:flutter_test/flutter_test.dart';

import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/repositories/firestore_product_repository.dart';

void main() {
  test('maps the existing Firestore product schema to the shared model', () {
    final product = FirestoreProductRepository.productFromData('purified-5', {
      'name': '5-Gallon Purified Water',
      'description': 'Purified drinking water.',
      'price': 50,
      'category': 'purified',
      'available': true,
      'imageUrl': 'https://example.com/water.jpg',
    });

    expect(product.id, 'purified-5');
    expect(product.name, '5-Gallon Purified Water');
    expect(product.price, 50);
    expect(product.category, ProductCategory.purified);
    expect(product.available, isTrue);
    expect(product.imageUrl, 'https://example.com/water.jpg');
  });

  test('rejects malformed or unknown Firestore product data', () {
    expect(
      () => FirestoreProductRepository.productFromData('invalid', {
        'name': 'Broken product',
        'description': '',
        'price': 50,
        'category': 'unknown',
        'available': true,
      }),
      throwsFormatException,
    );
    expect(
      () => FirestoreProductRepository.productFromData('invalid', {
        'name': 'Broken product',
        'description': '',
        'price': 0,
        'category': 'purified',
        'available': true,
      }),
      throwsFormatException,
    );
  });
}
