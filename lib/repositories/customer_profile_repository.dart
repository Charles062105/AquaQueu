import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:aquaqueu/models/app_user.dart';

abstract interface class CustomerProfileRepository {
  Future<AppUser> getProfile(String uid);

  Stream<AppUser> watchProfile(String uid);

  Future<void> createCustomerProfile({
    required String uid,
    required String email,
    required String fullName,
    required String phoneNumber,
    required String address,
  });

  Future<void> updateProfile({
    required String uid,
    required String fullName,
    required String phoneNumber,
    required String address,
  });
}

class CustomerProfileRepositoryFailure implements Exception {
  const CustomerProfileRepositoryFailure(
    this.message, {
    this.isMissing = false,
  });

  final String message;
  final bool isMissing;
}

class FirestoreCustomerProfileRepository implements CustomerProfileRepository {
  FirestoreCustomerProfileRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  @override
  Future<AppUser> getProfile(String uid) async {
    try {
      final snapshot = await _users.doc(uid).get();
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const CustomerProfileRepositoryFailure(
          'Your customer profile could not be found.',
          isMissing: true,
        );
      }

      return _profileFromData(uid, data);
    } on CustomerProfileRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw CustomerProfileRepositoryFailure(
        _friendlyFirestoreMessage(error.code),
      );
    } on FormatException catch (error) {
      throw CustomerProfileRepositoryFailure(error.message);
    }
  }

  @override
  Stream<AppUser> watchProfile(String uid) async* {
    try {
      await for (final snapshot in _users.doc(uid).snapshots()) {
        final data = snapshot.data();
        if (!snapshot.exists || data == null) {
          throw const CustomerProfileRepositoryFailure(
            'Your customer profile could not be found.',
            isMissing: true,
          );
        }
        yield _profileFromData(uid, data);
      }
    } on CustomerProfileRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw CustomerProfileRepositoryFailure(
        _friendlyFirestoreMessage(error.code),
      );
    }
  }

  @override
  Future<void> createCustomerProfile({
    required String uid,
    required String email,
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final values = [
      email.trim(),
      fullName.trim(),
      phoneNumber.trim(),
      address.trim(),
    ];
    if (values.any((value) => value.isEmpty)) {
      throw const CustomerProfileRepositoryFailure(
        'Complete all profile fields before continuing.',
      );
    }

    final profileReference = _users.doc(uid);
    try {
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(profileReference);
        if (existing.exists) {
          throw const CustomerProfileRepositoryFailure(
            'A profile already exists for this account. Reload your profile.',
          );
        }
        transaction.set(profileReference, {
          'fullName': fullName.trim(),
          'email': email.trim(),
          'phoneNumber': phoneNumber.trim(),
          'address': address.trim(),
          'role': 'customer',
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
    } on CustomerProfileRepositoryFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw CustomerProfileRepositoryFailure(
        _friendlyFirestoreMessage(error.code),
      );
    }
  }

  @override
  Future<void> updateProfile({
    required String uid,
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final values = [fullName.trim(), phoneNumber.trim(), address.trim()];
    if (values.any((value) => value.isEmpty)) {
      throw const CustomerProfileRepositoryFailure(
        'Name, phone number, and address are required.',
      );
    }

    try {
      await _users.doc(uid).update({
        'fullName': fullName.trim(),
        'phoneNumber': phoneNumber.trim(),
        'address': address.trim(),
      });
    } on FirebaseException catch (error) {
      throw CustomerProfileRepositoryFailure(
        _friendlyFirestoreMessage(error.code),
      );
    }
  }

  static String _requiredString(Map<String, dynamic> data, String field) {
    final value = data[field];
    if (value is String && value.trim().isNotEmpty) return value;
    throw FormatException('The customer profile is missing $field.');
  }

  static AppUser _profileFromData(String uid, Map<String, dynamic> data) {
    final role = data['role'];
    if (role != 'customer' && role != 'admin') {
      throw const CustomerProfileRepositoryFailure(
        'Your account profile has an invalid role. Contact support.',
      );
    }
    try {
      return AppUser(
        uid: uid,
        fullName: _requiredString(data, 'fullName'),
        email: _requiredString(data, 'email'),
        phoneNumber: _requiredString(data, 'phoneNumber'),
        address: _requiredString(data, 'address'),
        role: role as String,
      );
    } on FormatException catch (error) {
      throw CustomerProfileRepositoryFailure(error.message);
    }
  }

  static String _friendlyFirestoreMessage(String code) => switch (code) {
    'permission-denied' =>
      'You do not have permission to access this customer profile.',
    'unavailable' =>
      'The profile service is temporarily unavailable. Try again shortly.',
    'not-found' => 'Your customer profile could not be found.',
    _ => 'The customer profile could not be loaded or saved.',
  };
}
