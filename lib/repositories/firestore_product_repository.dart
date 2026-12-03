import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:aquaqueu/models/product.dart';

import 'product_repository.dart';

class FirestoreProductRepository implements ProductRepository {
  FirestoreProductRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Future<List<Product>> getProducts() async {
    final snapshot = await _firestore.collection('products').get();
    return List<Product>.unmodifiable(
      snapshot.docs.map(
        (document) => productFromData(document.id, document.data()),
      ),
    );
  }

  static Product productFromData(String id, Map<String, dynamic> data) {
    final name = _requiredString(data, 'name', id);
    final description = _requiredString(data, 'description', id);
    final categoryName = _requiredString(data, 'category', id);
    final price = data['price'];
    final available = data['available'];
    if (price is! num || available is! bool || price <= 0) {
      throw FormatException(
        'Product $id has an invalid price or availability.',
      );
    }
    final category = switch (categoryName.toLowerCase()) {
      'purified' => ProductCategory.purified,
      'mineral' => ProductCategory.mineral,
      _ => throw FormatException('Product $id has an unsupported category.'),
    };
    final imageUrl = data['imageUrl'];
    if (imageUrl != null && imageUrl is! String) {
      throw FormatException('Product $id has an invalid image URL.');
    }
    return Product(
      id: id,
      name: name,
      description: description,
      price: price.toInt(),
      category: category,
      available: available,
      imageUrl: imageUrl is String ? imageUrl : null,
    );
  }

  static String _requiredString(
    Map<String, dynamic> data,
    String field,
    String productId,
  ) {
    final value = data[field];
    if (value is String) return value;
    throw FormatException('Product $productId is missing $field.');
  }
}
