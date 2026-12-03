import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/repositories/firestore_product_repository.dart';
import 'package:aquaqueu/repositories/product_repository.dart';

abstract interface class ProductService {
  Future<List<Product>> getProducts();
}

class FirestoreProductService implements ProductService {
  FirestoreProductService({
    FirebaseFirestore? firestore,
    ProductRepository? repository,
  }) : _repository =
           repository ?? FirestoreProductRepository(firestore: firestore);

  final ProductRepository _repository;

  @override
  Future<List<Product>> getProducts() => _repository.getProducts();
}
