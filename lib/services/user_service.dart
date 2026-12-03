import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:aquaqueu/models/app_user.dart';
import 'package:aquaqueu/repositories/customer_profile_repository.dart';

class UserServiceFailure implements Exception {
  const UserServiceFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class UserProfileMissingFailure extends UserServiceFailure {
  const UserProfileMissingFailure(super.message);
}

abstract interface class UserService {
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

class FirestoreUserService implements UserService {
  FirestoreUserService({
    FirebaseFirestore? firestore,
    CustomerProfileRepository? repository,
  }) : _repository =
           repository ??
           FirestoreCustomerProfileRepository(firestore: firestore);

  final CustomerProfileRepository _repository;

  @override
  Future<AppUser> getProfile(String uid) async {
    try {
      return await _repository.getProfile(uid);
    } on CustomerProfileRepositoryFailure catch (error) {
      if (error.isMissing) throw UserProfileMissingFailure(error.message);
      throw UserServiceFailure(error.message);
    }
  }

  @override
  Stream<AppUser> watchProfile(String uid) async* {
    try {
      yield* _repository.watchProfile(uid);
    } on CustomerProfileRepositoryFailure catch (error) {
      if (error.isMissing) throw UserProfileMissingFailure(error.message);
      throw UserServiceFailure(error.message);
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
    try {
      await _repository.createCustomerProfile(
        uid: uid,
        email: email,
        fullName: fullName,
        phoneNumber: phoneNumber,
        address: address,
      );
    } on CustomerProfileRepositoryFailure catch (error) {
      throw UserServiceFailure(error.message);
    }
  }

  @override
  Future<void> updateProfile({
    required String uid,
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    try {
      await _repository.updateProfile(
        uid: uid,
        fullName: fullName,
        phoneNumber: phoneNumber,
        address: address,
      );
    } on CustomerProfileRepositoryFailure catch (error) {
      throw UserServiceFailure(error.message);
    }
  }
}
