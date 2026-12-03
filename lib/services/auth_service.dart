import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:aquaqueu/models/auth_identity.dart';
import 'package:aquaqueu/repositories/auth_repository.dart';
import 'package:aquaqueu/repositories/firebase_auth_repository.dart';

import 'user_service.dart';

export 'package:aquaqueu/models/auth_identity.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.accountCreated = false});

  final String message;
  final bool accountCreated;

  @override
  String toString() => message;
}

abstract interface class AuthService {
  AuthIdentity? get currentUser;
  Stream<AuthIdentity?> get authStateChanges;

  Future<void> register({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String address,
    required String password,
  });

  Future<void> login({required String email, required String password});
  Future<bool> signInWithGoogle();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> logout();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService({
    required this.userService,
    AuthRepository? repository,
    FirebaseAuth? auth,
  }) : _repository = repository ?? FirebaseAuthRepository(auth: auth);

  final AuthRepository _repository;
  final UserService userService;

  @override
  AuthIdentity? get currentUser => _repository.currentUser;

  @override
  Stream<AuthIdentity?> get authStateChanges => _repository.authStateChanges;

  @override
  Future<void> register({
    required String fullName,
    required String email,
    required String phoneNumber,
    required String address,
    required String password,
  }) async {
    late final AuthIdentity identity;
    try {
      identity = await _repository.register(email: email, password: password);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_friendlyAuthMessage(error.code));
    }
    try {
      await userService.createCustomerProfile(
        uid: identity.uid,
        email: identity.email,
        fullName: fullName,
        phoneNumber: phoneNumber,
        address: address,
      );
    } on UserServiceFailure catch (error) {
      throw AuthFailure(
        'Your account was created, but its profile could not be saved. '
        'Sign in and complete your profile to continue. ${error.message}',
        accountCreated: true,
      );
    }
  }

  @override
  Future<void> login({required String email, required String password}) async {
    try {
      await _repository.login(email: email, password: password);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_friendlyAuthMessage(error.code));
    }
  }

  @override
  Future<bool> signInWithGoogle() async {
    try {
      return await _repository.signInWithGoogle();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_friendlyGoogleAuthMessage(error.code));
    } on PlatformException catch (error) {
      final code = error.code.toLowerCase();
      if (code.contains('cancel')) return false;
      if (code == 'network_error' || code == 'network-request-failed') {
        throw const AuthFailure(
          'A network error occurred. Check your connection and try again.',
        );
      }
      if (code == 'sign_in_failed' || code == 'developer_error') {
        throw const AuthFailure(
          'Google sign-in setup is incomplete. Check that Google sign-in is '
          'enabled in Firebase and this Android app has the correct SHA '
          'fingerprints and OAuth settings.',
        );
      }
      throw const AuthFailure('Google sign-in failed. Please try again.');
    } catch (error) {
      if (error is AuthFailure) rethrow;
      throw const AuthFailure('Google sign-in failed. Please try again.');
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _repository.sendPasswordResetEmail(email);
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') return;
      throw AuthFailure(_friendlyAuthMessage(error.code));
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _repository.logout();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_friendlyAuthMessage(error.code));
    }
  }

  static String _friendlyAuthMessage(String code) => switch (code) {
    'email-already-in-use' => 'An account already uses this email address.',
    'invalid-email' => 'Enter a valid email address.',
    'weak-password' => 'Choose a stronger password with at least 6 characters.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' => 'The email or password is incorrect.',
    'user-disabled' => 'This account has been disabled. Contact support.',
    'operation-not-allowed' =>
      'This sign-in method is not enabled for this project.',
    'too-many-requests' =>
      'Too many attempts. Please wait a moment and try again.',
    'network-request-failed' =>
      'A network error occurred. Check your connection and try again.',
    _ => 'Authentication failed. Please try again.',
  };

  static String _friendlyGoogleAuthMessage(String code) => switch (code) {
    'operation-not-allowed' =>
      'Google sign-in is not enabled for this Firebase project.',
    'invalid-credential' =>
      'Google could not verify this sign-in. Check the Firebase OAuth setup '
          'for this app.',
    'account-exists-with-different-credential' =>
      'An account already uses this email. Sign in with its original method.',
    'network-request-failed' =>
      'A network error occurred. Check your connection and try again.',
    'too-many-requests' =>
      'Too many attempts. Please wait a moment and try again.',
    _ => _friendlyAuthMessage(code),
  };
}
